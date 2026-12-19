"""Offer existing local gallery images; selection never starts a drawing job."""
import json
import os
from hashlib import sha256
from http.client import HTTPException
from pathlib import Path, PurePosixPath
import re
import shlex
from urllib.parse import quote, urlsplit

from PIL import Image

from figure_reference_search import build_catalog, rank_catalog, TYPE_ALIASES, _tags
from gallery_cache import DEFAULT_BASE, OnlineGallery, _relative
from personal_style import default_path, list_references

ROOT = Path(__file__).resolve().parents[1]
STRUCTURES = {
    "faceted": r"分面|facets?|faceted", "stacked": r"堆积|堆叠|stacked",
    "half": r"半小提琴|半环|half[- ]", "dendrogram": r"聚类树|树状图|dendrogram",
    "map": r"地图|locator map|geographic", "upset": r"upset", "venn": r"venn|韦恩",
    "bar": r"柱图|柱状|柱形|条形|\bbars?\b", "annotated": r"注释|annotation",
    "clustered": r"聚类|cluster", "within-group": r"组内|分组内|within[- ]group",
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


def _chart_text(row):
    value = row.get("chart") or row.get("title", {})
    return " ".join(str(v) for v in value.values()) if isinstance(value, dict) else str(value)


def _sample_matrix(query):
    return (re.search(r"样本|samples?|分组|groups?", query, re.I)
            and re.search(r"矩阵|matrix|表达|丰度|expression|abundance", query, re.I)
            and not re.search(EXTRA_MATRIX_RESULTS, query, re.I))


def _structure(card, row):
    structural = set(card["type_tags"])
    structural.update(key for key, pattern in STRUCTURES.items() if re.search(pattern, _chart_text(row), re.I))
    return tuple(sorted(structural or {card["primary_category"]}))


def _transfer_details(structure, row):
    text = _chart_text(row)
    labels = {"heatmap": "热图主体", "annotated": "行/列注释", "clustered": "聚类",
        "within-group": "分组内聚类", "module": "模块注释", "triangle": "三角矩阵",
        "upper-triangle": "上三角", "lower-triangle": "下三角", "violin": "小提琴分布",
        "boxplot": "箱线分布", "bubble": "大小编码气泡", "tree": "系统树",
        "circular": "环形布局", "bar": "柱形轨道", "map": "定位地图",
        "sankey": "流向连接", "upset": "交集矩阵与计数", "raincloud": "云雨分布",
        "stacked": "堆积计数", "faceted": "分面", "trajectory": "轨迹",
        "network": "网络连接", "dendrogram": "聚类树", "venn": "集合交叠", "forest": "效应与区间",
        "row-trend": "按矩阵列序展示的行趋势"}
    layers = [labels[key] for key in structure if key in labels]
    inputs = []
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
    if re.search(r"差异|differential", text, re.I):
        inputs.append("对应差异分析结果及比较定义；不能把普通表达矩阵当统计结果")
    if "bubble" in structure or "dotplot" in structure:
        inputs.append("颜色与大小的数值映射；若大小为细胞比例，需对应比例矩阵")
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
    intro = row.get("intro", {})
    description = " ".join(map(str, intro.values())) if isinstance(intro, dict) else str(intro)
    return ("heatmap" in _tags(title, TYPE_ALIASES) and re.search(TEMPORAL, title, re.I)
            and re.search(CORRELATION, title + " " + description, re.I))


def gallery_cards(query, limit=3, case_id=None, directory=None, category=None, *, offline=False, refresh=False):
    if not 1 <= limit <= 3:
        raise ValueError("gallery cards limit must be between 1 and 3")
    profile = default_path().resolve()
    explicit = directory is not None
    cache = profile.parent / "gallery" / profile.stem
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
        raise ValueError("Local gallery.json is missing; supply --gallery-dir or start gallery-web once")
    else:
        rows = []  # Personal imports are still available without a bundled official library.
    if not isinstance(rows, list) or any(not isinstance(r, dict) or not isinstance(r.get("id"), str) for r in rows):
        raise ValueError("Invalid local gallery figures")
    if len({r["id"] for r in rows}) != len(rows):
        raise ValueError("Duplicate gallery IDs")
    # Only the profile resolver, never catalogue metadata, may introduce private images.
    rows = [r for r in rows if not r.get("personal") and not r["id"].startswith("image-")]
    starred = set()
    if not explicit:
        from gallery_personal import personal_rows
        from gallery_web import read_curation
        curated = read_curation(profile.with_name(profile.stem + "-gallery.sqlite"))
        rows += personal_rows(profile)
        rows = [{**r, **curated["edits"].get(r["id"], {})} for r in rows if r["id"] not in curated["hidden"]]
        starred = {ref["id"] for ref in list_references(profile) if ref["starred"]}
    # References the user refused stay out of fresh recommendations, but an explicit ID still opens.
    rejected = {ref["id"] for ref in list_references(profile) if ref.get("rejected")} if profile.is_file() else set()
    if rejected and not case_id:
        rows = [r for r in rows if r["id"] not in rejected]
    by_id, entries, previews = {}, [], {}
    for row in rows:
        if row.get("personal"):
            from gallery_personal import safe_personal_image
            try:
                preview = safe_personal_image(profile, row["id"])
            except (OSError, ValueError):
                continue
        elif official_cache:
            preview = directory / _relative(row["thumbnail"])
        else:
            preview = _local(directory, row.get("image")) or _local(directory, row.get("thumbnail"))
        if preview is None:
            continue
        ident = row["id"]
        by_id[ident], previews[ident] = row, preview
        entries.append({"method_id": ident, "title": _text(row.get("chart") or row.get("title")),
            "source_record": "gallery.json", "collection": "local-gallery",
            "learned_contract": {"chart": row.get("chart", row.get("title", {})),
                "intent": row.get("intro", {}), "category": row.get("category", ""),
                "local_reference_image": str(preview)}})
    catalog = build_catalog({"entries": entries})
    if category:
        from find_figure_reference import _category
        key = _category(category)
        catalog["cards"] = [c for c in catalog["cards"] if key in c["categories"]]
    if case_id and case_id not in {c["method_id"] for c in catalog["cards"]}:
        raise ValueError("unknown gallery ID or no local preview: " + case_id)
    wanted = _tags(query, TYPE_ALIASES)
    temporal_query = (not case_id and "heatmap" in wanted
                      and re.search(TEMPORAL, query, re.I) and re.search(CORRELATION, query, re.I))
    matrix_input = not case_id and "heatmap" in wanted and _sample_matrix(query)
    sample_matrix = matrix_input and wanted == {"heatmap"}
    if matrix_input:
        incompatible = EXTRA_MATRIX_RESULTS + (r"|环形|circular|circos" if sample_matrix else "")
        catalog["cards"] = [c for c in catalog["cards"]
                            if not re.search(incompatible, _chart_text(by_id[c["method_id"]]), re.I)]
    rank_query = "heatmap 热图 samples 样本 group 分组 annotation 注释" if sample_matrix else query
    # Bilingual gallery titles may name the bar layers as stacked composition.
    if wanted == {"sankey", "bar"} and re.search(STRUCTURES["stacked"], query, re.I):
        for card in catalog["cards"]:
            if re.search(r"(?:alluvial|sankey).*(?:composition|stacked)|(?:流向|桑基).*(?:堆积|堆叠)",
                         _chart_text(by_id[card["method_id"]]), re.I):
                card["type_tags"] = sorted(set(card["type_tags"]) | wanted)
    ranked = (rank_catalog(catalog, rank_query, len(entries) or 1, case_id) if query.strip() or case_id
              else [dict(c, score=0, match_reasons=["gallery-browse"]) for c in catalog["cards"]])
    preferred = set()
    if temporal_query:
        required_geometry = wanted - {"trajectory"}
        combined = dict(catalog, cards=[c for c in catalog["cards"]
                                        if required_geometry <= set(c["type_tags"])
                                        and _temporal_correlation(by_id[c["method_id"]])])
        preferred = {c["method_id"] for c in combined["cards"]}
        candidates = rank_catalog(combined, "热图 heatmap", len(entries) or 1)
        present = {c["method_id"] for c in ranked}
        ranked.extend(c for c in candidates if c["method_id"] not in present)
    layout_only = matrix_input and not sample_matrix and not ranked
    if layout_only:
        geometry = " ".join(TYPE_ALIASES[key][0] for key in sorted(wanted))
        ranked = rank_catalog(catalog, geometry, len(entries) or 1)
    def matrix_fit(card):
        shape = set(_structure(card, by_id[card["method_id"]]))
        sample_annotation = re.search(r"样本.*注释|sample.*annotat|column.*annotat", _chart_text(by_id[card["method_id"]]), re.I)
        return 3 * ("within-group" in shape) + 2 * ("annotated" in shape) + 2 * bool(sample_annotation) + ("clustered" in shape) - 2 * ("module" in shape)
    # Give compatible favorites the weight of one matched title term.
    # Geometry, data-fit filters and exact-ID lookups still take precedence.
    def preference_score(card):
        boost = 8 if query.strip() and not case_id and card["method_id"] in starred else 0
        return card["score"] + boost

    ranked.sort(key=lambda c: (-int(c["method_id"] in preferred),
                                -matrix_fit(c) if sample_matrix else 0,
                               -len(wanted & _tags(_chart_text(by_id[c["method_id"]]), TYPE_ALIASES)),
                               -preference_score(c), -c["score"],
                               bool(by_id[c["method_id"]].get("simulated")),
                               -len(c["type_tags"]), c["method_id"]))
    results, structures, hashes = [], set(), set()
    downloads_left = 0 if sync_state in {"offline", "offline-requested"} else 2 * limit
    for card in ranked:
        ident = card["method_id"]
        row = by_id[ident]
        structure = _structure(card, row)
        if structure in structures:
            continue
        preview = previews[ident]
        try:
            if official_cache and not row.get("personal"):
                try:
                    preview = remote.ensure(row["thumbnail"], download=False)
                except FileNotFoundError:
                    try:
                        preview = remote.ensure(row["image"], download=False)
                    except FileNotFoundError:
                        if not downloads_left:
                            continue
                        downloads_left -= 1
                        preview = remote.ensure(row["thumbnail"], timeout=5)
            with Image.open(preview) as image:
                image.verify()
            fingerprint = sha256(preview.read_bytes()).hexdigest()
        except (OSError, ValueError, HTTPException):
            continue
        if fingerprint in hashes:
            continue
        structures.add(structure)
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
        if case_id:
            from gallery_visual_learning import visual_study
            study = visual_study(ident, fingerprint)
            if study:
                item["visual_study"] = study
        item["transfer_layers"], item["required_inputs"] = _transfer_details(structure, row)
        if layout_only:
            item["required_inputs"].append("本次按指定图型找到布局参考，需另核当前矩阵与各图层的数据映射")
        if sample_matrix and "annotated" in structure:
            item["required_inputs"].append("其它注释仅在提供对应列时启用，可先省略")
        if not explicit:
            options = "--cards --offline" if offline else "--cards"
            item["lookup_command"] = f"biofigure find {options} --case-id " + shlex.quote(ident)
        if not item["personal"]:
            item["handoff_command"] = item["lookup_command"] + " --handoff"
        if case_id:
            from gallery_handoff import project_resources, is_script
            archived = project_resources(directory, ident)
            resources = {}
            for kind in ("code", "data"):
                resources[kind] = []
                recovered = {entry["sha256"] for entry in archived.get(kind, [])}
                for asset in row.get("resources", {}).get(kind, []):
                    if not isinstance(asset, dict):
                        continue
                    location = _asset_location(directory, asset, official_cache)
                    raw = asset.get("url")
                    required = isinstance(raw, str) and not _https(raw) and (kind == "data" or is_script(raw))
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
        results.append(item)
        if len(results) == limit:
            break
    local_count = (sum(bool(path.is_file() or _local(directory, by_id[key].get("image")))
                       for key, path in previews.items()) if official_cache else len(entries))
    return {"mode": "local-gallery-cards", "id_namespace": "gallery", "query": query,
        "gallery_directory": str(directory), "indexed_records": len(rows), "candidate_records": len(entries),
        "previewable_records": local_count,
        "sync_status": sync_state,
        "results": results, "next_action": "selected-gallery-lookup" if case_id else "await-user-selection"}


def format_gallery_cards(result):
    warning = "官方图库暂时连不上，当前显示本机已有参考。\n\n" if result.get("sync_status") == "offline" else ""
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
        if card.get("handoff_command") and result["next_action"] != "await-user-selection":
            lines.append(f"绘图交接：`{card['handoff_command']}`。先读原脚本和示例表，将新数据映射到原字段，保留原绘图层。")
        if card.get("visual_study"):
            lines.append("逐图学习：" + card["visual_study"]["observation"])
        if card["source"]:
            lines.extend([f"[图库登记的原始来源]({card['source']})", ""])
        if card.get("resources") is not None:
            if not card.get("local_scripts"):
                lines.append("缺本地绘图脚本，先核对下方来源。仅凭预览不能确认代码复用。")
            lines.extend(card.get("resource_errors", []))
            for kind, label in (("code", "代码"), ("data", "数据")):
                paths = card["resources"][kind]
                locations = [f"<{p}>（在线）" if _https(p) else f"<{p}>" for p in paths]
                lines.append(label + "：" + ("；".join(locations) if locations else "未提供可用文件"))
            lines.append("")
    if result["next_action"] == "await-user-selection":
        lines.append("可按上面的编号选择参考图。选定后执行该卡查图码命令并加 --handoff --reuse-dir 新目录，先读脚本和示例表。")
    else:
        lines.append("这是图库 ID，不是 learned_method_id；本次仅定位素材，未开始绘图。")
    return warning + "\n".join(lines)
