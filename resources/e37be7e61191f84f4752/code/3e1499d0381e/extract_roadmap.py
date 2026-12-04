"""Extract official Roadmap core-15 Chmm statebyline windows and audit Fig. 3a.

Run from anywhere with Python 3. The only input files are the paper's official
Source Data workbook and Roadmap archives named E###-chr#.txt.gz. The emitted
intervals are hg19, zero-based, half-open; workbook SNV positions are 1-based.
"""

import argparse
import csv
import gzip
import hashlib
import json
from itertools import groupby, islice
from pathlib import Path
from xml.etree import ElementTree as ET
from zipfile import ZipFile


BASE_URL = (
    "https://egg2.wustl.edu/roadmap/data/byFileType/chromhmmSegmentations/"
    "ChmmModels/coreMarks/jointModel/final/STATEBYLINE"
)
NS = {"s": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
TISSUE_IDS = {"LV": "E095", "RV": "E105", "RA": "E104", "Fetal": "E083"}
BIN_SIZE = 200


def workbook_sheet(book, sheet_number, shared):
    root = ET.fromstring(book.read(f"xl/worksheets/sheet{sheet_number}.xml"))
    return [
        {
            cell.get("r").rstrip("0123456789"): (
                shared[int(value.text)] if cell.get("t") == "s" else value.text
            )
            for cell in row
            if (value := cell.find("s:v", NS)) is not None
        }
        for row in root.findall(".//s:row", NS)
    ]


def workbook_data(path):
    with ZipFile(path) as book:
        shared = [
            "".join(item.itertext())
            for item in ET.fromstring(book.read("xl/sharedStrings.xml")).findall("s:si", NS)
        ]
        windows = {
            row["C"].lower(): (int(row["A"]), int(row["B"]))
            for row in workbook_sheet(book, 4, shared)[1:]
        }
        variants = [row for row in workbook_sheet(book, 7, shared)[2:] if "D" in row]
    return windows, variants


def region_bins(archive, epigenome, chrom, low, high):
    first = low // BIN_SIZE
    last = (high + BIN_SIZE - 1) // BIN_SIZE
    with gzip.open(archive, "rt", encoding="ascii") as stream:
        identifier, header = next(stream).split(), next(stream).strip()
        if identifier != [epigenome, chrom] or header != "MaxState E":
            raise ValueError(f"Unexpected Roadmap statebyline header in {archive}")
        states = [int(state) for state in islice(stream, first, last)]
    if len(states) != last - first or not all(1 <= state <= 15 for state in states):
        raise ValueError(f"Unexpected or incomplete core-15 states in {archive}")
    return first, states


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def extract(workbook, archive_dir):
    windows, variants = workbook_data(workbook)
    sources, segments, point_report = [], [], {}
    for tissue, source_column in zip(TISSUE_IDS, "EFGH"):
        epigenome = TISSUE_IDS[tissue]
        point_report[tissue] = {"matched": 0, "compared": 0, "mismatches": []}
        stats = point_report[tissue]
        for chrom, (low, high) in windows.items():
            chromosome_file = archive_dir / f"{epigenome}-{chrom}.txt.gz"
            first, states = region_bins(chromosome_file, epigenome, chrom, low, high)
            sources.append({
                "tissue": tissue,
                "chromosome": chrom,
                "local_name": chromosome_file.name,
                "sha256": digest(chromosome_file),
                "url": f"{BASE_URL}/{epigenome}_15_coreMarks_{chrom}_statebyline.txt.gz",
            })
            index = first
            region_segments = []
            for state, group in groupby(states):
                count = sum(1 for _ in group)
                left, right = max(low, index * BIN_SIZE), min(high, (index + count) * BIN_SIZE)
                region_segments.append((chrom, left, right, tissue, state))
                index += count
            assert sum(right - left for _, left, right, _, _ in region_segments) == high - low
            segments.extend(region_segments)
            for row in variants:
                if f"chr{row['C']}" != chrom:
                    continue
                pos1 = int(row["D"])
                expected = int(row[source_column])
                observed = states[(pos1 - 1) // BIN_SIZE - first]
                stats["compared"] += 1
                if expected == observed:
                    stats["matched"] += 1
                else:
                    stats["mismatches"].append({
                        "chr": chrom, "position_hg19_1based": pos1,
                        "workbook_state": expected, "roadmap_state": observed,
                    })
    report = {
        "model": "Roadmap core 15-state joint model, hg19, original 200 bp statebyline",
        "tissue_ids_as_in_paper": TISSUE_IDS,
        "sheet_windows": {chrom: list(window) for chrom, window in windows.items()},
        "source_workbook_sha256": digest(workbook),
        "coordinates": "zero-based half-open. Adjacent equal-state 200 bp bins were merged and clipped to published Fig. 3a chromosome windows.",
        "sources": sources,
        "segment_count": len(segments),
        "published_workbook_SNV_annotations": point_report,
    }
    return segments, report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("archive_dir", type=Path)
    parser.add_argument("output_tsv", type=Path)
    parser.add_argument("report_json", type=Path)
    args = parser.parse_args()
    segments, report = extract(args.workbook, args.archive_dir)
    with args.output_tsv.open("w", newline="", encoding="ascii") as output:
        writer = csv.writer(output, delimiter="\t", lineterminator="\n")
        writer.writerow(["chr", "start0", "end0", "tissue", "state"])
        writer.writerows(segments)
    report["output_tsv_sha256"] = digest(args.output_tsv)
    args.report_json.write_text(json.dumps(report, indent=2) + "\n")
    print(f"Wrote {len(segments)} Roadmap intervals")
    for tissue, counts in report["published_workbook_SNV_annotations"].items():
        print(f"{tissue}: {counts['matched']}/{counts['compared']} published SNV states exactly matched")


if __name__ == "__main__":
    main()
