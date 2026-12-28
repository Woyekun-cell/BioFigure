"""Offer existing local gallery images; selection never starts a drawing job."""
import json
import os
import re
import shlex
import threading
from io import BytesIO
from types import SimpleNamespace
from hashlib import sha256
from http.client import HTTPException
from pathlib import Path, PurePosixPath
from urllib.parse import quote, urlsplit

from PIL import Image
# Most Gallery thumbnails use WebP. Register it ahead of Pillow's all-format
# plugin scan. The normal Image.open and verify checks still run.
try:
    from PIL import WebPImagePlugin
except ImportError:
    pass

from figure_reference_search import build_catalog, TYPE_ALIASES, _tags
import gallery_ranking as ranking
from gallery_cache import DEFAULT_BASE, OnlineGallery, _relative
from personal_style import default_path
from gallery_sources import collect, material_listing
from gallery_ranking import rank as rank_catalog

ROOT = Path(__file__).resolve().parents[1]
STRUCTURES = {
    "faceted": r"分面|facets?|faceted", "stacked": r"堆积|堆叠|stacked",
    "half": r"半小提琴|半环|half[- ]", "dendrogram": r"聚类树|树状图|dendrogram",
    "map": r"地图|locator map|geographic", "upset": r"upset",
    "bar": r"柱图|柱状|柱形|条形|\bbars?\b", "annotated": r"注释|annotation",
    "clustered": r"聚类|\bcluster(?:ed|ing)\b", "within-group": r"组内|分组内|within[- ]group",
    "module": r"模块|\bmodules?\b",
    "forest": r"森林|forest", "row-trend": r"行趋势|row[- ](?:trend|profile)",
}
EXTRA_MATRIX_RESULTS = (r"森林|forest|效应量|effect size|hazard|差异|differential|富集|enrichment|"
                        r"相关|correlat|spearman|pearson|mantel|生存|survival|拟时序|pseudotime|"
                        r"系统发育|phylogen|突变|mutation|oncoprint|轨道|genomic.?track|"
                        r"因子|\bfactors?\b|组成|composition|upset|venn|集合交叠|set (overlap|intersection)|气泡|bubble|dotplot|"
                        r"火山|volcano|小提琴|violin|箱线|boxplot|桑基|sankey")
TEMPORAL = r"时序|时间序列|时间轨迹|时程|轨迹|time[- ]?(?:course|series)|temporal|longitudinal|trajector"
CORRELATION = r"相关|correlat|spearman|pearson|mantel"


def _local(directory, raw):
    if not isinstance(raw, str) or not raw or "\\" in raw:
        return None
    parsed, parts = urlsplit(raw), PurePosixPath(raw)
    if (parsed.scheme or parsed.netloc or parsed.query or parsed.fragment
            or parts.is_absolute() or any(p.startswith(".") for p in parts.parts)):
        return None
    path = (directory / raw).resolve()
    return path if path.is_relative_to(directory) and path.is_file() else None


def _text(value):
    if isinstance(value, dict):
        return str(value.get("zh") or value.get("en") or "")
    return str(value or "")


def _reviewed_preview(directory, row):
    """A newer index timestamp alone need not invalidate an exact, reviewed offline reference."""
    from gallery_visual_learning import visual_study
    for field in ("image", "thumbnail"):
        if row.get(field + "_sha256"):
            continue  # Never override a failed checksum from the current catalogue.
        image = _local(directory, _relative(row[field]))
        if image and visual_study(row["id"], sha256(image.read_bytes()).hexdigest()):
            return image
    return None


def _https(value):
    if not isinstance(value, str):
        return None
    parsed = urlsplit(value)
    return value if parsed.scheme == "https" and parsed.netloc and not parsed.username and not parsed.password else None


def _asset_location(directory, asset, official_cache):
    raw = asset.get("url")
    if _https(raw):
        return raw
    try:
        relative = _relative(raw)
    except (ValueError, UnicodeError):
        return None
    checksum = asset.get("sha256")
    if checksum is not None and (not isinstance(checksum, str) or not re.fullmatch(r"[A-Fa-f0-9]{64}", checksum)):
        return None
    candidates = [directory]
    if official_cache and checksum:
        candidates.append(ROOT.parent / "public-gallery/dist")
    for base in candidates:
        local = _local(base, relative)
        if local and (not checksum or sha256(local.read_bytes()).hexdigest() == checksum.lower()):
            return str(local)
    if official_cache:
        return DEFAULT_BASE + quote(relative, safe="/")
    return None


def _editable_sources(directory, row, remote, offline):
    """Only select explicitly registered, local artwork for this card."""
    editable = row.get("editable") or {}
    if not isinstance(editable, dict):
        return {}
    assets = {a["url"]: a for a in row.get("resources", {}).get("artwork", [])
              if isinstance(a, dict) and isinstance(a.get("url"), str)}
    sources = {}
    for ext in ("svg", "pptx"):
        path = editable.get(ext)
        if not isinstance(path, str) or not path.lower().endswith("." + ext) or _https(path):
            continue
        recorded = assets.get(path, {}).get("sha256")
        expected = editable.get(ext + "_sha256")
        if recorded and expected and recorded != expected:
            continue
        asset = {"url": path, "sha256": expected or recorded}
        location = _asset_location(directory, asset, remote is not None)
        if remote and not offline and _https(location) and path in assets:
            try:
                remote.ensure(path, timeout=15)
                location = _asset_location(directory, asset, True)
            except (OSError, ValueError, HTTPException):
                continue
        if location and Path(location).is_absolute():
            sources[ext] = location
    return sources


def _bilingual(value):
    return " ".join(str(v) for v in value.values()) if isinstance(value, dict) else str(value)


def _chart_text(row):
    return _bilingual(row.get("chart") or row.get("title", {}))


def _sample_matrix(query):
    return (re.search(r"样本|samples?|分组|groups?", query, re.I)
            and re.search(r"矩阵|matrix|表达|丰度|expression|abundance", query, re.I)
            and not re.search(EXTRA_MATRIX_RESULTS, query, re.I))


def _structure(card, row):
    structural = set(card["type_tags"])
    text = _chart_text(row)
    structural.update(key for key, pattern in STRUCTURES.items() if re.search(pattern, text, re.I))
    if "umap" in structural and not structural.intersection({"heatmap", "dendrogram"}):
        structural.discard("clustered")  # Existing cluster labels do not imply a tree.
    return tuple(sorted(structural or {card["primary_category"]}))


def _transfer_details(structure, row):
    if row.get("category") == "graphical-abstracts":
        return ["图形摘要的布局与对象关系"], ["参考图、待表达的科学关系；逐对象修改还需 SVG 或 PPTX 源文件"]
    text = _chart_text(row)
    labels = {"heatmap": "热图主体", "annotated": "行/列注释", "clustered": "聚类",
        "within-group": "分组内聚类", "module": "模块注释", "triangle": "三角矩阵",
        "upper-triangle": "上三角", "lower-triangle": "下三角", "violin": "小提琴分布",
        "boxplot": "箱线分布", "bubble": "大小编码气泡", "tree": "系统树",
        "circular": "环形布局", "bar": "柱形轨道", "pie": "比例扇区", "scatter": "观测点", "map": "定位地图",
        "sankey": "流向连接", "upset": "交集矩阵与计数", "raincloud": "云雨分布",
        "stacked": "堆积计数", "faceted": "分面", "trajectory": "轨迹",
        "network": "网络连接", "dendrogram": "聚类树", "venn": "集合交叠", "forest": "效应与区间",
        "umap": "UMAP 二维坐标与分组或连续色标", "volcano": "效应量与显著性",
        "row-trend": "按矩阵列序展示的行趋势"}
    layers = [labels[key] for key in structure if key in labels]
    inputs = []
    if "umap" in structure:
        inputs.append("逐点 ID、两列 UMAP 坐标及按 ID 对齐的分组或连续值；簇轮廓另需簇标签")
    if "heatmap" in structure:
        inputs.append("带行列 ID 的数值矩阵")
    if "heatmap" in structure and _temporal_correlation(row):
        inputs.append("匹配的特征/访视 ID、时间轨迹和按共同访视计算的相关系数")
    elif re.search(CORRELATION, text, re.I):
        inputs.append("相关系数；显著性/连线还需对应统计结果")
    if "annotated" in structure or "within-group" in structure:
        inputs.append("按行/列 ID 对齐的分组或注释表")
    if "module" in structure:
        inputs.append("特征与模块的对应表（仅表达矩阵不能提供）")
    if "forest" in structure:
        inputs.append("效应估计、置信区间、比较方向与统计单位")
    if "volcano" in structure:
        inputs.append("差异分析结果表（特征 ID、效应量、P 值或校正值）、比较方向与筛选阈值；原始表达矩阵不能直接代替")
    elif re.search(r"差异|differential", text, re.I):
        inputs.append("对应差异分析结果及比较定义；不能把普通表达矩阵当统计结果")
    if "bubble" in structure or "dotplot" in structure:
        inputs.append("颜色与大小的数值映射；若大小为细胞比例，需对应比例矩阵")
    if "pie" in structure:
        inputs.append("各组成计数、分母和对应节点或样本 ID")
    if "tree" in structure:
        inputs.append("有来源的系统树及匹配的叶 ID")
    elif set(structure) & {"dendrogram", "clustered"}:
        inputs.append("用于计算聚类的矩阵和距离、连接方法，或带匹配叶 ID 的聚类树")
    if "row-trend" in structure:
        inputs.append("明确的列顺序；解释时间变化时还需有时间含义的列")
    if "sankey" in structure:
        if "stacked" in structure and re.search(r"composition|组成", text, re.I):
            inputs.append("分面、阶段、类别及该阶段的组成比例；流带连接同类，不代表个体转移")
        else:
            inputs.append("来源、目标与流量/权重表")
    if "upset" in structure or "venn" in structure:
        inputs.append("元素与集合的成员关系")
    if set(structure) & {"violin", "boxplot", "raincloud", "scatter"}:
        inputs.append("保留样本/组别的观测值")
    return layers or [row.get("category", "图层")], inputs or ["该图型对应的原始观测及 ID；需按代码核字段"]


def _temporal_correlation(row):
    title = _chart_text(row)
    description = _bilingual(row.get("intro", {}))
    return ("heatmap" in _tags(title, TYPE_ALIASES) and re.search(TEMPORAL, title, re.I)
            and re.search(CORRELATION, title + " " + description, re.I))


def _open(profile, cache, directory, category, case_id, offline, refresh, inventory, reusable):
    if directory is None and not refresh and not os.environ.get('BIOFIGURE_GALLERY_DIR') and case_id:
        from protein_design import directory_for
        directory = directory_for(case_id)
    explicit = directory is not None
    if directory is None:
        directory = os.environ.get("BIOFIGURE_GALLERY_DIR")
    remote = None
    sync_state = "local"
    if directory is None:
        remote = OnlineGallery(cache)
        if offline:
            sync_state = "offline-requested"
            if (cache / "index.html").is_file():
                remote.load()
        else:
            sync_state = remote.refresh_if_due(force=refresh)
        if remote.revision:
            directory = cache
            if sync_state == "offline":
                offline = True
        else:
            remote = None
            directory = ROOT.parent / "public-gallery/dist"
    elif refresh:
        raise ValueError("Official refresh is unavailable for an explicit local gallery directory")
    directory = Path(directory).expanduser().resolve()
    official_cache = remote is not None
    index = directory / "gallery.json"
    if official_cache:
        rows = list(remote.rows.values())
    elif index.is_file():
        rows = json.loads(index.read_text(encoding="utf-8")).get("figures")
    elif sync_state == "local":
        raise ValueError("Local gallery.json is missing; supply --gallery-dir or initialize with gallery-web --online")
    else:
        rows = []  # Personal imports are still available without a bundled official library.
    if not isinstance(rows, list) or any(not isinstance(r, dict) or not isinstance(r.get("id"), str) for r in rows):
        raise ValueError("Invalid local gallery figures")
    if len({r["id"] for r in rows}) != len(rows):
        raise ValueError("Duplicate gallery IDs")
    # Only the profile resolver, never catalogue metadata, may introduce private images.
    rows = [r for r in rows if not r.get("personal") and not r["id"].startswith("image-")]
    # The project archive belongs only to this installation's primary profile.
    project = (not explicit and not os.environ.get("BIOFIGURE_GALLERY_DIR")
               and profile == (Path.home()/".local/share/biofigure/personal.sqlite").resolve())
    fallback = None
    if official_cache:
        from gallery_preview_manifest import manifest_fallback
        fallback = manifest_fallback(directory)
    mirror = fallback.mirror if fallback else None
    rows,starred,rejected,stats=collect(rows,profile,explicit,project,case_id,
                                      fallback.previews if fallback else None)
    if reusable:
        rows=[r for r in rows if material_listing(r) in {"paired","embedded"}]
    if not case_id and not inventory:
        rows=[r['_completed_row'] if r.get('_preferred_materials') else r for r in rows]
    by_id, entries, previews = {}, [], {}
    for row in rows:
        if case_id and row["id"] != case_id:
            continue
        if row.get("_completed"):
            preview = row.get("_image")
        elif row.get("personal"):
            from gallery_personal import safe_personal_image
            try:
                preview = safe_personal_image(profile, row["id"])
            except (OSError, ValueError):
                continue
        elif official_cache:
            preview = directory / _relative(row["thumbnail"])
        else:
            preview = _local(directory, row.get("image")) or _local(directory, row.get("thumbnail"))
        ident = row["id"]
        by_id[ident], previews[ident] = row, preview
        title = _text(row.get("chart") or row.get("title"))
        if not category:
            entries.append(dict(method_id=ident, title=title, primary_category=row.get("category", "")))
            continue
        entries.append({"method_id": ident, "title": title,
            "source_record": "gallery.json", "collection": "local-gallery",
            "learned_contract": {"chart": _chart_text(row),
                "intent": _bilingual(row.get("intro", {})), "category": row.get("category", ""),
                "local_reference_image": str(preview)}})
    cards = entries
    if category:
        from find_figure_reference import _category
        key = _category(category)
        cards = [c for c in build_catalog({"entries": entries})["cards"] if key in c["categories"]]
    if case_id and case_id not in {c["method_id"] for c in cards}:
        raise ValueError("unknown gallery ID or no local preview: " + case_id)
    return SimpleNamespace(cards=cards, by_id=by_id, previews=previews, stats=stats,
                           remote=remote, sync_state=sync_state, offline=offline, explicit=explicit,
                           directory=directory, fallback=fallback, mirror=mirror, starred=starred,
                           rejected=rejected, indexes={}, rankings={}, verified=set(), local_count=None)


def _ranked(state, query, case_id, preferences=True):
    cards, by_id = state.cards, state.by_id
    cache_key = (query, preferences)
    if cache_key in state.rankings:
        return state.rankings[cache_key]
    intent=ranking.intent(query) if query.strip() and not case_id else None
    search=intent["text"] if intent else ""
    marks,details=ranking.concepts(search)
    temporal_query = (not case_id and "heatmap" in marks
                      and re.search(TEMPORAL, search, re.I) and re.search(CORRELATION, search, re.I))
    matrix_input = not case_id and "heatmap" in marks and _sample_matrix(search)
    sample_matrix = matrix_input and marks == {"heatmap"} and "circular" not in details
    if matrix_input and sample_matrix not in state.indexes:
        incompatible = EXTRA_MATRIX_RESULTS + (r"|环形|circular|circos" if sample_matrix else "")
        cards = [c for c in cards
                 if not re.search(incompatible, _chart_text(by_id[c["method_id"]]), re.I)]
    if case_id or not query.strip():
        ranked = [dict(c,score=0,type_tags=sorted(set().union(*ranking.concepts(_chart_text(by_id[c["method_id"]])))))
                  for c in cards]
    else:
        variant = sample_matrix if matrix_input else None
        if variant not in state.indexes:
            state.indexes[variant] = ranking.SearchIndex(cards, by_id)
        index = state.indexes[variant]
        preferred = {c["method_id"] for c in index.cards
                     if _temporal_correlation(by_id[c["method_id"]])} if temporal_query else ()
        ranked = rank_catalog(index.cards,by_id,query,starred=state.starred if preferences else (),index=index,parsed=intent,sample_matrix=sample_matrix,
                              temporal=preferred,matrix_input=matrix_input)
    if preferences and state.starred and intent:
        from gallery_choice import personal_order
        ranked = personal_order(ranked, by_id, state.starred, query, intent)
    if not case_id and len(ranked) <= 64:
        if len(state.rankings) >= 256:
            state.rankings.pop(next(iter(state.rankings)))
        state.rankings[cache_key] = (ranked, sample_matrix)
    return ranked, sample_matrix


_last = threading.local()


def _stamp(paths):
    result = []
    for path in paths:
        try:
            st = os.lstat(path)
        except FileNotFoundError:
            result.append(None)
        else:
            result.append((st.st_dev, st.st_ino, st.st_size, st.st_ctime_ns, st.st_mtime_ns))
    return result


def _published(profile, cache, reusable, offline):
    """Reuse one public-only local search per thread. Never cache selected materials."""
    from gallery_cache import LOCAL_RELEASE, UI_FILES
    from gallery_preview_manifest import MANIFEST
    previous = getattr(_last, 'search', None)
    key = (profile, cache, reusable, offline)
    if previous and previous.key == key and _stamp(previous.watch) == previous.version:
        if offline:
            return previous
        # Preserve the shared online check interval and revision adoption.
        status = previous.remote.refresh_if_due()
        if (previous.remote.revision == previous.revision
                and _stamp(previous.watch) == previous.version):
            previous.sync_state = status
            previous.offline = status == 'offline'
            return previous
    _last.search = None
    curation = profile.with_name(profile.stem + '-gallery.sqlite')
    watch = [cache / s for s in ('gallery.json','index.html','.revision',LOCAL_RELEASE,*UI_FILES)]
    watch.extend((cache.parent, ranking.WEIGHTS, MANIFEST))
    watch = [str(path) for path in watch]
    for db in (profile, curation):
        watch.append(str(db))
        if db.is_file():
            watch.extend((str(db)+'-wal', str(db)+'-journal'))
    version = _stamp(watch)
    state = _open(profile, cache, None, None, None, offline, False, False, reusable)
    if (state.remote and not state.mirror and not state.stats['personal_images']
            and not state.stats['project_completed'] and _stamp(watch) == version
            and not any(os.path.islink(path) for path in watch)):
        state.watch, state.version, state.key = watch, version, key
        state.revision = state.remote.revision
        _last.search = state
    return state


def _prepare(limit, case_id, directory, category, offline, refresh, inventory, reusable):
    """Rank locally, with automatic index checks for on-demand installations."""
    from gallery_cache import local_only
    profile = default_path().resolve()
    cache = profile.parent / "gallery" / profile.stem
    if offline is None:
        offline = not refresh and (directory is not None or bool(os.getenv("BIOFIGURE_GALLERY_DIR"))
                                   or local_only(cache) or bool(case_id and case_id.startswith(("image-", "BENCH-"))))
    if offline and refresh:
        raise ValueError("Offline lookup and official refresh are mutually exclusive")
    if not 1 <= limit <= 3:
        raise ValueError("gallery cards limit must be between 1 and 3")
    if (directory is None and not (refresh or case_id or inventory or category or os.getenv('BIOFIGURE_GALLERY_DIR'))
            and (cache / 'gallery.json').is_file()
            and not (ROOT.parent/'docs/reproductions/catalog.json').exists()):
        state = _published(profile, cache, reusable, offline)
    else:
        state = _open(profile, cache, directory, category, case_id, offline, refresh, inventory, reusable)
    return state


def gallery_cards(query, limit=3, case_id=None, directory=None, category=None, *, offline=None, refresh=False, inventory=False, reusable=False, preview_only=False, selection=None, preferences=True):
    state = _prepare(limit, case_id, directory, category, offline, refresh, inventory, reusable)
    return _lookup(state, query, limit, case_id, inventory, preview_only, selection, preferences)


def gallery_batch(queries, limit=3, directory=None, category=None, *, offline=None, refresh=False, reusable=False):
    """Use one snapshot for a group of independent searches. Never open a selected card."""
    state = _prepare(limit, None, directory, category, offline, refresh, False, reusable)
    revision = state.remote.revision if state.remote else None
    results = [_lookup(state, query, limit) for query in queries]
    if state.remote and state.remote.revision != revision:
        raise ValueError("Gallery changed during batch search. Retry with the new catalogue.")
    return results


def _lookup(state, query, limit, case_id=None, inventory=False, preview_only=False, selection=None, preferences=True):
    by_id, previews = state.by_id, state.previews
    directory, explicit = state.directory, state.explicit
    remote, offline, sync_state = state.remote, state.offline, state.sync_state
    official_cache = remote is not None
    fallback, mirror = state.fallback, state.mirror
    starred, rejected = state.starred, state.rejected
    selected_root = directory
    selected = bool(case_id and not (preview_only and official_cache and not offline))
    if selection and not case_id:
        from gallery_choice import prioritize
        ranked, sample_matrix = _ranked(state, selection['query'], None, preferences)
        ranked = prioritize(ranked, by_id, starred if preferences else set(), selection)
    else:
        ranked, sample_matrix = _ranked(state, query, case_id, preferences)
    stats = state.stats.copy()
    stats["matched"]=len(ranked)
    if inventory:
        from collections import Counter
        records=[]
        for card in ranked:
            ident=card['method_id']
            r=by_id[ident]
            records.append(dict(id=ident,title=card['title'],category=r.get('category'),
                preferred_lookup_id=r['_completion'] if r.get('_preferred_materials') else ident,
                source="completed" if r.get("_completed") else "personal" if r.get("personal") else "catalog",
                materials_listed=material_listing(r),completed_id=r.get("_completion") or (ident if r.get("_completed") else None),
                personal_ids=r.get("_personal_ids",[]),missing_layers=card.get('missing',[])))
        stats['materials_listed']=dict(Counter(x['materials_listed'] for x in records))
        return dict(mode="local-gallery-inventory",counts=stats,results=records,
                    scope="Active designs and declared resources. File hashes and replay are checked separately.")
    results, structures, hashes, unavailable = [], set(), set(), []
    downloads_left = 0 if sync_state in {"offline", "offline-requested"} else limit
    for card in ranked:
        ident = card["method_id"]
        row = by_id[ident]
        structure = _structure(card, row)
        design = (structure,tuple(card.get("source_topics",())))
        if design in structures:
            continue
        preview = previews[ident]
        reviewed_copy = False
        verified = None
        try:
            if official_cache and not (row.get("personal") or row.get("_completed")):
                fields = ("image", "thumbnail") if selected else ("thumbnail", "image")
                preview = None
                for field in fields:
                    if ident in fallback.previews:
                        verified = fallback.read_verified(row,field)
                        preview = verified[0] if verified else None
                    else:
                        try:
                            preview=remote.ensure(row[field],download=False)
                        except FileNotFoundError:
                            pass
                    if preview:
                        break
                if selected and downloads_left and (not preview or preview.name != Path(row["image"]).name):
                    try:
                        preview = remote.ensure(row["image"], timeout=15)
                    except (OSError, ValueError, HTTPException):
                        if not preview:
                            preview = remote.ensure(row["thumbnail"], timeout=5)
                    downloads_left -= 1
                if not preview and case_id and offline and ident not in fallback.previews:
                    preview=_reviewed_preview(directory,row)
                    reviewed_copy=bool(preview)
                if not preview and not case_id and row.get("_completed_row"):
                    row=row["_completed_row"]
                    preview=row['_image']
                    ident=row['id']
                if not preview and downloads_left and not row.get('_completed'):
                    downloads_left-=1
                    preview=remote.ensure(row["thumbnail"],timeout=5)
                    if ident in fallback.previews and fallback(row,"thumbnail")!=preview:
                        preview=None
                if preview and mirror and preview.is_relative_to(mirror) and case_id:
                    selected_root=mirror
            if not preview:
                raise FileNotFoundError("No local preview")
            if verified and preview == verified[0] and not case_id:
                _, data, fingerprint = verified
                if fingerprint not in state.verified:
                    with Image.open(BytesIO(data)) as image:
                        image.verify()
                    state.verified.add(fingerprint)
            else:
                with Image.open(preview) as image:
                    image.verify()
                fingerprint = sha256(preview.read_bytes()).hexdigest()
            if row.get("personal") and ident!="image-"+fingerprint:
                raise ValueError("Personal image changed")
            if row.get("_completed") and (fingerprint in row.get("_excluded_hashes",()) or
                    (row.get("_image_sha256") and fingerprint!=row["_image_sha256"])):
                raise ValueError("Archived image changed")
        except (OSError, ValueError, HTTPException):
            unavailable.append(dict(gallery_id=ident,title=card["title"]))
            continue
        if fingerprint in hashes:
            continue
        structures.add(design)
        hashes.add(fingerprint)
        source = row.get("source") or {}
        source_url = next((url for key in ("original_figure_url", "paper_url", "tutorial_url")
                           if isinstance(source, dict) and (url := _https(source.get(key)))), None)
        item = {"gallery_id": ident, "title": card["title"], "structure": list(structure),
            "preview": str(preview), "preview_sha256": fingerprint,
            "personal": bool(row.get("personal")), "simulated": row.get("simulated"),
            "starred": ident in starred, "rejected": ident in rejected,
            "recommended": not results and not case_id, "input_compatibility": "NOT_ASSESSED",
            "source": source_url,
            "lookup_command": "biofigure find --cards --gallery-dir " + shlex.quote(str(directory)) + " --case-id " + shlex.quote(ident)}
        item["materials_listed"]=material_listing(row)
        if row.get("_completed"):
            item["source_kind"]="project_completed"
        if row.get("_original"):
            item["original_gallery_id"]=row["_original"]
        if row.get("_completion"):
            item["completed_id"]=row["_completion"]
            item["local_replay_lookup"]="biofigure find --cards --offline --case-id "+shlex.quote(row["_completion"])+" --handoff"
        if case_id:
            from gallery_visual_learning import visual_study
            study = visual_study(ident, fingerprint)
            if reviewed_copy:
                if not study:
                    continue
                item["preview_origin"] = "reviewed-local-copy"
            if study:
                item["visual_study"] = study
        item["transfer_layers"], item["required_inputs"] = _transfer_details(structure, row)
        if selection and not case_id:
            item['required_inputs'].append(selection['check'])
        if 'selection_note' in card:
            for key in ("selection_note","matched","missing","paired_listing"):
                item[key]=list(card[key]) if isinstance(card[key],list) else card[key]
        if card.get('layout_only') and 'volcano' in structure:
            item["required_inputs"].append("仅作布局参考，图库未注明表达数据，需另核差异表达结果与原图字段")
        elif card.get('layout_only'):
            item["required_inputs"].append("本次按指定图型找到布局参考，需另核当前矩阵与各图层的数据映射")
        if sample_matrix and "annotated" in structure:
            item["required_inputs"].append("其它注释仅在提供对应列时启用，可先省略")
        if not explicit:
            options = "--cards --offline" if offline else "--cards"
            item["lookup_command"] = f"biofigure find {options} --case-id " + shlex.quote(ident)
        if not item["personal"]:
            item["handoff_command"] = item["lookup_command"] + " --handoff"
        if selected and row.get("_completed"):
            from gallery_completed import completed_card
            item.update(completed_card(row, preview))
        elif selected:
            from gallery_handoff import project_resources, is_script, material_status
            archived = project_resources(directory, ident)
            mirrors = None
            resources = {}
            for kind in ("code", "data"):
                resources[kind] = []
                recovered = {entry["sha256"] for entry in archived.get(kind, [])}
                for asset in row.get("resources", {}).get(kind, []):
                    if not isinstance(asset, dict):
                        continue
                    location = _asset_location(selected_root, asset, official_cache)
                    if mirror and _https(location) and asset.get("sha256"):
                        location=_asset_location(mirror,asset,False) or location
                    raw = asset.get("url")
                    required = isinstance(raw, str) and not _https(raw) and (kind == "data" or is_script(raw))
                    if official_cache and required and _https(location) and asset.get("sha256"):
                        if mirrors is None:
                            mirrors = project_resources(directory, ident, published=row["resources"])
                        location = next((a["path"] for a in mirrors.get(kind, [])
                                         if a["sha256"] == asset["sha256"] and Path(a["path"]).name == Path(raw).name),
                                        location)
                    if required and asset.get("sha256") not in recovered and (not location or (offline and _https(location))):
                        item.setdefault("resource_errors", []).append(f"Missing or invalid local {kind}: {raw}")
                    if location:
                        if official_cache and not offline and required and _https(location):
                            try:
                                location = str(remote.ensure(asset["url"], timeout=15))
                            except (OSError, ValueError, HTTPException) as exc:
                                item.setdefault("resource_errors", []).append(f"{asset['url']}: {exc}")
                        resources[kind].append(location)
                for asset in archived.get(kind, []):
                    if asset["path"] not in resources[kind]:
                        resources[kind].append(asset["path"])
            item["resources"] = resources
            item["data_in_code"] = bool(row.get("data_in_code"))
            item["local_scripts"] = [p for p in resources["code"] if Path(p).is_absolute() and is_script(p)]
            if row.get("editable"):
                item["editable"] = _editable_sources(mirror or directory, row, remote, offline)
            item["material_status"] = material_status(item)
        results.append(item)
        if len(results) == limit:
            break
    def has_file(ident,path):
        if path and path.is_file():
            return True
        r=by_id[ident]
        if not official_cache or r.get("personal") or r.get("_completed"):
            return False
        return bool(((directory / _relative(r["image"])).is_file() and _local(directory,r["image"])) or
                    (mirror and any(_local(mirror,r.get(f)) for f in ("thumbnail","image"))))
    # Recount availability after additions/deletions. Content and hashes of
    # returned previews are always checked above, regardless of these counts.
    if state.local_count is not None and _stamp(state.folders) == state.folder_version:
        local_count = state.local_count
    else:
        state.local_count = None
        cache_count = (official_cache and not mirror and not case_id
                       and not stats["personal_images"] and not stats["project_completed"])
        if cache_count:
            if not hasattr(state, 'folders'):
                state.folders = {str((directory / _relative(r[k])).parent)
                                 for r in by_id.values() for k in ('thumbnail', 'image')}
            before = _stamp(state.folders)
        local_count = sum(has_file(key,path) for key,path in previews.items())
        if cache_count and before == _stamp(state.folders) and not any(os.path.islink(p) for p in state.folders):
            state.folder_version, state.local_count = before, local_count
    return {"mode": "local-gallery-cards", "id_namespace": "gallery", "query": query,
        "gallery_directory": str(selected_root), "indexed_records": stats["searchable_designs"], "candidate_records": len(by_id),
        "previewable_records": local_count, "counts": stats, "unavailable_matches":unavailable,
        "sync_status": sync_state,
        "results": results, "next_action": "selected-gallery-lookup" if selected else "await-user-selection"}


def format_gallery_cards(result):
    warning = "官方图库暂时连不上，当前显示本机已有参考。\n\n" if result.get("sync_status") == "offline" else ""
    if result.get("unavailable_matches"):
        warning+="已命中但未能核验预览的图卡有 "+str(len(result["unavailable_matches"]))+" 张。"+ " ".join(r['gallery_id'] for r in result['unavailable_matches'][:3])+"\n"
    if not result["results"]:
        return warning + "本机图库没有匹配且可预览的案例；请换图型或关键词。未开始绘图。"
    lines = []
    for index, card in enumerate(result["results"], 1):
        title = " ".join(card["title"].split()).replace("[", "").replace("]", "")
        title += "（已星标）" if card.get("starred") else ""
        title += "（推荐）" if card["recommended"] else ""
        lines.extend([f"{index}. {title}", "", f"![{title}]({quote(card['preview'], safe='/:-._~')})", "",
                      "可迁移层：" + "、".join(card["transfer_layers"]) + "。",
                      "所需输入：" + "；".join(card["required_inputs"]) + "。",
                      f"图库 ID：`{card['gallery_id']}`。" + ("本机参考图片。" if card["personal"] else
                      "示例数据为模拟数据。" if card["simulated"] else "数据性质按图库记录；当前输入适配待核。"),
                      f"选定后查图码：`{card['lookup_command']}`", ""])
        if card.get("original_gallery_id"):
            lines.append("同图正式卡 ID 为 "+card["original_gallery_id"]+"。")
        if card.get("completed_id") and not card.get("completed_binding"):
            lines.append("本地成图材料可按同源 ID 核对。"+chr(96)+card["local_replay_lookup"]+chr(96))
        if card.get("selection_note") and card.get("materials_listed"):
            lines.append({"paired":"已登记脚本与输入，复用前核验。","embedded":"数据在脚本内，先核实生成方式。",
                          "preview_only":"当前只有图片，可借用布局。","editable":"已登记可编辑源文件。",
                          "external_inputs":"需要另核外部输入。","incomplete":"配套材料尚不完整。"}[card["materials_listed"]])
        if card.get("selection_note"):
            lines.append("选择依据为"+card["selection_note"]+"。")
        if card.get("handoff_command") and result["next_action"] != "await-user-selection":
            lines.append(f"素材交接：`{card['handoff_command']}`。")
        if card.get("visual_study"):
            lines.append("逐图学习：" + card["visual_study"]["observation"])
        if card["source"]:
            lines.extend([f"[来源记录（仅溯源）]({card['source']})", ""])
        if card.get("resources") is not None:
            status = card["material_status"]
            lines.append({"paired": "本地已有脚本和示例数据，复用前核对字段与连接键。",
                          "embedded": "数据登记在脚本内，需核实生成方式。",
                          "external_inputs": "输入仅登记为外链，需核实并补齐实际用表。",
                          "preview_only": "仅有本地预览，不能确认代码复用。",
                          "incomplete": "本地素材不完整，先按同一 ID 补取缺件。",
                          "editable": "可编辑插图，按源文件逐对象核验。"}[status])
            if status == "editable":
                for ext, path in card["editable"].items():
                    lines.append(f"{ext.upper()}：<{path}>")
                continue
            lines.extend(card.get("resource_errors", []))
            for kind, label in (("code", "代码"), ("data", "数据")):
                paths = card["resources"][kind]
                locations = [f"<{p}>（在线）" if _https(p) else f"<{p}>" for p in paths]
                lines.append(label + "：" + ("；".join(locations) if locations else "未提供可用文件"))
            lines.append("")
    if result["next_action"] == "await-user-selection":
        lines.append("可按上面的编号选择参考图。选定后按 ID 核对素材，脚本与示例输入齐全时加 --handoff --reuse-dir 新目录。")
    else:
        lines.append("这是图库 ID，不是 learned_method_id；本次仅定位素材，未开始绘图。")
    return warning + "\n".join(lines)
