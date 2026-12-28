"""Generate a local, editable matrix draft from a wide observation table."""
import argparse
import csv
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys
import tempfile

from gallery_reference_cards import gallery_cards
from profile_figure_data import _read_table, profile


ROOT = Path(__file__).resolve().parents[1]
ALIASES = {
    "unit": {"sample", "sampleid", "specimen", "specimenid", "subjectid", "plant", "样本", "样本编号"},
    "group": {"group", "condition", "treatment", "cohort", "species", "处理组", "分组"},
    "time": {"time", "visit", "hour", "hours", "day", "days", "week", "weeks", "时间", "天数"},
}
ROUTES = {
    "temporal": ("时序相关性热图", "cc93616437c3e7145a41", "trajectory.R"),
    "grouped": ("样本注释热图（分组内聚类） 表达矩阵", "7205023a3ef37aa5c27f", "samples.R"),
}


def bind_role(names, role, declared):
    if declared:
        if declared not in names:
            raise ValueError(f"Unknown --{role}: {declared}")
        return declared
    matches = [n for n in names if n.casefold().replace("_", "").replace(" ", "") in ALIASES[role]]
    if len(matches) == 1:
        return matches[0]
    if not matches and role == "time":
        return None
    raise ValueError(f"Specify --{role}; candidates: {matches or names}")


def plan(args):
    source, names, rows = _read_table(args.input, strict=True)
    mapping = {r: bind_role(names, r, getattr(args, r)) for r in ALIASES}
    roles = [v for v in mapping.values() if v]
    if len(set(roles)) != len(roles):
        raise ValueError("Unit, group and time roles must be distinct")
    columns = {n: list(col) for n, col in zip(names, zip(*rows))}
    for r in roles:
        if any(not v.strip() for v in columns[r]):
            raise ValueError(f"Missing {r} key")
    ids = columns[mapping["unit"]]
    if len(ids) != len(set(ids)):
        raise ValueError("This adapter requires unique observation-unit IDs; resolve repeated or nested sampling.")
    route = args.intent if args.intent != "auto" else ("temporal" if mapping["time"] else "grouped")
    groups = sorted(set(columns[mapping["group"]]))
    if len(groups) < 2:
        raise ValueError("Group comparison requires at least two groups")
    if route == "temporal":
        if not mapping["time"] or len(groups) != 2:
            raise ValueError("Dual-triangle comparison requires two groups and an explicit numeric visit column")
        visits = {float(v) for v in columns[mapping["time"]]}
        if not all(map(math.isfinite, visits)) or len(visits) < 8:
            raise ValueError("This descriptive temporal adapter requires at least eight finite visits")
    elif mapping["time"]:
        raise ValueError("Grouped-sample clustering would discard the visit order; use temporal or a custom design")
    missing = list(dict.fromkeys(["", *args.missing_token]))
    features = args.feature or [n for n in names if n not in roles]
    if not args.feature:
        metadata = [n for n in features if n.casefold().replace("_", "") in {
            "age", "sex", "batch", "batchid", "plate", "plateid", "replicate", "replicateid", "id"}]
        if metadata:
            raise ValueError(f"Potential metadata among measurements: {metadata}; select measured --feature columns")
    if len(set(features)) != len(features) or not set(features) <= set(names) - set(roles):
        raise ValueError("Feature columns must be distinct measurements, separate from identity and design")
    for n in features:
        try:
            valid = [float(v) for v in columns[n] if v not in missing]
        except ValueError:
            valid = None
        if valid is None or not all(map(math.isfinite, valid)):
            raise ValueError(f"Column {n!r} is mixed or nonfinite; specify measurements with --feature or declare a missing token")
    if len(features) < 2:
        raise ValueError("A multivariate draft needs at least two measured features")
    highlights = list(dict.fromkeys(args.highlight or []))
    if highlights and (route != "temporal" or not set(highlights) <= set(features)):
        raise ValueError("--highlight needs measured feature IDs from the temporal draft")
    query, compatible_id, adapter = ROUTES[route]
    cards = gallery_cards(query, directory=args.gallery_dir)["results"]
    reference = next((card for card in cards if card["gallery_id"] == compatible_id), None)
    if not reference:
        raise ValueError(f"No locally previewable, supported reference for {query}; use find --cards to inspect alternatives")
    material = gallery_cards("", directory=args.gallery_dir, offline=True, case_id=compatible_id)["results"][0]
    local_code = [Path(path) for path in material["resources"]["code"] if Path(path).is_file()]
    symbol = ("dynamics similarity and participant Spearman -> two condition-specific correlations "
              "of matched visit means; a new estimand, not paper reproduction" if route == "temporal"
              else "replace fixed 16x38 matrix and age annotation with actual feature/sample keys and declared group")
    info = dict(source=source, mapping=mapping, features=features, missing=missing, groups=groups,
                observations=len(rows), route=route, gallery_id=compatible_id, preview=reference["preview"],
                recipe_version=f"matrix-draft/{route}/" + ("2" if route == "temporal" else "1"),
                highlights=highlights,
                preview_sha256=reference["preview_sha256"], reference_query=query,
                source_mode="adaptation", adaptation=symbol,
                reference_code=[{"path": str(p), "sha256": hashlib.sha256(p.read_bytes()).hexdigest()} for p in local_code],
                assumption="One independent observation per row; selected numeric columns are comparable measurement features.")
    style = ROOT / "scripts/figure_style.R"
    info["style_helper"] = {"path": str(style), "sha256": hashlib.sha256(style.read_bytes()).hexdigest()}
    return info, adapter


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("--output", type=Path, help="new output directory; required unless --plan")
    parser.add_argument("--plan", action="store_true", help="inspect data and show the reference before drawing")
    parser.add_argument("--intent", choices=["auto", *ROUTES], default="auto")
    parser.add_argument("--query", help="Other chart families: retrieve reference images, code and input profile for the host agent")
    parser.add_argument("--case-id", help="Selected gallery reference for --query")
    for name in ALIASES:
        parser.add_argument("--" + name, help=f"explicit {name} column")
    parser.add_argument("--feature", action="append", help="measurement to include; repeat for multiple columns")
    parser.add_argument("--highlight", action="append", help="label a prespecified temporal feature (repeatable); default: cluster medoids")
    parser.add_argument("--missing-token", action="append", default=[])
    parser.add_argument("--gallery-dir", type=Path)
    args = parser.parse_args()
    if not args.plan and not args.output:
        parser.error("specify --output or --plan")
    if args.case_id and not args.query:
        parser.error("--case-id requires --query")
    try:
        if args.query:
            facts = profile(args.input, missing_tokens=args.missing_token)
            found = gallery_cards(args.query, directory=args.gallery_dir, case_id=args.case_id,
                                  offline=True if args.case_id else None)
            if not found["results"]:
                raise ValueError("No matching local reference; inspect data roles and choose another query")
            brief = dict(status="HOST_ADAPTATION_REQUIRED", question=args.query, profile=facts,
                         candidates=found["results"], selected_id=args.case_id)
            if args.case_id and not found["results"][0]["personal"]:
                from gallery_handoff import handoff_fields
                brief["prepare_fields"] = handoff_fields(found)
                brief["next_action"] = "Read the selected script and example data. Map the new table to its fields before editing any plot layer."
            if not args.plan:
                args.output.mkdir(parents=True, exist_ok=False)
                (args.output / "adaptation.json").write_text(json.dumps(brief, ensure_ascii=False, indent=2),
                                                            encoding="utf-8")
            print(json.dumps(brief, ensure_ascii=False))
            return 0
        info, adapter = plan(args)
        if args.plan:
            print(json.dumps(dict(status="CANDIDATE", **info), ensure_ascii=False, indent=2))
            return 0
        out = args.output.resolve()
        out.mkdir(parents=True, exist_ok=False)
        templates = ROOT / "examples/matrix-drafts"
        # JSON-encode twice: the outer literal safely quotes paths and column names in R.
        config = json.dumps(json.dumps(info, ensure_ascii=False), ensure_ascii=False)
        template_files = [templates / f for f in ("input.R", adapter, "export.R")]
        code = "\n".join([f"cfg <- jsonlite::fromJSON({config})",
                          *(f.read_text(encoding="utf-8") for f in template_files)])
        script = out / "render.R"
        script.write_text(code, encoding="utf-8")
        with tempfile.TemporaryDirectory(dir=out) as scratch:
            proc = subprocess.run(["Rscript", "--vanilla", str(script)], cwd=scratch, capture_output=True, text=True)
            if proc.returncode:
                raise ValueError(proc.stderr.strip() or "R renderer failed")
            for artifact in Path(scratch).iterdir():
                artifact.replace(out / artifact.name)
        result = dict(status="DRAFT", **info, output=str(out),
                      renderer_sha256=hashlib.sha256(script.read_bytes()).hexdigest())
        (out / "receipt.json").write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding="utf-8")
        print(json.dumps(result, ensure_ascii=False))
        return 0
    except (ValueError, OSError, csv.Error) as exc:
        print(json.dumps({"status": "BLOCKED", "reason": str(exc)}, ensure_ascii=False), file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
