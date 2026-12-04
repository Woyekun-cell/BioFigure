"""Export the publisher's Fig2,a observation rows without rewriting their values."""
import argparse
import csv
import json
import math
import posixpath
from collections import defaultdict
from pathlib import Path
from xml.etree import ElementTree as ET
from zipfile import ZipFile


KEYS = ("SoilWash", "Cycle6", "SbRB")
FIELDS = ("ASV", "Sample", "Abundance", "Name", "sample_Order", "Kingdom",
          "Phylum", "Class", "Order", "Family", "Genus", "Species", "Species.1", "count")
REL_ID = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"


def observation_rows(workbook):
    with ZipFile(workbook) as archive:
        document = ET.fromstring(archive.read("xl/workbook.xml"))
        sheet, = [s for s in document.findall(".//{*}sheet") if s.get("name") == "Fig2,a"]
        relations = ET.fromstring(archive.read("xl/_rels/workbook.xml.rels"))
        relation, = [r for r in relations if r.get("Id") == sheet.get(REL_ID)]
        if relation.get("TargetMode") == "External":
            raise ValueError("Fig2,a must refer to a worksheet inside the supplied file")
        target = relation.attrib["Target"]
        member = target.lstrip("/") if target.startswith("/") else posixpath.normpath("xl/" + target)
        strings = ET.fromstring(archive.read("xl/sharedStrings.xml"))
        shared = ["".join(v.itertext()) for v in strings.findall("{*}si")]
        rows = ET.fromstring(archive.read(member)).findall(".//{*}row")
        for number, row in enumerate(rows, 1):
            expected = [f"{chr(65 + col)}{number}" for col in range(len(FIELDS))]
            values = []
            if [c.get("r") for c in row] != expected:
                raise ValueError(f"Fig2,a row {number} has missing or misplaced cells")
            for cell in row:
                value = cell.findtext("{*}v")
                if cell.get("t") == "e" or value is None:
                    raise ValueError(f"Fig2,a cell {cell.get('r')} has no valid stored value")
                values.append(shared[int(value)] if cell.get("t") == "s" else value)
            yield tuple(values)


def audit(rows):
    seen = set()
    detected = defaultdict(set)
    weights = defaultdict(list)
    taxonomy = {}
    for row in rows:
        asv, sample, abundance, name, order = row[:5]
        taxon, genus, count = (row[i] for i in (7, 10, 13))
        key = asv, sample
        if key in seen or sample not in KEYS or sample != name or int(order) != (2, 8, 10)[KEYS.index(sample)]:
            raise ValueError(f"Unexpected source key or order: {key}")
        seen.add(key)
        if taxonomy.setdefault(asv, (taxon, genus)) != (taxon, genus):
            raise ValueError(f"Taxonomy changes across rows for {asv}")
        if abundance == "NA" and count == "NA":
            continue
        value = float(abundance)
        if not math.isfinite(value) or value <= 0 or count != "1":
            raise ValueError(f"Inconsistent abundance or presence flag: {key}")
        detected[sample].add(asv)
        weights[sample].append(value)
    if len(taxonomy) != 464 or len(seen) != 1392 or set(detected["Cycle6"]) != set(taxonomy):
        raise ValueError("The table does not contain the complete 464-by-3 set")
    if {s: len(detected[s]) for s in KEYS} != {"SoilWash": 33, "Cycle6": 464, "SbRB": 25}:
        raise ValueError("Source nonmissing counts differ from the published panel")
    overlap = detected["SoilWash"] & detected["SbRB"]
    union = detected["SoilWash"] | detected["SbRB"]
    if len(overlap) != 5 or len(union) != 53 or not math.isclose(math.fsum(weights["Cycle6"]), 100):
        raise ValueError("The source union or central percentage differs from the published panel")
    return {
        "worksheet": "Fig2,a", "rows": len(rows), "asvs": len(taxonomy),
        "missing_abundance_cells": len(rows) - sum(map(len, weights.values())),
        "stages": {s: {"positive_asvs": len(detected[s]),
                       "css_relative_abundance_percent": math.fsum(weights[s])} for s in KEYS},
        "source_overlap": len(overlap), "source_union": len(union),
        "paper_annotation": {
            "source_denominators": {"SoilWash": 2153, "Cycle6": 464, "SbRB": 60},
            "ring_origin_counts": {"source_detected": 53, "earlier_cycles": 329, "not_traced": 82},
            "basis": "Panel 2a print. Only the source_detected count can be independently classified from Fig2,a."
        }
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("csv", type=Path)
    parser.add_argument("--audit", type=Path)
    args = parser.parse_args()
    header, *rows = observation_rows(args.workbook)
    if header != FIELDS:
        raise ValueError("Fig2,a columns differ from the publisher's source layout")
    checked = audit(rows)
    args.csv.parent.mkdir(parents=True, exist_ok=True)
    with args.csv.open("w", newline="", encoding="utf-8") as stream:
        output = csv.writer(stream, lineterminator="\n")
        output.writerow(header)
        output.writerows(rows)
    if args.audit:
        args.audit.write_text(json.dumps(checked, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
