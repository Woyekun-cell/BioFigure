#!/usr/bin/env python3
"""Validate BioFigure palette-library structure and opaque sRGB values."""
from pathlib import Path
import csv
import hashlib
import math
import re
import sys
import yaml

ROOT = Path(__file__).resolve().parents[1]
path = ROOT / "palettes/palette-library.yaml"
doc = yaml.safe_load(path.read_text(encoding="utf-8"))
errors = []
palettes = doc.get("palettes", [])
ids = [p.get("id") for p in palettes]
if len(palettes) < 18:
    errors.append("at least 18 palettes required")
if len(ids) != len(set(ids)):
    errors.append("palette ids must be unique")
if {p.get("kind") for p in palettes} != {"categorical", "sequential", "diverging"}:
    errors.append("categorical, sequential and diverging palettes are all required")
for p in palettes:
    colors = p.get("colors")
    for key in ("id", "label", "kind", "cvd_status", "source", "recommended_for"):
        if not p.get(key):
            errors.append(f"{p.get('id')}: missing {key}")
    if not isinstance(colors, list) or len(colors) < 3:
        errors.append(f"{p.get('id')}: at least three colors required")
        continue
    if any(not re.fullmatch(r"#[0-9A-F]{6}", str(c)) for c in colors):
        errors.append(f"{p.get('id')}: colors must be uppercase opaque #RRGGBB")
    if len(colors) != len(set(colors)):
        errors.append(f"{p.get('id')}: duplicate colors")
    if p.get("kind") == "categorical" and p.get("max_categories") != len(colors):
        errors.append(f"{p.get('id')}: max_categories must equal available colors")
    if p.get("kind") == "diverging" and not p.get("center_semantics"):
        errors.append(f"{p.get('id')}: diverging palette requires center_semantics")
    lookup = p.get("lookup_table")
    if lookup:
        target = (ROOT / lookup.get("path", "")).resolve()
        if not target.is_relative_to((ROOT / "palettes").resolve()) or not target.is_file():
            errors.append(f"{p.get('id')}: lookup must be a local palettes/ file")
            continue
        if hashlib.sha256(target.read_bytes()).hexdigest() != lookup.get("sha256"):
            errors.append(f"{p.get('id')}: lookup SHA256 mismatch")
        try:
            rows = [r for r in csv.DictReader(target.open()) if r["palette_id"] == p["id"]]
            positions = [float(r["position"]) for r in rows]
            count = lookup.get("rows")
            if len(rows) != count or len(rows) < 256 or any(
                    not math.isfinite(x) or abs(x - i / (len(rows)-1)) > 1e-12
                    for i, x in enumerate(positions)):
                errors.append(f"{p.get('id')}: lookup requires full evenly sampled [0,1] positions")
            if any(not re.fullmatch(r"#[0-9A-F]{6}", r["hex"]) for r in rows):
                errors.append(f"{p.get('id')}: invalid lookup hex")
            if p.get("kind") == "diverging" and len(rows) % 2 != 1:
                errors.append(f"{p.get('id')}: diverging lookup requires an exact middle sample")
        except (KeyError, ValueError, TypeError):
            errors.append(f"{p.get('id')}: invalid lookup table structure")
if set(doc.get("default_palettes", {})) != {"categorical", "sequential", "diverging"}:
    errors.append("default palettes require all three semantic kinds")
for kind, default in doc.get("default_palettes", {}).items():
    if not any(p.get("id") == default and p.get("kind") == kind for p in palettes):
        errors.append(f"default palette {kind} must name a palette with matching kind")
if errors:
    print("PALETTE_LIBRARY_FAIL")
    print("\n".join(errors))
    sys.exit(1)
print(f"PALETTE_LIBRARY_OK:{len(palettes)}")

