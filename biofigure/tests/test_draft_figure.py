"""Regression checks for reference-bound first drafts, including a real render."""
import csv
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "bin/biofigure"


class DraftTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.table = self.base / "strange.tsv"
        self.gallery = self.base / "gallery"
        self.gallery.mkdir()
        cards = []
        for ident, title, description, color in [
            ("cc93616437c3e7145a41", "三角矩阵与轨迹热图", "Spearman correlation", "blue"),
            ("7205023a3ef37aa5c27f", "样本注释热图", "表达矩阵", "orange"),
        ]:
            image = f"{ident}.png"
            Image.new("RGB", (20, 20), color).save(self.gallery / image)
            cards.append(dict(id=ident, title=title, chart=title, intro=description, category="heatmap",
                              image=image, thumbnail=image, resources={"code": [], "data": []}))
        (self.gallery / "gallery.json").write_text(json.dumps({"figures": cards}))
        with self.table.open("w", newline="") as s:
            w = csv.writer(s, delimiter="\t")
            w.writerow(["Specimen_ID", "Treatment", "Day", "X", "Y", "Z"])
            for g in ("A", "B"):
                for t in range(9):
                    w.writerow([f"{g}{t}", g, t, t, t if g == "A" else -t, ""])

    def run_draft(self, *args):
        return subprocess.run([sys.executable, str(CLI), "draft", str(self.table), "--gallery-dir", str(self.gallery),
                               *map(str, args)], cwd=self.base, capture_output=True, text=True,
                              env=dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.base / "private.sqlite")))

    def test_selects_actual_reference_and_blocks_reused_units(self):
        result = self.run_draft("--plan")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["route"], "temporal")
        lines = self.table.read_text().splitlines()
        self.table.write_text("\n".join(lines + [lines[1]]) + "\n")
        result = self.run_draft("--output", "bad")
        self.assertEqual(result.returncode, 2)
        self.assertIn("unique", result.stderr)
        self.assertFalse((self.base / "bad").exists())

    @unittest.skipUnless(shutil.which("Rscript"), "Rscript not installed")
    def test_generated_script_renders_replays_and_preserves_triangle_direction(self):
        probe = subprocess.run(["Rscript", "--vanilla", "-e",
            'quit(status=!all(sapply(c("ComplexHeatmap","circlize","digest","ragg","systemfonts","jsonlite"),requireNamespace,quietly=TRUE)))'],
            capture_output=True)
        if probe.returncode:
            self.skipTest("Optional matrix renderer dependencies unavailable")
        result = self.run_draft("--output", "draft")
        self.assertEqual(result.returncode, 0, result.stderr)
        draft = self.base / "draft"
        with (draft / "triangles.csv").open() as s:
            table = {row[""]: row for row in csv.DictReader(s)}
        self.assertEqual(float(table["X"]["Y"]), 1)
        self.assertEqual(float(table["Y"]["X"]), -1)
        self.assertEqual(table["X"]["Z"], "")
        self.assertEqual(json.loads((draft / "receipt.json").read_text())["recipe_version"], "matrix-draft/temporal/2")
        with (draft / "feature-annotations.csv").open() as s:
            annotations = {row["feature"]: row for row in csv.DictReader(s)}
        self.assertEqual(annotations["Z"]["entered_tree"], "FALSE")
        self.assertEqual(sum(row["labelled"] == "TRUE" for row in annotations.values()), 1)
        self.assertEqual(json.loads((draft / "tree.json").read_text())["leaf_order"], ["X", "Y"])
        requested = self.run_draft("--highlight", "Y", "--output", "marked")
        self.assertEqual(requested.returncode, 0, requested.stderr)
        with (self.base / "marked/feature-annotations.csv").open() as s:
            self.assertEqual([r["feature"] for r in csv.DictReader(s) if r["labelled"] == "TRUE"], ["Y"])
        self.assertEqual(self.run_draft("--highlight", "unknown", "--plan").returncode, 2)
        self.assertEqual(self.run_draft("--output", "draft").returncode, 2)
        repeat = self.base / "replay"
        repeat.mkdir()
        subprocess.run(["Rscript", "--vanilla", str(draft / "render.R")], cwd=repeat, check=True, capture_output=True)
        for name in ("profiles.csv", "triangles.csv", "common-visits.csv", "feature-annotations.csv",
                     "tree.json", "draft.png"):
            self.assertEqual((draft / name).read_bytes(), (repeat / name).read_bytes())

    def test_grouped_route_and_custom_handoff(self):
        self.table.write_text("sample\tgroup\tleaf\troot\n001\tA\t3\t7\n002\tB\t5\t9\n")
        result = self.run_draft("--plan")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["recipe_version"], "matrix-draft/grouped/1")
        result = self.run_draft("--query", "样本注释热图", "--case-id", "7205023a3ef37aa5c27f", "--output", "handoff")
        self.assertEqual(result.returncode, 0, result.stderr)
        brief = json.loads((self.base / "handoff/adaptation.json").read_text())
        self.assertEqual(brief["status"], "HOST_ADAPTATION_REQUIRED")
        self.assertIn("resources", brief["candidates"][0])
        self.assertFalse((self.base / "handoff/draft.png").exists())

    def test_local_catalog_recovers_only_checksum_verified_resources(self):
        from unittest.mock import patch
        sys.path.insert(0, str(ROOT / "scripts"))
        self.addCleanup(sys.path.remove, str(ROOT / "scripts"))
        import gallery_handoff
        import hashlib
        project = self.base / "mini"
        catalog = project / "public-gallery/dist"
        catalog.mkdir(parents=True)
        script = project / "render.R"
        script.write_text("# measured recipe")
        entry = {"path": "render.R", "sha256": hashlib.sha256(script.read_bytes()).hexdigest()}
        (catalog.parent / "resource-bindings.json").write_text(json.dumps({"figures": {"known": {"code": [entry]}}}))
        with patch.object(gallery_handoff, "__file__", str(project / "biofigure/scripts/gallery_handoff.py")):
            self.assertEqual(gallery_handoff.project_resources(self.gallery, "known"), {})
            self.assertEqual(gallery_handoff.project_resources(catalog, "known")["code"][0]["sha256"], entry["sha256"])
            script.write_text("# changed")
            with self.assertRaisesRegex(ValueError, "checksum mismatch"):
                gallery_handoff.project_resources(catalog, "known")
