"""Generate browse-sized WebP files for every local thumbnail in gallery.json.

Run from any directory with Python and Pillow. The index is replaced last so
readers keep valid image URLs while new assets are being generated.
"""
import argparse
import base64
import hashlib
import io
import json
import os
from pathlib import Path
import tempfile
from urllib.parse import unquote, urlsplit

from PIL import Image, ImageOps


def write_changed(path, content):
    if path.is_file() and path.read_bytes() == content:
        return
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temporary = Path(handle.name)
        handle.write(content)
    try:
        temporary.chmod(0o644)
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def local_image(site, source):
    url = urlsplit(source)
    path = Path(unquote(url.path))
    if url.scheme or url.netloc or path.is_absolute() or '..' in path.parts:
        return None
    return site / path


def encode(image, edge, quality):
    sample = image.copy()
    sample.thumbnail((edge, edge), Image.Resampling.LANCZOS)
    encoded = io.BytesIO()
    sample.save(encoded, format='WEBP', quality=quality, method=6)
    return encoded.getvalue(), sample.size


def generate(site):
    rows = json.loads((site / 'gallery.json').read_text(encoding='utf-8'))['figures']
    output = site / 'card-previews'
    output.mkdir(exist_ok=True)
    entries = {}
    seen = set()
    for row in rows:
        key = row['id']
        if key in seen:
            raise ValueError(f'Duplicate figure ID: {key}')
        seen.add(key)
        source = row.get('thumbnail') or row.get('image')
        if not source:
            continue
        path = local_image(site, source)
        if not path:
            continue
        try:
            with Image.open(path) as opened:
                image = ImageOps.exif_transpose(opened)
                alpha = 'A' in image.getbands() or 'transparency' in image.info
                image = image.convert('RGBA' if alpha else 'RGB')
                preview, (width, height) = encode(image, 400, 77)
                tiny, _ = encode(image, 40, 45)
        except (OSError, ValueError) as exc:
            print(f'{key}: using the catalog thumbnail ({exc})')
            continue
        name = hashlib.sha256(preview).hexdigest()[:20] + '.webp'
        write_changed(output / name, preview)
        entries[key] = [source, name, width, height, base64.b64encode(tiny).decode('ascii')]
    payload = json.dumps({'version': 1, 'figures': entries}, ensure_ascii=False,
                         separators=(',', ':')).encode('utf-8')
    write_changed(output / 'index.json', payload)
    print(f'{len(entries)}/{len(rows)} cards have generated previews.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('site_root', nargs='?', type=Path,
                        default=Path(__file__).resolve().parents[1])
    root = parser.parse_args().site_root.resolve()
    generate(root)
    homepage = root / 'index.html'
    if homepage.is_file() and 'id="atlas-data"' in homepage.read_text(encoding='utf-8'):
        from build_atlas_shell import refresh
        refresh(root)
