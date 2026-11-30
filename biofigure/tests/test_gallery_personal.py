from contextlib import closing
from io import BytesIO
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from gallery_personal import import_personal, personal_preview, personal_rows, safe_personal_image
from personal_style import collect, connect, list_references, mark


def image_bytes(fmt):
    with BytesIO() as output:
        Image.new("RGB", (16, 12), "blue").save(output, format=fmt)
        return output.getvalue()


class PersonalGalleryTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        self.profile = self.root / "my profile.sqlite"

    def test_uploads_share_existing_profile_keep_original_bytes_and_deduplicate(self):
        for fmt, mime, ext in (("PNG", "image/png", ".png"), ("JPEG", "image/jpeg", ".jpg"),
                              ("WEBP", "image/webp", ".webp")):
            original = image_bytes(fmt)
            added = import_personal(self.profile, "我的图 " + fmt + ext, mime, original)
            ident = added["id"]
            with closing(connect(self.profile)) as db:
                mark(db, ident, True, ["favorite shape"])
            duplicate = import_personal(self.profile, "another name" + ext, mime, original)
            self.assertEqual(duplicate, added)
            self.assertEqual(safe_personal_image(self.profile, ident).read_bytes(), original)
            row = next(card for card in personal_rows(self.profile) if card["id"] == ident)
            self.assertTrue(row["personal"])
            self.assertTrue(row["starred"])
            self.assertEqual(row["category"], "personal")
            self.assertEqual(row["image"], "api/personal/" + ident)
            self.assertEqual(row["filename"], "我的图 " + fmt + ext)
            self.assertEqual(row["resources"], {"code": [], "data": []})
        self.assertEqual(len(list_references(self.profile)), 3)
        self.assertEqual(personal_rows(self.root / "other.sqlite"), [])
        self.assertFalse((self.root / "other.sqlite").exists())

    def test_existing_cli_reference_continues_to_resolve_private_storage(self):
        legacy = self.root / "original.tiff"
        original = image_bytes("TIFF")
        legacy.write_bytes(original)
        with closing(connect(self.profile)) as db:
            ident = collect(db, legacy, title="Retained TIFF", starred=True, family="time")
            with db:
                db.execute("INSERT INTO figures VALUES(?,?,?,?,?,?)",
                           ("public-example", "Public reference", str(legacy), "time", 1, None))
        self.assertEqual([row["id"] for row in personal_rows(self.profile)], [ident])
        self.assertEqual(safe_personal_image(self.profile, ident).read_bytes(), original)
        with self.assertRaises(FileNotFoundError):
            safe_personal_image(self.profile, "public-example")
        self.assertEqual(legacy.read_bytes(), original)

    def test_serving_rejects_unregistered_ids_foreign_paths_and_symlink(self):
        added = import_personal(self.profile, "figure.png", "image/png", image_bytes("PNG"))
        ident = added["id"]
        target = safe_personal_image(self.profile, ident)
        foreign = self.root / target.name
        foreign.write_bytes(target.read_bytes())
        for bad in ("../../" + ident, "image-" + "a" * 64, None):
            with self.assertRaises(FileNotFoundError):
                safe_personal_image(self.profile, bad)
        with closing(connect(self.profile)) as db, db:
            db.execute("UPDATE figures SET image=? WHERE id=?", (str(foreign), ident))
        self.assertEqual(personal_rows(self.profile), [])
        with self.assertRaises(FileNotFoundError):
            safe_personal_image(self.profile, ident)
        with closing(connect(self.profile)) as db, db:
            db.execute("UPDATE figures SET image=? WHERE id=?", (str(target), ident))
        target.unlink()
        target.symlink_to(foreign)
        with self.assertRaises(FileNotFoundError):
            safe_personal_image(self.profile, ident)

    def test_rejects_corrupt_mismatched_animated_and_oversize_uploads(self):
        png = image_bytes("PNG")
        with self.assertRaisesRegex(ValueError, "contents"):
            import_personal(self.profile, "name.jpg", "image/jpeg", png)
        with self.assertRaisesRegex(ValueError, "could not be read"):
            import_personal(self.profile, "name.png", "image/png", b"not an image")
        with BytesIO() as output:
            Image.new("RGB", (8, 8), "blue").save(
                output, format="PNG", save_all=True, append_images=[Image.new("RGB", (8, 8), "red")],
                duration=100, loop=0)
            with self.assertRaisesRegex(ValueError, "still"):
                import_personal(self.profile, "animation.png", "image/png", output.getvalue())
        with patch("gallery_personal.MAX_UPLOAD_BYTES", 10), self.assertRaisesRegex(ValueError, "20 MiB"):
            import_personal(self.profile, "name.png", "image/png", png)
        with patch("gallery_personal.MAX_UPLOAD_PIXELS", 10), self.assertRaisesRegex(ValueError, "pixels"):
            import_personal(self.profile, "name.png", "image/png", png)
        self.assertFalse(self.profile.exists())

    def test_agent_previews_bound_legacy_images_without_overwriting_originals(self):
        folder = self.root / "attachments"
        folder.mkdir()
        original = self.root / "private.png"
        original.write_bytes(image_bytes("PNG"))
        self.assertEqual(personal_preview(original, folder), original)
        for digest in ("a" * 64, "b" * 64):
            legacy = self.root / (digest + ".tiff")
            Image.new("RGBA", (1800, 90), (10, 40, 90, 150)).save(legacy)
            data = legacy.read_bytes()
            result = personal_preview(legacy, folder)
            self.assertEqual(result.name, "personal-" + digest + ".webp")
            self.assertEqual(result.parent, folder)
            self.assertLessEqual(result.stat().st_size, 5_000_000)
            with Image.open(result) as preview:
                self.assertEqual(preview.format, "WEBP")
                self.assertEqual(preview.size, (1500, 75))
                self.assertEqual(preview.mode, "RGBA")
            self.assertEqual(legacy.read_bytes(), data)
