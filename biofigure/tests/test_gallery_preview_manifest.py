"""Offline release binding and preview-cache integrity checks."""
import hashlib
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import gallery_preview_manifest as manifest


class PreviewManifestTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name).resolve()
        self.site = root / 'work/release/site'
        self.cache = root / 'cache'
        self.bundle = root / 'manifest.json'
        env = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(root / 'profile.sqlite'))
        env.start()
        self.addCleanup(env.stop)
        settings = patch.multiple(manifest, PROJECT=root, MANIFEST=self.bundle)
        settings.start()
        self.addCleanup(settings.stop)
        self.row = {'id': 'tree', 'image': 'assets/tree.webp', 'thumbnail': 'assets/small.webp'}
        for base in (self.site, self.cache):
            (base / 'assets').mkdir(parents=True)
            (base / 'gallery.json').write_text(json.dumps({'figures': [self.row]}))
        (self.site / 'index.html').write_text(
            '<script id="atlas-data" data-catalog-src="gallery.json"></script>')
        (self.site / self.row['image']).write_bytes(b'full')
        (self.site / self.row['thumbnail']).write_bytes(b'small')
        self.local = self.cache / self.row['thumbnail']
        self.local.write_bytes(b'small')
        os.utime(self.local, (10, 10))
        self.data = manifest.build_manifest(self.site)
        self.bundle.write_text(json.dumps(self.data))

    def test_cache_and_exact_mirror_are_read_only(self):
        before = self.local.stat().st_mtime_ns
        self.assertEqual(self.data['mirror'], 'work/release/site')
        self.assertNotIn(str(self.site.parent), self.bundle.read_text())
        with patch('gallery_cache.urlopen', side_effect=AssertionError('No network')):
            find = manifest.manifest_fallback(self.cache)
            self.assertEqual(find.mirror, self.site)
            self.assertEqual(find(self.row, 'thumbnail'), self.local)
            self.assertEqual(find(self.row, 'image'), self.site / self.row['image'])
        self.assertFalse((self.cache / self.row['image']).exists())
        self.assertEqual(before, self.local.stat().st_mtime_ns)
        self.assertEqual(sorted(p.name for p in self.cache.iterdir()), ['assets', 'gallery.json'])

    def test_changed_cache_bytes_or_binding_never_use_the_mirror_to_mask_conflict(self):
        find = manifest.manifest_fallback(self.cache)
        for changes in [{'id': 'another'}, {'thumbnail': 'assets/tree.webp'},
                        {'thumbnail': '../assets/small.webp'}, {'thumbnail_sha256': 'a' * 64}]:
            self.assertIsNone(find(dict(self.row, **changes), 'thumbnail'))
        self.assertIsNone(find(self.row, 'code'))
        self.local.write_bytes(b'changed')
        self.assertIsNone(find(self.row, 'thumbnail'))
        (self.site / self.row['image']).write_bytes(b'changed')
        self.assertIsNone(find(self.row, 'image'))

    def test_unknown_or_changed_catalogue_does_not_reuse_an_old_release(self):
        find = manifest.manifest_fallback(self.cache)
        (self.cache / 'gallery.json').write_text('{"figures": []}')
        self.assertIsNone(find(self.row, 'thumbnail'))
        self.assertIsNone(manifest.manifest_fallback(self.cache)(self.row, 'image'))

    def test_changed_mirror_does_not_hide_valid_cache(self):
        find = manifest.manifest_fallback(self.cache)
        (self.site / 'gallery.json').write_text('{"figures": []}')
        self.assertIsNone(find(self.row, 'image'))
        find = manifest.manifest_fallback(self.cache)
        self.assertIsNone(find.mirror)
        self.assertEqual(find(self.row, 'thumbnail'), self.local)
        self.assertIsNone(find(self.row, 'image'))

    def test_cache_symlink_escape_and_malformed_manifest_are_rejected(self):
        try:
            (self.cache / self.row['image']).symlink_to(self.site / self.row['image'])
        except OSError:
            self.skipTest('symlinks unavailable')
        self.assertIsNone(manifest.manifest_fallback(self.cache)(self.row, 'image'))
        self.bundle.write_text('{')
        self.assertIsNone(manifest.manifest_fallback(self.cache)(self.row, 'thumbnail'))

    def test_generation_refuses_a_conflicting_declared_hash(self):
        self.row['image_sha256'] = hashlib.sha256(b'other').hexdigest()
        (self.site / 'gallery.json').write_text(json.dumps({'figures': [self.row]}))
        with self.assertRaisesRegex(ValueError, 'hash mismatch'):
            manifest.build_manifest(self.site)


if __name__ == '__main__':
    unittest.main()
