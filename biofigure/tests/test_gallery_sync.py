"""Publish in a throwaway local Git repository. Never use the personal gallery or a remote."""

import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from gallery_cache import OnlineGallery, installed_release, linked_resource
from gallery_handoff import handoff_fields, stage_reference
from gallery_reference_cards import gallery_cards
from gallery_sync import check_local, install


def digest(data):
    return hashlib.sha256(data).hexdigest()


class GallerySyncTests(unittest.TestCase):
    def git(self, *args):
        return (
            subprocess.check_output(
                [
                    "git",
                    "-c",
                    "user.name=Tests",
                    "-c",
                    "user.email=test@example.invalid",
                    "-c",
                    "commit.gpgsign=false",
                    "-c",
                    "core.hooksPath=/dev/null",
                    *args,
                ],
                cwd=self.site,
            )
            .decode()
            .strip()
        )

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name).resolve()
        self.site = self.base / "test site"
        self.site.mkdir()
        self.cache = self.base / "gallery" / "private"
        self.receipt = self.base / "verified-pages.json"
        self.profile = self.base / "private.sqlite"
        isolated = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.profile))
        isolated.start()
        os.environ.pop("BIOFIGURE_GALLERY_DIR", None)
        self.addCleanup(isolated.stop)
        network = patch("gallery_cache.urlopen", side_effect=AssertionError("unexpected network request"))
        self.requests = network.start()
        self.addCleanup(network.stop)
        self.git("init", "-q")
        table = b"value\n54\n"
        (self.site / "table.csv").write_bytes(table)
        self.git("add", "table.csv")
        self.git("commit", "-qm", "data")
        self.url = (
            "https://raw.githubusercontent.com/Woyekun-cell/BioFigure/"
            + self.git("rev-parse", "HEAD")
            + "/table.csv"
        )
        self.git("rm", "-q", "table.csv")
        Image.new("RGB", (80, 60), "navy").save(self.site / "image.png")
        Image.new("RGB", (20, 15), "red").save(self.site / "small.png")
        (self.site / "draw.py").write_bytes(b"print(54)")
        (self.site / "extra.js").write_bytes(b"// dependency")
        (self.site / "index.html").write_text(
            '<script src="extra.js"></script>'
            '<script id="atlas-data" data-catalog-src="gallery.json"></script>'
        )
        self.row = {
            "id": "one",
            "image": "image.png",
            "thumbnail": "small.png",
            "title": {"en": "Heatmap", "zh": "热图"},
            "category": "heatmap",
            "categories": ["heatmap"],
            "resources": {
                "code": [{"url": "draw.py", "sha256": digest(b"print(54)")}],
                "data": [
                    {"url": self.url, "sha256": digest(table)},
                    {"url": "https://paper.example/original"},
                ],
            },
        }
        self.publish()

    def publish(self):
        (self.site / "gallery.json").write_text(json.dumps({"figures": [self.row]}))
        self.git("add", ".")
        self.git("commit", "-qm", "pages")
        self.git("update-ref", "refs/remotes/origin/gh-pages", "HEAD")
        files = {
            key: {"sha256": digest((self.site / key).read_bytes()), "http": "200 OK"}
            for key in ("gallery.json", "index.html")
        }
        self.proof = {"commit": self.git("rev-parse", "HEAD"), "files": files}
        self.receipt.write_text(json.dumps(self.proof))

    def sync(self, apply=True):
        return install(self.site, self.receipt, self.cache, apply=apply)

    def test_locally_resolvable_after_source_removed_and_old_timestamp(self):
        self.assertEqual(self.sync(False)["status"], "pending")
        self.assertFalse(self.cache.exists())
        self.assertEqual(self.sync()["status"], "installed")
        self.assertEqual(self.sync()["changed_files"], 0)
        self.assertFalse(self.profile.exists())
        self.assertEqual(
            (self.cache / "gallery.json").read_bytes(), (self.site / "gallery.json").read_bytes()
        )
        self.site.rename(self.base / "disconnected")
        os.utime(self.cache / "image.png", (1, 1))
        with patch("gallery_sync._git", side_effect=AssertionError("unexpected Git access")):
            self.assertEqual(check_local(self.cache)["complete_preview_pairs"], 1)
        store = OnlineGallery(self.cache)
        store.load()
        self.assertIn("extra.js", store.allowed)
        data = store.catalog()["figures"][0]["resources"]["data"]
        self.assertEqual(data[0]["url"], linked_resource(self.url))
        self.assertEqual(data[1]["url"], "https://paper.example/original")
        self.assertTrue(store.ensure("image.png", download=False).is_file())
        result = gallery_cards("", case_id="one")
        handoff = handoff_fields(result)
        self.assertEqual(handoff["gallery_handoff"]["status"], "paired")
        stage_reference(handoff, self.base / "replay")
        self.assertEqual((self.base / "replay/table.csv").read_bytes(), b"value\n54\n")
        self.requests.assert_not_called()

    def test_search_snapshot_rechecks_files_and_invalidates_edits(self):
        import sqlite3
        from contextlib import closing
        import gallery_reference_cards as cards
        self.sync()
        with patch.object(cards,'_open',wraps=cards._open) as prepare:
            first=gallery_cards('热图')
            self.assertEqual(first['results'][0]['gallery_id'],'one')
            self.assertEqual(gallery_cards('热图'),first)
            self.assertEqual(prepare.call_count,1)
        # Preserving mtime cannot make changed preview bytes pass validation.
        for name in ('small.png','image.png'):
            path=self.cache/name
            data=path.read_bytes()
            stamp=path.stat().st_mtime_ns
            path.write_bytes(data[:-1]+bytes([data[-1]^1]))
            os.utime(path,ns=(stamp,stamp))
        self.assertEqual(gallery_cards('热图')['results'],[])
        self.sync()
        self.assertEqual(gallery_cards('热图'),first)
        with closing(sqlite3.connect(self.profile.with_name('private-gallery.sqlite'))) as db:
            db.execute('PRAGMA journal_mode=WAL')
            db.execute('CREATE TABLE cards(id TEXT,hidden INTEGER,edits TEXT)')
            db.execute('INSERT INTO cards VALUES (?,?,?)',('one',1,None))
            db.commit()
            self.assertFalse(gallery_cards('热图')['results'])
            db.execute('UPDATE cards SET hidden=0')
            db.commit()
            self.assertEqual(gallery_cards('热图'),first)
        self.assertEqual(handoff_fields(gallery_cards('',case_id='one'))['gallery_handoff']['status'],'paired')
        self.requests.assert_not_called()

    def test_search_snapshot_tracks_new_release_and_profile(self):
        self.sync()
        self.assertTrue(gallery_cards('热图')['results'])
        with patch.dict(os.environ,BIOFIGURE_PERSONAL_DB=str(self.base/'other.sqlite')):
            self.assertFalse(gallery_cards('热图',offline=True)['results'])
        self.assertTrue(gallery_cards('热图')['results'])
        self.row['title']={'zh':'分组柱状图','en':'Grouped bar chart'}
        self.publish()
        self.sync()
        self.assertFalse(gallery_cards('热图')['results'])
        self.assertEqual(gallery_cards('柱状图')['results'][0]['title'],'分组柱状图')

    def test_repair_and_new_release_with_revision_adoption(self):
        self.sync()
        reader = OnlineGallery(self.cache)
        reader.load()
        old = reader.revision
        (self.cache / "image.png").write_bytes(b"broken")
        self.assertEqual(check_local(self.cache)["affected_previews"], ["one"])
        with self.assertRaises(FileNotFoundError):
            reader.ensure("image.png", download=False)
        self.assertEqual(self.sync()["changed_files"], 1)
        self.assertEqual(self.sync(False)["status"], "current")
        self.row["id"] = "two"
        self.publish()
        self.assertEqual(self.sync()["changed_files"], 1)
        self.assertEqual(reader.catalog()["figures"][0]["id"], "two")
        self.assertNotEqual(reader.revision, old)

    def test_incomplete_proof_unpublished_or_dirty_site_are_rejected(self):
        (self.site / "small.png").write_bytes(b"unpublished")
        with self.assertRaisesRegex(ValueError, "differs"):
            self.sync()
        self.git("restore", "small.png")
        self.git("update-ref", "refs/remotes/origin/gh-pages", "HEAD^")
        with self.assertRaisesRegex(ValueError, "gh-pages"):
            self.sync()
        self.git("update-ref", "refs/remotes/origin/gh-pages", "HEAD")
        self.proof["files"].pop("gallery.json")
        self.receipt.write_text(json.dumps(self.proof))
        with self.assertRaisesRegex(ValueError, "verification"):
            self.sync()
        self.assertFalse(self.cache.exists())

    def test_partial_batch_and_wrong_linked_input_are_rejected(self):
        expected = self.base / "page-hashes.json"
        expected.write_text(json.dumps({"extra.js": digest(b"// dependency")}))
        with self.assertRaisesRegex(ValueError, "Incomplete deployment"):
            self.sync()
        expected.unlink()
        self.row["resources"]["data"][0]["sha256"] = "0" * 64
        self.publish()
        with self.assertRaisesRegex(ValueError, "Invalid resource"):
            self.sync()

    def test_install_rolls_back_on_post_install_verification_error(self):
        self.sync()
        previous = installed_release(self.cache)
        self.row["id"] = "two"
        self.publish()
        with (
            patch.object(OnlineGallery, "_load", side_effect=ValueError("reopening failed")),
            self.assertRaisesRegex(ValueError, "reopening failed"),
        ):
            self.sync()
        self.assertEqual(installed_release(self.cache), previous)
        self.assertEqual(self.sync()["status"], "installed")

    def test_explicit_refresh_cannot_replace_full_gallery_with_partial_snapshot(self):
        self.sync()
        store = OnlineGallery(self.cache)
        previous = installed_release(self.cache)

        def download(name, path, **kwargs):
            path.write_bytes((self.site / name).read_bytes())

        with patch.object(store, "_download", side_effect=download):
            store.prepare()
            (self.site / "gallery.json").write_text("{}")
            with self.assertRaisesRegex(ValueError, "gallery-sync"):
                store.refresh_if_due(force=True)
        self.assertEqual(installed_release(self.cache), previous)

    def test_rejects_linked_target(self):
        self.cache.mkdir(parents=True)
        target = self.base / "private"
        target.write_bytes(b"untouched")
        (self.cache / "draw.py").symlink_to(target)
        with self.assertRaisesRegex(ValueError, "linked"):
            self.sync()
        self.assertEqual(target.read_bytes(), b"untouched")

    @unittest.skipIf(os.name == "nt", "Release maintenance uses a POSIX shell")
    def test_only_successful_batch_verification_triggers_install(self):
        wrapper = ROOT.parent / "tools/finish_gallery_release.sh"
        if not wrapper.is_file():
            self.skipTest("Standalone Skill installation without release tools")
        command = ["sh", str(wrapper), str(self.site), "sh", "-c"]
        rejected = subprocess.run([*command, "exit 7"], cwd=self.base, check=False)
        self.assertEqual(rejected.returncode, 7)
        self.assertFalse(self.cache.exists())
        result = subprocess.check_output([*command, "test -f verified-pages.json"], cwd=self.base)
        self.assertEqual(json.loads(result)["status"], "installed")
        self.assertEqual(installed_release(self.cache)["commit"], self.proof["commit"])

    def test_editable_sources_outside_code_and_data_are_installed(self):
        self.row["resources"] = {"code": [], "data": []}
        self.row["editable"] = {"svg": "drawing.svg", "pptx": "drawing.pptx", "attribution": "credit.txt"}
        for path in self.row["editable"].values():
            (self.site / path).write_text("stand-in")
        viewer = self.site / "figures/graphical-abstracts/index.html"
        viewer.parent.mkdir(parents=True)
        viewer.write_text("viewer")
        self.publish()
        self.sync()
        self.site.rename(self.base / "disconnected")
        store = OnlineGallery(self.cache)
        store.load()
        self.assertTrue(store.catalog()["local_editable"])
        self.assertTrue(store.ensure("credit.txt", download=False).is_file())
        result = gallery_cards("", case_id="one")["results"][0]
        self.assertEqual(result["material_status"], "editable")
        self.assertEqual(set(result["editable"]), {"svg", "pptx"})


if __name__ == "__main__":
    unittest.main()
