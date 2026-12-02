"""Build static, display-sized atlas images from the published catalog (Pillow)."""
import argparse
import hashlib
import io
import json
import os
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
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
    if not source:
        return None
    url = urlsplit(source)
    path = Path(unquote(url.path))
    if url.scheme or url.netloc or path.is_absolute() or '..' in path.parts:
        return None
    return site / path


def variant(source, edge, output):
    with Image.open(source) as opened:
        image = ImageOps.exif_transpose(opened)
        alpha = 'A' in image.getbands() or 'transparency' in image.info
        image = image.convert('RGBA' if alpha else 'RGB')
        image.thumbnail((edge, edge), Image.Resampling.LANCZOS)
        buffer = io.BytesIO()
        image.save(buffer, format='WEBP', quality=86, method=4)
        content = buffer.getvalue()
        name = hashlib.sha256(content).hexdigest()[:20] + '.webp'
        write_changed(output / name, content)
        return [name, image.width, image.height]


def render(row, site, output):
    source = row.get('thumbnail') or row.get('image')
    card = local_image(site, source)
    if not card:
        return None
    try:
        small = variant(card, 640, output)
    except (OSError, ValueError) as exc:
        print(f"{row['id']}: using the catalog image ({exc})")
        return None
    detail = local_image(site, row.get('image'))
    try:
        large = variant(detail if detail and detail.is_file() else card, 1280, output)
    except (OSError, ValueError):
        large = small
    return [source, *small, *large]


def generate(site):
    rows = json.loads((site / 'gallery.json').read_text(encoding='utf-8'))['figures']
    output = site / 'card-previews'
    output.mkdir(exist_ok=True)
    ids = [row['id'] for row in rows]
    if len(set(ids)) != len(ids):
        raise ValueError('Duplicate figure ID in gallery.json')
    with ThreadPoolExecutor(max_workers=4) as pool:
        records = pool.map(lambda row: render(row, site, output), rows)
        entries = {key: value for key, value in zip(ids, records) if value}
    payload = json.dumps({'version': 2, 'figures': entries}, ensure_ascii=False,
                         separators=(',', ':')).encode('utf-8')
    write_changed(output / 'index.json', payload)
    print(f'{len(entries)}/{len(rows)} cards have display-sized previews.')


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
