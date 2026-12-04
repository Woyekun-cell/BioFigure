"""Export the exact plotted-node table from the publisher's Fig. 4 workbook."""
import argparse
import csv
import posixpath
from pathlib import Path
from xml.etree import ElementTree as ET
from zipfile import ZipFile


MAIN = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
OFFICE = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}"
REL = "{http://schemas.openxmlformats.org/package/2006/relationships}"
HEADER = ("parent,node,branch.length,label,isTip,x,y,branch,angle,MAG_ID,Kingdom,"
          "Phylum,Class,Order,Family,Genus,Species,Length,Num contigs,Completeness,"
          "Contamination,Strain het,Quality,LastTax,Comm_adscription,xmaxtmp").split(",")


def load_nodes(workbook):
    with ZipFile(workbook) as bundle:
        def xml(path):
            return ET.fromstring(bundle.read(path))

        def text(parent):
            return "".join(node.text or "" for node in parent.iter(MAIN + "t"))

        relations = {
            link.get("Id"): link for link in
            xml("xl/_rels/workbook.xml.rels").findall(REL + "Relationship")
        }

        def target(link):
            if link.get("TargetMode") == "External":
                raise ValueError("Workbook relationship must be internal")
            path = link.attrib["Target"]
            return path.lstrip("/") if path.startswith("/") else posixpath.normpath("xl/" + path)

        strings = next((link for link in relations.values()
                        if link.get("Type").endswith("/sharedStrings")), None)
        shared = [text(item) for item in xml(target(strings)).findall(MAIN + "si")] if strings is not None else []
        sheet = next(s for s in xml("xl/workbook.xml").find(MAIN + "sheets")
                     if s.get("name") == "Fig4,c")
        link = relations[sheet.attrib[OFFICE + "id"]]
        if not link.get("Type").endswith("/worksheet"):
            raise ValueError("Fig4,c does not point to a worksheet")
        table = []
        rows = xml(target(link)).find(MAIN + "sheetData").findall(MAIN + "row")
        for number, row in enumerate(rows, 1):
            addresses = {f"{chr(65 + col)}{number}": col for col in range(len(HEADER))}
            values = [""] * len(HEADER)
            seen = set()
            if row.get("r") != str(number):
                raise ValueError(f"Unexpected row placement at worksheet row {number}")
            for cell in row.findall(MAIN + "c"):
                address = cell.get("r")
                kind = cell.get("t")
                if address not in addresses or address in seen or kind == "e" or cell.find(MAIN + "f") is not None:
                    raise ValueError(f"Invalid cell at worksheet row {number}: {address}")
                seen.add(address)
                raw = cell.findtext(MAIN + "v")
                values[addresses[address]] = (
                    shared[int(raw)] if kind == "s" else text(cell) if kind == "inlineStr" else raw or ""
                )
            allowed_missing = {f"D{number}"} if number > 1 and values[0] == values[1] else set()
            if set(addresses) - seen != allowed_missing:
                raise ValueError(f"Unexpected missing cell at worksheet row {number}")
            table.append(values)
        if len(table) != 205 or table[0] != HEADER:
            raise ValueError("Expected the complete 204-node Fig4,c table and original header")
        if sum(row[4] == "1" for row in table[1:]) != 103:
            raise ValueError("Expected 103 published tip rows")
        return table


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workbook", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    rows = load_nodes(args.workbook)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open("w", encoding="utf-8", newline="") as stream:
        csv.writer(stream, lineterminator="\n").writerows(rows)
    print(f"{len(rows) - 1} nodes and 103 tips written to {args.output}")


if __name__ == "__main__":
    main()
