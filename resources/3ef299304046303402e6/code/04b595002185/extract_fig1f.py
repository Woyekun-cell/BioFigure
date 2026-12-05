#!/usr/bin/env python3
"""Export only the published stress-group correlations and cluster assignments."""

import argparse
import csv
import hashlib
import json
import math
import posixpath
import xml.etree.ElementTree as ET
import zipfile
from collections import Counter
from pathlib import Path


MAIN = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
REL = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}"
TOLERANCE = 1e-12


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def sheet_path(book):
    workbook = ET.fromstring(book.read("xl/workbook.xml"))
    sheets = workbook.find(MAIN + "sheets")
    sheet = next((s for s in sheets if s.get("name") == "Fig1f"), None)
    if sheet is None:
        raise ValueError("Worksheet Fig1f is missing")
    relations = ET.fromstring(book.read("xl/_rels/workbook.xml.rels"))
    relation_id = sheet.attrib[REL + "id"]
    target = next(r.attrib["Target"] for r in relations if r.get("Id") == relation_id)
    if target.startswith("/"):
        return target.lstrip("/")
    return posixpath.normpath(posixpath.join("xl", target))


def read_fig1f(workbook):
    correlations = {}
    membership = {}
    selected_rows = 0
    with zipfile.ZipFile(workbook) as book:
        shared = ET.fromstring(book.read("xl/sharedStrings.xml"))
        strings = ["".join(t.text or "" for t in item.iter(MAIN + "t")) for item in shared]
        with book.open(sheet_path(book)) as worksheet:
            stack = []
            for event, node in ET.iterparse(worksheet, events=("start", "end")):
                if event == "start":
                    stack.append(node)
                    continue
                if node.tag == MAIN + "row":
                    index = int(node.attrib["r"])
                    row = {}
                    if index >= 7:
                        for cell in node:
                            column = cell.attrib["r"].rstrip("0123456789")
                            if column in {"A", "B", "C", "D", "G", "H"}:
                                value = cell.findtext(MAIN + "v")
                                if value is not None:
                                    row[column] = strings[int(value)] if cell.get("t") == "s" else value
                    if index == 7:
                        expected = dict(A="group", B="Reg1", C="Reg2", D="R",
                                        G="cluster", H="annotation_abrv")
                        if row != expected:
                            raise ValueError(f"Unexpected Fig1f columns: {row}")
                    elif index > 7:
                        if "G" in row or "H" in row:
                            region = row.get("H")
                            cluster = row.get("G")
                            if not region or cluster is None or region in membership:
                                raise ValueError(f"Incomplete or duplicate cluster assignment at row {index}")
                            membership[region] = int(cluster)
                        if row.get("A") == "S":
                            first, second, raw = row.get("B"), row.get("C"), row.get("D")
                            if not first or not second or raw is None:
                                raise ValueError(f"Incomplete stress-group correlation at row {index}")
                            value = float(raw)
                            if not math.isfinite(value) or not -1 <= value <= 1:
                                raise ValueError(f"Correlation outside [-1, 1] at row {index}")
                            first_row = correlations.setdefault(first, {})
                            if second in first_row:
                                raise ValueError(f"Duplicate pair {first}/{second} at row {index}")
                            first_row[second] = raw
                            selected_rows += 1
                    # Detach each row so the parser never retains the 152 MB sheet.
                    stack[-2].remove(node)
                    node.clear()
                stack.pop()
    return correlations, membership, selected_rows


def export(workbook, out_dir):
    if out_dir.exists():
        raise FileExistsError(f"Output already exists: {out_dir}")
    correlations, membership, selected_rows = read_fig1f(workbook)
    regions = list(correlations)
    region_set = set(regions)
    if len(regions) != 452 or set(membership) != region_set:
        raise ValueError("Fig1f requires exactly 452 shared regions")
    if selected_rows != len(regions) ** 2 or any(set(row) != region_set for row in correlations.values()):
        raise ValueError("Stress-group correlation matrix is incomplete")
    sizes = Counter(membership.values())
    if set(sizes) != set(range(1, 27)) or membership.get("AHN") != 1 or sizes[1] != 182:
        raise ValueError("Fig1f cluster labels, C1 size or AHN assignment differ from the publication")

    max_asymmetry = max(
        abs(float(correlations[r][c]) - float(correlations[c][r]))
        for r in regions for c in regions
    )
    max_diagonal_deviation = max(abs(float(correlations[r][r]) - 1) for r in regions)
    if max_asymmetry > TOLERANCE or max_diagonal_deviation > TOLERANCE:
        raise ValueError("Stress-group correlations must be symmetric with a unit diagonal")

    source_sha256 = sha256(workbook)
    out_dir.mkdir()
    correlation_path = out_dir / "correlation.csv"
    membership_path = out_dir / "membership.csv"
    with correlation_path.open("x", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["region", *regions])
        for region in regions:
            writer.writerow([region, *(correlations[region][c] for c in regions)])
    with membership_path.open("x", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["region", "cluster"])
        writer.writerows((region, membership[region]) for region in regions)
    audit = {
        "status": "PASS",
        "source_sha256": source_sha256,
        "worksheet": "Fig1f",
        "source_pair_rows": selected_rows,
        "selected_group": "S",
        "region_count": len(regions),
        "cluster_count": len(sizes),
        "cluster_sizes": dict(sorted(sizes.items())),
        "max_asymmetry": max_asymmetry,
        "max_diagonal_deviation": max_diagonal_deviation,
        "csv_sha256": {p.name: sha256(p) for p in (correlation_path, membership_path)},
    }
    with (out_dir / "extract-audit.json").open("x", encoding="utf-8") as stream:
        json.dump(audit, stream, indent=2)
        stream.write("\n")
    print(f"Fig1f group S: {selected_rows} correlations, {len(regions)} regions, {len(sizes)} clusters")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("out_dir", type=Path)
    args = parser.parse_args()
    export(args.workbook, args.out_dir)
