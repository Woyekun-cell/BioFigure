"""Prepare SHA-256-pinned inputs for the BioFigure atlas Circos renderer."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from urllib.request import Request, urlopen


HERE = Path(__file__).resolve().parent


def checked(path, expected):
    actual = sha256(path.read_bytes()).hexdigest()
    if actual != expected:
        raise ValueError(f"SHA-256 mismatch for {path}: expected {expected}, got {actual}")
    return path


def fetch(entry, target, cached=None):
    expected = entry["sha256"]
    if target.exists():
        return checked(target, expected)
    target.parent.mkdir(parents=True, exist_ok=True)
    if cached is not None:
        return checked(cached, expected)

    request = Request(entry["url"], headers={"User-Agent": "BioFigure-Circos/1.0"})
    with urlopen(request, timeout=30) as remote:
        contents = remote.read(2 * 1024 * 1024)
    actual = sha256(contents).hexdigest()
    if expected != actual:
        raise ValueError(f"SHA-256 mismatch for download {entry['url']}: got {actual}")

    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as stream:
        staged = Path(stream.name)
        stream.write(contents)
    staged.replace(target)
    return target


def prepare(directory, workbook_cache, roadmap_cache):
    manifest = json.loads((HERE / "source-digests.json").read_text())
    directory.mkdir(parents=True, exist_ok=True)
    source = manifest["workbook"]
    workbook_target = directory / source["local_name"]
    workbook = fetch(source, workbook_target, workbook_cache)
    if workbook != workbook_target:
        # Prefer reusing the cached workbook without copying its contents.
        try:
            os.link(workbook, workbook_target)
        except OSError:
            shutil.copyfile(workbook, workbook_target)
        checked(workbook_target, source["sha256"])

    roadmap_dir = roadmap_cache if roadmap_cache else directory / "roadmap-statebyline"

    def prepare_roadmap(entry):
        source_path = roadmap_dir / entry["local_name"]
        if roadmap_cache is not None:
            checked(source_path, entry["sha256"])
        else:
            fetch(entry, source_path)

    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(prepare_roadmap, manifest["roadmap"]))

    output = manifest["derived_segments"]
    with tempfile.TemporaryDirectory(dir=directory) as scratch:
        stage = Path(scratch)
        extracted_tsv = stage / output["local_name"]
        report = stage / "roadmap-coverage.json"
        subprocess.run(
            [sys.executable, str(HERE / "extract_roadmap.py"), str(workbook_target),
             str(roadmap_dir), str(extracted_tsv), str(report)],
            check=True,
        )
        checked(extracted_tsv, output["sha256"]).replace(directory / output["local_name"])
        report.replace(directory / report.name)
    print(f"Ready: {workbook_target} and {directory / output['local_name']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, default=Path("data"))
    parser.add_argument("--workbook", type=Path, help="Reuse the pinned workbook from a local path.")
    parser.add_argument("--roadmap-dir", type=Path, help="Reuse the 20 pinned archives by local filename.")
    args = parser.parse_args()
    prepare(args.data_dir, args.workbook, args.roadmap_dir)


if __name__ == "__main__":
    main()
