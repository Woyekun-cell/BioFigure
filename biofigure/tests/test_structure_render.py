"""Local-only regression tests. No network or personal data required."""
from pathlib import Path
import hashlib
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from route_figure import route
import structure_render as sr

CLI = ROOT / "bin/biofigure"


class StructureTests(unittest.TestCase):
    def test_baker_examples_and_cli(self):
        folder = ROOT / "examples/protein-structure"
        examples = json.loads((folder / "baker-recipes.json").read_text())
        self.assertEqual(len(examples), 21)
        self.assertEqual(sr.gradient("baker"), sr.gradient("lab"))
        self.assertIn("set ray_trace_color, gray42", sr.style_lines("baker", {}, "baker"))
        for key in ("J1", "J2", "K", "Layers"):
            self.assertEqual((folder / f"Baker-{key}.png").read_bytes()[:8], b"\x89PNG\r\n\x1a\n")
        for cmd, flag in [("structure", "--zoom"), ("structure-callout", "--label")]:
            help_text = subprocess.check_output([sys.executable, "-S", str(CLI), cmd, "--help"], text=True)
            self.assertIn(flag, help_text)
        self.assertEqual(sr.residue_selector("A:64A"), 'chain "A" and resi 64A')
        for bad in ('A', 'A:1+2', 'A:7; quit', 'A:9\nquit', 'B*:23', 'X:"'):
            with self.assertRaises(ValueError):
                sr.residue_selector(bad)

    @unittest.skipUnless(os.environ.get("BIOFIGURE_STRUCTURE_EXAMPLES"), "local 1MBO, 1CLL and 1KX5 mmCIFs")
    def test_baker_matched_detail_replay_and_layers(self):
        from PIL import Image
        from pypdf import PdfReader
        data = Path(os.environ["BIOFIGURE_STRUCTURE_EXAMPLES"]).resolve()
        with tempfile.TemporaryDirectory() as tmp:
            def render(key, tag, *options, reject=None):
                out = Path(tmp) / key
                cmd = [sys.executable, str(CLI), "structure", str(data / (tag+".cif")),
                       "--out", str(out), "--dpi", "96", "--size-mm", "76", "76", *options]
                run = subprocess.run(cmd, cwd=tmp, capture_output=True, text=True)
                if reject:
                    self.assertNotEqual(run.returncode, 0)
                    self.assertIn(reject, run.stderr)
                    self.assertFalse(out.exists())
                    return
                self.assertEqual(run.returncode, 0, run.stderr)
                return json.loads((out / "scene.json").read_text())
            flags = ["--component", "HEM", "--component-at", "A:155", "--focus", "A:64",
                     "--focus", "A:93", "--zoom"]
            j = render("j", "1MBO", *flags, "--rotate", "16", "32", "27")
            self.assertEqual(j["primary_preset"], "baker")
            self.assertEqual(j["presets"]["baker"]["ribbon_colors"]["A:64"], "#D0D0D0")
            self.assertEqual(j["layers"]["focus"]["A:93"]["resn"], "HIS")
            self.assertEqual(j["layers"]["component"]["atoms"], 43)
            z = j["detail"]
            self.assertGreater(z["magnification"], 2)
            self.assertEqual(j["view"][:9], z["view"][:9])
            left, top, right, bottom = z["overview_rect_px"]
            self.assertGreater(min(left, top), 0)
            self.assertLess(max(right, bottom), j["pixels"][0])
            self.assertAlmostEqual(j["pixels"][0]/(right-left), z["magnification"])
            self.assertLess(z["marks"]["A:93"]["center_px"][1], z["marks"]["A:64"]["center_px"][1])
            prior = str(Path(tmp)/"j/scene.json")
            j2 = render("j2", "1MBO", *flags, "--view", prior)
            self.assertEqual(j2["view"], j["view"])
            self.assertEqual(j2["detail"], z)
            for key in ("baker", "baker-detail"):
                self.assertEqual(j["sha256"][key+".png"], j2["sha256"][key+".png"])
                page = PdfReader(Path(tmp)/"j"/(key+".pdf")).pages[0]
                with Image.open(Path(tmp)/"j"/(key+".png")) as image:
                    self.assertEqual(page["/Resources"]["/XObject"]["/Im"].get_data(), image.tobytes())
            ion = render("ion", "1CLL", "--component", "CA")
            self.assertEqual(ion["layers"]["component"]["atoms"], 4)
            self.assertEqual(ion["layers"]["component"]["style"], "spheres")
            dna = render("dna", "1KX5", "--nucleic", "ladder")
            self.assertEqual(dna["layers"]["nucleic"]["atoms"], 6021)
            self.assertEqual(dna["hidden_nonprotein_atoms"], 3148)
            render("unsafe", "1CLL", "--component", "CA; quit", reject="alphanumeric")
            render("missing", "1CLL", "--component", "HEM", reject="No matching")
            render("multi", "1CLL", "--component", "CA", "--zoom", reject="--component-at")
            render("id", "1MBO", "--focus", "X:93", reject="one protein residue")
            render("dna2", "1MBO", "--nucleic", "ladder", reject="Expected nucleic")
            render("shell", "1MBO", "--representation", "shell", "--fade", ".5", reject="second transparent")

    def test_discovery_is_specific_and_keeps_existing_backend(self):
        task = dict(operation="review", primary_role="structure", backend="R", reference_mode="original")
        ref = "references/protein-structure.md"
        self.assertIn(ref, (ROOT / "SKILL.md").read_text())
        self.assertTrue((ROOT / ref).is_file())
        result = route(dict(task, primary_domain="protein-structure"))
        self.assertIn(ref, result["modules"])
        self.assertEqual(result["backend_lock"]["backend"], "R")
        self.assertNotIn(ref, route(dict(task, primary_domain="imaging-assay"))["modules"])
        with tempfile.TemporaryDirectory() as tmp:
            out = subprocess.check_output([sys.executable, "-S", str(CLI), "structure", "--help"],
                                          cwd=tmp, text=True)
            self.assertIn("--palette", out)
            self.assertIn("--view", out)

    def test_full_palette_and_separate_lighting(self):
        self.assertEqual(len(sr.gradient("biofigure-aqua-blue")), 256)
        self.assertEqual(len(sr.gradient("macaron")), 7)
        self.assertEqual(sr.gradient("macaron")[4], (0.98, 0.87, 0.55))
        flat = sr.style_lines("macaron", {}, "macaron")
        gray = sr.style_lines("lab", {}, "macaron")
        self.assertIn("set ray_trace_gain, 0.005", flat)
        self.assertIn("set cartoon_oval_length, 1.5", flat)
        self.assertIn("set ray_trace_color, gray30", gray)
        self.assertEqual(flat[-8:], gray[-8:])
        self.assertIn("set cartoon_flat_sheets, 0", sr.style_lines("paper", {}, "paper"))
        with self.assertRaises(ValueError):
            sr.gradient("biofigure-contrast-8")
        with self.assertRaises(ValueError):
            sr.chain_palette(["A", "B"], "auto", [], "biofigure-aqua-blue")

    def test_chain_semantics_and_pml_boundaries(self):
        self.assertEqual(sr.chain_palette(["A"], "auto", []), {})
        self.assertEqual(sr.chain_palette(["A", "B"], "auto", []), {"A": "#4B2E83", "B": "#4196B5"})
        self.assertEqual(len(sr.chain_palette(list("ABCD"), "auto", [])), 4)
        self.assertEqual(sr.chain_palette(["B", "A"], "auto", ["A=#FFFFFF", "B=#FFFFFF"]),
                         {"A": "#FFFFFF", "B": "#FFFFFF"})
        for bad in (["A=#113355"], ["A=#123456", "A=#123456"],
                    ["B=#FF0000", "A=#123456; quit"]):
            with self.assertRaises(ValueError):
                sr.chain_palette(["A", "B"], "auto", bad)
        with self.assertRaises(ValueError):
            sr.chain_palette(['A"; quit'], "chain", [])
        with self.assertRaises(ValueError):
            sr.chain_palette(list("ABCDEFGHIJK"), "auto", [])

    def test_reject_non_coordinate_input_bad_view_and_existing_destination(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d)
            source = folder / "x.pml"
            source.write_text("quit")
            destination = folder / "output"
            command = [sys.executable, str(CLI), "structure", str(source), "--out", str(destination)]
            run = subprocess.run(command, cwd=d, capture_output=True, text=True)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn(".pdb", run.stderr)
            self.assertFalse(destination.exists())
            destination.mkdir()
            run = subprocess.run(command, cwd=d, capture_output=True, text=True)
            self.assertIn("already exists", run.stderr)
            self.assertEqual(source.read_text(), "quit")
            for raw in ("[]", '{"view": "set_view(...)"}', json.dumps([0]*18)):
                source.write_text(raw)
                with self.assertRaises(ValueError):
                    sr.read_view(source)

    @unittest.skipUnless(os.environ.get("BIOFIGURE_TEST_PDB"), "provide a local single-chain test PDB")
    def test_real_coordinates_and_saved_camera(self):
        from PIL import Image
        from pypdf import PdfReader
        source = Path(os.environ["BIOFIGURE_TEST_PDB"]).resolve()
        digest = hashlib.sha256(source.read_bytes()).hexdigest()
        with tempfile.TemporaryDirectory() as d:
            first = Path(d) / "styles"
            second = Path(d) / "replay"
            cmd = [sys.executable, str(CLI), "structure", str(source)]
            subprocess.run(cmd + ["--out", str(first), "--preset", "compare", "--dpi", "110",
                                  "--size-mm", "76", "80"], check=True, cwd=d)
            subprocess.run(cmd + ["--out", str(second), "--view", str(first/"scene.json")],
                           check=True, cwd=d)
            meta = json.loads((first/"scene.json").read_text())
            self.assertEqual(meta["input_sha256"], digest)
            self.assertEqual(hashlib.sha256(source.read_bytes()).hexdigest(), digest)
            self.assertEqual(meta["visual_review"], "required")
            self.assertEqual(meta["view"], json.loads((second/"scene.json").read_text())["view"])
            self.assertEqual((first/"macaron.png").read_bytes(), (second/"macaron.png").read_bytes())
            solo = Path(d) / "isolated_lab"
            subprocess.run(cmd + ["--out", str(solo), "--preset", "lab", "--view", str(first/"scene.json")],
                           check=True, cwd=d)
            self.assertEqual((first/"lab.png").read_bytes(), (solo/"lab.png").read_bytes())
            self.assertEqual(len({meta["sha256"][p+".png"] for p in sr.PRESETS}), 3)
            for name in sr.PRESETS:
                self.assertIn("set_view (", (first/(name+".pml")).read_text())
                page = PdfReader(first/(name+".pdf")).pages[0]
                with Image.open(first/(name+".png")) as png:
                    self.assertEqual(page["/Resources"]["/XObject"]["/Im"].get_data(), png.tobytes())
                self.assertAlmostEqual(float(page.mediabox.width)*25.4/72, 76, places=4)


@unittest.skipUnless(importlib.util.find_spec("pypdf"), "optional layout dependency")
class LayoutTests(unittest.TestCase):
    def test_declared_equal_peers_only(self):
        with patch.object(sys, "path", [str(ROOT/"skills/biofigure-layout/scripts"), *sys.path]):
            from assemble_pdf import check_equal_panels
        frames = {"a": (0, 0, 20, 20), "b": (23, 0.5, 43, 20.5), "c": (46, 0, 66, 20)}
        row = [{"direction": "row", "ids": ["c", "a", "b"]}]
        check_equal_panels(row, frames)
        check_equal_panels([], frames)
        for bad in [(47, 0, 67, 20), (46, 0.6, 66, 20.6), (46, 0, 69, 20)]:
            with self.assertRaises(ValueError):
                check_equal_panels(row, dict(frames, c=bad))
        with self.assertRaises(ValueError):
            check_equal_panels([{"direction": "column", "ids": ["a", "d"]}], frames)
