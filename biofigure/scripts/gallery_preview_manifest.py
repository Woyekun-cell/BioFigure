"""Read-only reuse of verified, versioned public gallery previews.

After preparing a complete, trusted Atlas release, regenerate the bundled
manifest with `python3 biofigure/scripts/gallery_preview_manifest.py SITE`.
Unknown releases keep the ordinary gallery cache policy.
"""
import argparse
import hashlib
import json
from pathlib import Path
from stat import S_ISREG

from gallery_cache import MAX_FILE_BYTES, OnlineGallery, _relative, installed_release


PROJECT = Path(__file__).resolve().parents[2]
MANIFEST = PROJECT / 'biofigure/atlas/gallery-preview-manifest.json'
FIELDS = ('image', 'thumbnail')


def _file(root, relative):
    path = root / _relative(relative)
    if path.resolve() != path:
        raise ValueError('Unexpected symlink in gallery preview path')
    return path


def _digest(path):
    if not path.is_file() or not 0 < path.stat().st_size <= MAX_FILE_BYTES:
        raise ValueError(f'Invalid or missing gallery file: {path.name}')
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build_manifest(site):
    site = Path(site).resolve()
    index = _file(site, 'gallery.json')
    version = _digest(index)
    rows, _, declared, _ = OnlineGallery(site)._catalog(site)
    previews = {}
    for ident, row in rows.items():
        previews[ident] = {}
        for field in FIELDS:
            raw = row[field]
            digest = _digest(_file(site, raw))
            if declared.get(_relative(raw), digest) != digest:
                raise ValueError(f'Published preview hash mismatch: {ident} {field}')
            previews[ident][field] = [raw, digest]
    if _digest(index) != version:
        raise ValueError('Gallery changed during manifest generation')
    return {'schema': 1, 'gallery_sha256': version, 'previews': previews,
            'mirror': site.relative_to(PROJECT).as_posix() if site.is_relative_to(PROJECT) else None}


def _stamp(directory):
    stat = (directory / 'gallery.json').stat()
    return stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns, stat.st_ctime_ns


def _pin(directory, version):
    """Pin one catalogue per search. Invalidate if another process refreshes it."""
    index = _file(directory, 'gallery.json')
    stamp = _stamp(directory)
    if _digest(index) != version:
        raise ValueError('Different gallery edition')
    return stamp


class _Fallback:
    def __init__(self, directory):
        self.mirror = None
        self.previews = {}
        try:
            self.directory = Path(directory).resolve()
            manifest = installed_release(self.directory) or json.loads(MANIFEST.read_bytes())
            if not isinstance(manifest, dict) or manifest.get('schema') != 1:
                return
            version = manifest['gallery_sha256']
            self.stamp = _pin(self.directory, version)
            if isinstance(manifest['previews'], dict):
                self.previews = manifest['previews']
            if manifest.get('mirror'):
                mirror = _file(PROJECT, manifest['mirror'])
                self.mirror_stamp = _pin(mirror, version)
                self.mirror = mirror
        except (KeyError, OSError, RuntimeError, ValueError):
            # An absent/mismatched mirror does not invalidate verified cache files.
            pass

    def __call__(self, row, field):
        verified = self.read_verified(row, field)
        return verified[0] if verified else None

    def read_verified(self, row, field):
        """Return the actual bytes checked, avoiding a second open after validation."""
        if field not in FIELDS or not isinstance(row, dict):
            return None
        try:
            raw, digest = self.previews[row['id']][field]
            if raw != row[field] or _stamp(self.directory) != self.stamp:
                return None
            declared = row.get(field + '_sha256')
            if declared is not None and (not isinstance(declared, str) or declared.lower() != digest):
                return None
            path = _file(self.directory, raw)
            # Only missing bytes may fall back to the mirror. A mismatch blocks
            # that asset instead of hiding a failed local integrity check.
            if self.mirror is not None and not path.exists():
                if _stamp(self.mirror) != self.mirror_stamp:
                    return None
                path = _file(self.mirror, raw)
            info = path.stat()
            if not S_ISREG(info.st_mode) or not 0 < info.st_size <= MAX_FILE_BYTES:
                return None
            data = path.read_bytes()
            return (path, data, digest) if hashlib.sha256(data).hexdigest() == digest else None
        except (KeyError, OSError, RuntimeError, TypeError, ValueError):
            return None


def manifest_fallback(directory):
    """Return a per-search lookup(row, field) with an optional same-release .mirror."""
    return _Fallback(directory)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('site', type=Path, help='Complete local release containing index.html and gallery.json')
    parser.add_argument('--output', type=Path, default=MANIFEST)
    args = parser.parse_args()
    data = build_manifest(args.site)
    args.output.write_text(json.dumps(data, separators=(',', ':'), sort_keys=True) + '\n', encoding='utf-8')
    print(f"{len(data['previews'])} cards, catalogue SHA-256 {data['gallery_sha256']}")
