"""Re-render a locked local gallery case without modifying its archived inputs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

from PIL import Image
from gallery_handoff import project_resources


PROJECT = Path(__file__).resolve().parents[2]
CARD = "cc93616437c3e7145a41"
ALLUVIAL = "2eb71071699bc702458b"


def pixels(path):
    with Image.open(path) as image:
        return [image.size, hashlib.sha256(image.convert("RGB").tobytes()).hexdigest()]


def replay_alluvial(output):
    resources = project_resources(PROJECT / "public-gallery/dist", ALLUVIAL)
    if len(resources.get("code", [])) != 1 or len(resources.get("data", [])) != 1:
        raise ValueError("The alluvial case requires its registered batch renderer and plotting CSV")
    source = resources["code"][0]["path"]
    data = Path(resources["data"][0]["path"])
    name = data.stem + ".png"
    baseline = data.parent.parent / "figures" / name
    expected = pixels(baseline)
    runner = PROJECT / "biofigure/examples/reference-transfer/scripts/replay_alluvial.R"
    output.mkdir(parents=True, exist_ok=False)
    rendered = []
    for iteration in (1, 2):
        run = output / f"run-{iteration}"
        run.mkdir()
        subprocess.run(["Rscript", "--vanilla", str(runner), source, str(data)], cwd=run, check=True)
        rendered.append(pixels(run / name))
    result = dict(gallery_id=ALLUVIAL, reference_mode="fixed-input-replay", resources=resources,
                  baseline=str(baseline), expected=expected, observed=rendered,
                  checks={"repeat_pixels": rendered[0] == rendered[1], "archive_pixels": rendered[0] == expected},
                  figure=str(output / "run-1" / name))
    result["matches_archive"] = all(result["checks"].values())
    (output / "replay.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    if not result["matches_archive"]:
        raise ValueError("Alluvial replay differs from its archive; inspect replay.json")
    return result


def replay(ident, output):
    if ident == ALLUVIAL:
        return replay_alluvial(output)
    if ident != CARD:
        raise ValueError("No locked native gallery replay registered for this ID")
    resources = project_resources(PROJECT / "public-gallery/dist", ident)
    if not resources.get("code") or not resources.get("data"):
        raise ValueError("This replay requires the local BioFigure reproduction archive")
    renderer = Path(resources["code"][0]["path"])
    original = renderer.parent
    runtime = PROJECT / "results/runtime/remaining-reproduction-core-20261026"
    required = ["render.R", "matrices.rds", "design-spec.yaml", "input.csv", "source-lock.json", "data-origin.json", "source"]
    if not all((original / name).exists() for name in required) or not (runtime / "scripts/authorize_render.py").is_file():
        raise ValueError("Missing locked inputs or frozen renderer runtime")
    output.mkdir(parents=True, exist_ok=False)
    case = output / "triangle-dynamics"
    case.mkdir()
    for name in required:
        source = original / name
        (case / name).symlink_to(source, target_is_directory=source.is_dir())
    helper = output / "native_export.R"
    helper.symlink_to(original.parent / helper.name)
    authorization = case / "authorization.json"
    cmd = [sys.executable, str(runtime / "scripts/authorize_render.py"), "--receipt",
           str(original / "preparation-receipt.json"), "--design-spec", str(case / "design-spec.yaml"),
           "--output", str(authorization)]
    sources = [case / "render.R", helper, runtime / "scripts/figure_style.R", case / "input.csv",
               case / "data-origin.json", case / "source-lock.json", *sorted((case / "source").iterdir()),
               case / "matrices.rds"]
    for path in sources:
        cmd += ["--source", str(path)]
    subprocess.run(cmd, cwd=case, check=True)
    subprocess.run(["Rscript", "--vanilla", str(renderer), str(case), str(authorization)], check=True,
                   cwd=case, env=dict(os.environ, BIOFIGURE_ROOT=str(runtime), PYTHON=sys.executable))
    checks = {}
    for name in ("row-order.csv", "association-display.csv", "geometry.json", "figure.png"):
        def digest(path):
            if name == "figure.png":
                return pixels(path)
            return hashlib.sha256(path.read_bytes()).hexdigest()
        checks[name] = digest(case / name) == digest(original / name)
    result = dict(gallery_id=ident, reference_mode="fixed-input-replay", resources=resources, checks=checks,
                  matches_archive=all(checks.values()), figure=str(case / "figure.png"))
    (output / "replay.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    if not result["matches_archive"]:
        raise ValueError("Reproduction differs from its archive; inspect replay.json")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case_id")
    parser.add_argument("--output", type=Path, required=True, help="new output directory")
    args = parser.parse_args()
    try:
        print(json.dumps(replay(args.case_id, args.output.resolve()), ensure_ascii=False))
        from personal_style import remember_card
        remember_card(args.case_id, "replay")
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        parser.exit(2, f"replay blocked: {exc}\n")
