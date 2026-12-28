"""Check independent objects against a pre-drawing parts list, not just a group count."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import posixpath
import subprocess
import sys
from xml.etree import ElementTree as ET
from zipfile import BadZipFile, ZipFile

# Only auto-run the audited, stdlib-only validator (cell_su7 6397b07). Other
# installations must be selected explicitly. No upload or remote recognition.
VALIDATOR_SHA = "9667e8185197bf038e7a89c5f94bd2169b09172fe9dd33816437f2fbff207690"


def validate_svg(svg, validator):
    if not validator:
        work = Path(__file__).resolve().parents[2] / "work"
        candidates = work.glob("*/cell_su7/plugins/cell_su7/skills/cell_su7/scripts/validate_vector_svg.py")
        validator = next((p for p in candidates if hashlib.sha256(p.read_bytes()).hexdigest() == VALIDATOR_SHA), None)
    if not validator or not validator.is_file():
        raise ValueError("Provide --cell-su7 /path/to/trusted/validate_vector_svg.py")
    run = subprocess.run([sys.executable, "-I", str(validator), "--svg", str(svg), "--strict-ids"],
                         capture_output=True, text=True, timeout=60)
    if not run.stdout.strip():
        raise ValueError(run.stderr.strip() or "cell_su7 returned no audit")
    result = json.loads(run.stdout)
    if (run.returncode or result.get("status") != "PASS" or not result.get("strict_ids")
            or result.get("sha256") != hashlib.sha256(svg.read_bytes()).hexdigest()):
        raise ValueError("cell_su7 validation failed: " + str(result.get("errors", [])))
    return result["sha256"]


def slide_tree(path, number):
    # File basenames need not follow the order displayed by PowerPoint.
    with ZipFile(path) as z:
        slide_ids = ET.fromstring(z.read("ppt/presentation.xml")).findall("{*}sldIdLst/{*}sldId")
        if not 1 <= number <= len(slide_ids):
            raise ValueError("Slide number out of range")
        rid = slide_ids[number-1].get("{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id")
        rels = ET.fromstring(z.read("ppt/_rels/presentation.xml.rels"))
        target = next((r.get("Target") for r in rels if r.get("Id") == rid and r.get("TargetMode") != "External"), None)
        if not target:
            raise ValueError("Slide relationship is missing")
        name = posixpath.normpath(posixpath.join("ppt", target)).lstrip("/")
        return ET.fromstring(z.read(name)).find("{*}cSld/{*}spTree")


def inspect(root, expected, ppt=False):
    if root is None:
        raise ValueError("Missing slide shape tree")
    fmt = "PPTX" if ppt else "SVG"
    group = "grpSp" if ppt else "g"
    problems = []
    def tag(node):
        return node.tag.rsplit("}", 1)[-1]
    def name(node):
        if not ppt:
            return node.get("id")
        props = node.find("*/{*}cNvPr")
        return props.get("name") if props is not None else None
    if ppt and any(tag(n) in {"pic", "blip"} for n in root.iter()):
        problems.append("picture in vector slide")
    for key, parts in expected.items():
        matches = [n for n in root.iter() if tag(n) == group and name(n) == key]
        if len(matches) != 1 or matches[0] not in root:
            problems.append(f"{key}: expected one direct top-level group")
            continue
        obj = matches[0]
        if ppt and any(n.get(flag) in ("1", "true") for n in obj.iter()
                       for flag in ("noSelect", "noMove", "noUngrp")):
            problems.append(f"{key}: locked")
        ids = [name(n) for n in obj if tag(n) not in {"nvGrpSpPr", "grpSpPr", "extLst", "title", "desc", "metadata", "defs"}]
        if not ids or not any(tag(n) in ({"sp", "cxnSp", "graphicFrame"} if ppt else
                                          {"path","rect","circle","ellipse","line","polyline","polygon","text"}) for n in obj.iter()):
            problems.append(f"{key}: empty")
        for part in parts:
            if ids.count(part) != 1:
                problems.append(f"{key}: expected one direct part {part}")
    return [f"{fmt} {p}" for p in problems]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--svg", required=True, type=Path)
    cli.add_argument("--objects", required=True, type=Path, help="JSON mapping each independent group ID to its required direct part IDs")
    cli.add_argument("--pptx", type=Path)
    cli.add_argument("--slide", type=int, default=1)
    cli.add_argument("--cell-su7", type=Path, help="Trusted local cell_su7 validate_vector_svg.py")
    a = cli.parse_args()
    try:
        expected = json.loads(a.objects.read_text(encoding="utf-8"))
        if not isinstance(expected, dict) or not expected or not all(
                k.strip() and isinstance(v, list) and all(isinstance(x, str) and x.strip() for x in v)
                for k, v in expected.items()):
            raise ValueError("Expected a nonempty JSON object mapping group IDs to lists of part IDs")
        digest = validate_svg(a.svg, a.cell_su7)
        errors = inspect(ET.parse(a.svg).getroot(), expected)
        if a.pptx:
            errors.extend(inspect(slide_tree(a.pptx, a.slide), expected, ppt=True))
    except (OSError, ValueError, ET.ParseError, BadZipFile, KeyError, subprocess.TimeoutExpired) as e:
        cli.error(str(e))
    print(json.dumps({"structure": "FAIL" if errors else "PASS", "cell_su7": "PASS",
                      "svg_sha256": digest, "required_groups": len(expected),
                      "slide": a.slide if a.pptx else None, "errors": errors}, ensure_ascii=False))
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
