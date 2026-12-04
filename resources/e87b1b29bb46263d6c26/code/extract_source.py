"""Extract only the publisher's Fig1,e worksheet, preserving every Excel cell value."""

import argparse
import csv
from pathlib import Path
from xml.etree import ElementTree as ET
from zipfile import ZipFile

MAIN = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
OFFICE = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}"
EXPECTED = ["label", "parent", "node", "branch.length", "isTip", "x", "y", "branch", "angle",
            "Sample", "Abundance", "Name", "sample_Order", "Order2", "Kingdom", "Phylum",
            "Class", "Order", "Family", "Genus", "Species", "hjust", "xmaxtmp"]


def read_worksheet(workbook):
    with ZipFile(workbook) as package:
        def root(path):
            return ET.fromstring(package.read(path))

        sheets = root("xl/workbook.xml").find(MAIN + "sheets")
        worksheet, = [sheet for sheet in sheets if sheet.attrib["name"] == "Fig1,e"]
        link_id = worksheet.attrib[OFFICE + "id"]
        link, = [rel for rel in root("xl/_rels/workbook.xml.rels") if rel.attrib["Id"] == link_id]
        target = link.attrib["Target"]
        path = target.lstrip("/") if target.startswith("/") else "xl/" + target
        if link.get("TargetMode") == "External" or not path.startswith("xl/worksheets/"):
            raise ValueError(f"unexpected Fig1,e worksheet target: {target}")
        shared = ["".join(part.text or "" for part in entry.iter(MAIN + "t"))
                  for entry in root("xl/sharedStrings.xml")]
        rows = []
        for row in root(path).find(MAIN + "sheetData"):
            if int(row.attrib["r"]) != len(rows) + 1:
                raise ValueError(f"unexpected non-contiguous row: {row.attrib['r']}")
            values = [""] * len(EXPECTED)
            for cell in row.findall(MAIN + "c"):
                coord = cell.attrib["r"].rstrip("0123456789")
                if len(coord) != 1 or not "A" <= coord <= "W" or cell.get("t") == "e":
                    raise ValueError(f"unexpected Fig1,e cell: {cell.attrib['r']}")
                value = cell.findtext(MAIN + "v", default="")
                values[ord(coord) - ord("A")] = shared[int(value)] if cell.get("t") == "s" else value
            rows.append(values)
    if rows[0] != EXPECTED or len(rows) != 4726:
        raise ValueError(f"unexpected Fig1,e header or row count: {rows[0]}, {len(rows)-1} data rows")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    rows = read_worksheet(args.workbook)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", newline="", encoding="utf-8") as stream:
        csv.writer(stream, lineterminator="\n").writerows(rows)
    print(f"Fig1,e: {len(rows) - 1} records × {len(rows[0])} source columns")


if __name__ == "__main__":
    main()
