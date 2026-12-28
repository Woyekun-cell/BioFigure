"""Local retrieval of complete, ordered figure manifests. Never run source scripts."""
import argparse
from collections import Counter
import csv
import hashlib
import json
import math
import os
from pathlib import Path, PureWindowsPath
import re

import personal_style


REQUIRED = {"分图位置", "内容", "终版PDF", "绘图输入", "绘图脚本", "拼版脚本"}
# Search for filename cues, not claims that a particular geometry was rendered.
ALIASES = {"冲积": "alluvial", "桑基": "sankey", "交集": "upset", "气泡": "bubble",
           "堆叠": "stack", "柱状": "bars", "热图": "heatmap", "密度": "density",
           "轨道": "tracks", "山脊": "ridges", "棒棒糖": "lollipop", "主成分": "pca",
           "系统发育树": "tree", "物种树": "tree", "系统树": "tree"}


def _file(root, name):
    if not name or PureWindowsPath(name).anchor or "\\" in name or ".." in Path(name).parts:
        raise ValueError("unsafe path")
    path = (root / name).resolve(strict=True)
    if not path.is_relative_to(root) or not path.is_file() or not path.stat().st_size:
        raise ValueError("invalid or empty file")
    return path


def _panel(root, row):
    panel = dict(position=row["分图位置"].strip(), content=row["内容"].strip())
    if not panel["position"] or not panel["content"]:
        raise ValueError("blank panel")
    fields = []
    for key, column in (("inputs", "绘图输入"), ("scripts", "绘图脚本"), ("assembly", "拼版脚本")):
        panel[key] = [part.strip() for part in row[column].split("|")]
        for name in panel[key]:
            path = _file(root, name)
            if key == "inputs" and path.suffix.lower() in {".csv", ".tsv"}:
                with path.open(encoding="utf-8-sig", newline="") as stream:
                    delimiter = "," if path.suffix.lower() == ".csv" else "\t"
                    header = next(csv.reader(stream, delimiter=delimiter), [])
                    if not any(header):
                        raise ValueError("blank header")
                    fields.extend(x.strip() for x in header if x.strip())
    panel["fields"] = list(dict.fromkeys(fields))
    return panel


def build(package: Path) -> dict:
    root = Path(package).resolve(strict=True)
    source = _file(root, "Index.tsv")
    groups = {}
    with source.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream, delimiter="\t")
        if not REQUIRED.issubset(reader.fieldnames or []):
            raise ValueError("Index.tsv lacks panel, PDF, input or script columns")
        for row in reader:
            groups.setdefault((row["终版PDF"] or "").strip(), []).append(row)
    figures, skipped = [], []
    for pdf, rows in groups.items():
        figure = Path(pdf).stem
        try:
            if len(rows) < 2:
                raise ValueError("single panel")
            if not pdf.lower().endswith(".pdf"):
                raise ValueError("not a PDF")
            with _file(root, pdf).open("rb") as stream:
                if stream.read(5) != b"%PDF-":
                    raise ValueError("bad PDF signature")
            panels = [_panel(root, row) for row in rows]
            if len({p["position"] for p in panels}) != len(panels):
                raise ValueError("duplicate panel position")
            figures.append(dict(figure=figure, pdf=pdf, panels=panels))
        except (OSError, ValueError, RuntimeError, AttributeError, csv.Error) as exc:
            reason = str(exc) if type(exc) is ValueError else type(exc).__name__
            skipped.append(dict(figure=figure, reason=reason))
    return dict(version=1, index_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
                figures=figures, skipped=skipped)


def save(index, path: Path):
    data = json.dumps(index, ensure_ascii=False, separators=(",", ":")) + "\n"
    path = Path(path).expanduser()
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "x", encoding="utf-8", opener=lambda name, flags: os.open(name, flags, 0o600)) as stream:
        stream.write(data)


def _terms(text):
    terms = set()
    for word in re.findall(r"[a-z0-9]+(?:_[a-z0-9]+)*|[\u4e00-\u9fff]+", text.casefold()):
        if word.isascii():
            terms.update(w for w in [word, *word.split("_")] if len(w) > 1 and not w.isdigit())
        else:
            for part in re.split("[的和及与]", word):
                for n in range(2, min(9, len(part) + 1)):
                    terms.update(part[i:i+n] for i in range(len(part) - n + 1))
    return terms - {"的图", "数据", "生物", "细胞", "样本", "坐标", "时间", "比较", "the", "and", "for"}


def _distinct(terms):
    # A phrase and its overlapping substrings provide one piece of evidence.
    return {t for t in terms if not any(t != other and t in other for other in terms)}


def _panel_matches(panel, query):
    matches = {}
    for key in ("content", "scripts", "inputs", "fields", "assembly"):
        values = [panel[key]] if key == "content" else panel[key]
        for value in values:
            if key in {"inputs", "scripts", "assembly"}:
                value = Path(value).stem
            for term in query & _terms(value):
                matches.setdefault(term, (key, value))
    return {term: matches[term] for term in _distinct(matches)}


def _rank(figures, text):
    query = _terms(text) | {word for alias, word in ALIASES.items() if alias in text}
    # Current PDF identifiers take precedence over old script names after renumbering.
    explicit = {re.sub(r"^(s|fig)0+(\d+)$", r"\1\2", w) for w in query if re.fullmatch(r"(s|fig)\d+", w)}
    candidates, freq = [], Counter()
    for item in figures:
        figure = item["figure"].casefold()
        if explicit and re.sub(r"^(s|fig)0+(\d+)$", r"\1\2", figure) not in explicit:
            continue
        matches = [_panel_matches(panel, query) for panel in item["panels"]]
        terms = _distinct(set().union(*matches))
        if explicit or figure in query:
            terms.add(figure)
        if terms:
            freq.update(terms)
            candidates.append((item, matches, terms))
    hits = []
    for item, matches, terms in candidates:
        # Each cue counts once per plate. Coverage across panels breaks ties.
        score = sum(1 + math.log((len(figures) + 1) / (freq[t] + 1)) for t in sorted(terms))
        score *= 1 + .1 * sum(bool(m) for m in matches)
        panels = []
        for panel, match in zip(item["panels"], matches):
            evidence = {key + ":" + value for key, value in match.values() if key != "content"}
            panels.append(dict(position=panel["position"], content=panel["content"],
                               matched=sorted(match), evidence=sorted(evidence)))
        hits.append(dict(figure=item["figure"], pdf=item["pdf"], panels=panels,
                         matched=sorted(terms), score=round(score, 4)))
    return sorted(hits, key=lambda hit: (-hit["score"], hit["figure"]))


def lookup(text: str, path=None, limit=2):
    if not text or limit < 1:
        return []
    path = Path(path) if path is not None else personal_style.default_path().with_name("plate-memory.json")
    try:
        index = json.loads(path.read_text(encoding="utf-8"))
        if index.get("version") != 1:
            return []
        hits = _rank(index["figures"], text)[:limit]
        # Optional private locator. No source paths in the shareable index.
        pointer = path.with_suffix(".source")
        if hits and pointer.is_file():
            try:
                root = Path(pointer.read_text(encoding="utf-8").strip()).resolve(strict=True)
                if hashlib.sha256(_file(root, "Index.tsv").read_bytes()).hexdigest() == index["index_sha256"]:
                    for hit in hits:
                        hit["package"] = str(root)
                        hit["pdf"] = str(_file(root,hit["pdf"]))
                        source = next(f for f in index["figures"] if f["figure"]==hit["figure"])
                        for result, panel in zip(hit["panels"],source["panels"]):
                            if result["matched"]:
                                result.update({k:panel[k] for k in ("scripts","inputs","assembly")})
            except (OSError,ValueError,StopIteration):
                pass
        return hits
    except (OSError, ValueError, TypeError, AttributeError, KeyError):
        return []


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--learn", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--bind", action="store_true", help="Bind a separate local source locator to an existing, identical index")
    args = parser.parse_args()
    index = build(args.learn)
    if args.bind:
        if json.loads(args.output.read_bytes()) != index:
            parser.error("索引与来源不一致，不能绑定")
        with open(args.output.with_suffix(".source"), "x", encoding="utf-8",
                  opener=lambda name, flags: os.open(name, flags, 0o600)) as f:
            f.write(str(args.learn.resolve(strict=True)))
    else:
        save(index, args.output)
    print(json.dumps(dict(figures=len(index["figures"]), panels=sum(len(f["panels"]) for f in index["figures"]),
                          skipped=index["skipped"]), ensure_ascii=False))


if __name__ == "__main__":
    main()
