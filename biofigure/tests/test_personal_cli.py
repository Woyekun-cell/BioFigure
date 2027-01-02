import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

from PIL import Image

CLI = Path(__file__).resolve().parents[1] / "bin" / "biofigure"


class LocalCliTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.profile = self.root / "private" / "profile.sqlite"
        self.env = dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.profile))

    def call(self, *args, check=True):
        return subprocess.run([str(CLI), *args], cwd=self.root, env=self.env, text=True,
                              capture_output=True, check=check)

    def test_temporary_refs_and_reads_do_not_collect_or_create_a_profile(self):
        names = [f"图 {i}.png" for i in range(5)]
        for name in names:
            Image.new("RGB",(4,4)).save(self.root / name)
        self.assertEqual(json.loads(self.call("gallery", "list").stdout), [])
        brief = json.loads(self.call("gallery", "brief", "--family", "matrix", "留白", *names).stdout)
        self.assertEqual([Path(r["image"]).name for r in brief["selected"]], names)
        self.assertFalse(self.profile.exists())

    def test_official_star_uses_only_the_profile_index_until_a_figure_is_needed(self):
        site = self.profile.parent / "gallery" / self.profile.stem
        site.mkdir(parents=True)
        self.env.pop("BIOFIGURE_GALLERY_DIR", None)
        row = {"id":"official-1", "category":"heatmap", "title":{"zh":"热图"}, "image":"plot.png"}
        sha = "a" * 40
        script = b"plot(1)"
        url = "https://raw.githubusercontent.com/Woyekun-cell/BioFigure/" + sha + "/Gallery/demo/main.R"
        row["resources"] = {"code":[{"url":url,"sha256":hashlib.sha256(script).hexdigest()}]}
        (site / "gallery.json").write_text(json.dumps({"figures":[row]}))
        self.call("gallery", "star", row["id"])
        starred = json.loads(self.call("gallery", "get", "--family", "matrix").stdout)["starred"]
        self.assertEqual([r["id"] for r in starred], [row["id"]])
        self.assertEqual(list(site.iterdir()), [site / "gallery.json"])
        self.assertFalse(Path(str(self.profile) + ".images").exists())
        path = site / "resources/linked" / sha / "Gallery/demo/main.R"
        path.parent.mkdir(parents=True)
        path.write_bytes(script)
        Image.new("RGB", (4, 4)).save(site / "plot.png")
        brief = json.loads(self.call("gallery", "brief", "--family", "matrix", "参考", row["id"]).stdout)
        self.assertEqual(brief["selected"][0]["image"], str((site / "plot.png").resolve()))
        self.assertEqual(brief["selected"][0]["code"], [str(path.resolve())])
        path.write_bytes(b"unverified")
        retry = json.loads(self.call("gallery", "brief", "--family", "matrix", "参考", row["id"]).stdout)
        self.assertEqual(retry["selected"][0]["code"], [])
        self.assertEqual(retry["selected"][0]["code_urls"], [url])
        self.call("gallery", "unstar", row["id"])

    def test_recent_is_read_only_and_distinct_from_favorites(self):
        self.assertEqual(json.loads(self.call("gallery","recent").stdout), [])
        self.assertFalse(self.profile.exists())
        script = CLI.parents[1] / "scripts"
        import sys
        subprocess.run([sys.executable, "-c",
                        "import sys; sys.path.insert(0,sys.argv[1]); import personal_style as p; "
                        "p.remember_card('a','handoff'); p.remember_card('b','export'); "
                        "p.remember_card('a','render')", str(script)], env=self.env, check=True)
        recent = json.loads(self.call("gallery","recent").stdout)
        self.assertEqual([(r["gallery_id"],r["stage"]) for r in recent], [("a","render"),("b","export")])
        self.assertEqual(set(recent[0]), {"gallery_id","stage","last_used"})
        self.assertFalse(self.profile.exists())
        self.assertEqual(json.loads(self.call("gallery","list").stdout), [])
        self.assertEqual(json.loads(self.call("gallery","changes").stdout)["events"], [])
        self.assertEqual(json.loads(self.call("gallery","get","--family","matrix").stdout)["defaults"], {})

    def test_save_star_select_and_error_status(self):
        Image.new("RGB",(4,4)).save(self.root / "example.png")
        key = self.call("gallery", "save", "example.png", "--family", "matrix").stdout.strip()
        self.call("gallery", "star", key, "--tag", "留白")
        selected = json.loads(self.call("gallery","brief","--family","matrix","用于新图",key).stdout)
        self.assertEqual(selected["selected"][0]["tags"], ["留白"])
        self.assertEqual(len(json.loads(self.call("gallery","list").stdout)), 1)
        self.assertNotEqual(self.call("bad-command",check=False).returncode, 0)
        self.assertNotEqual(self.call("gallery","get",check=False).returncode, 0)


if __name__ == "__main__":
    unittest.main()
