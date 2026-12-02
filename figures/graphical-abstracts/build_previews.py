"""Build clear, single-source thumbnails and comparison-board images from gallery.json."""
import argparse
import hashlib
import html
import io
import json
import re
from pathlib import Path
from urllib.parse import quote, unquote, urlsplit

from PIL import Image, ImageOps

START = '<!-- generated editable collection -->'
END = '<!-- end generated editable collection -->'


def generate_image(root, folder, source, limit, quality):
    uri = urlsplit(source)
    relative = unquote(uri.path)
    if uri.scheme or uri.netloc or relative.startswith('/') or '..' in Path(relative).parts:
        return None
    try:
        with Image.open(root / relative) as opened:
            image = ImageOps.exif_transpose(opened).convert('RGBA')
            image.thumbnail((limit, limit), Image.Resampling.LANCZOS)
            sheet = Image.new('RGB', image.size, 'white')
            sheet.paste(image, mask=image.getchannel('A'))
    except (OSError, ValueError, Image.DecompressionBombError):
        return None
    out = io.BytesIO()
    sheet.save(out, 'WEBP', quality=quality, method=6)
    data = out.getvalue()
    filename = hashlib.sha256(data).hexdigest()[:16] + '.webp'
    destination = folder / filename
    if not destination.exists():
        destination.write_bytes(data)
    return 'previews/' + filename, sheet.width, sheet.height


def fallback_url(source):
    url = urlsplit(source)
    if url.scheme in ('http', 'https') or (url.path.startswith('/') and not url.scheme):
        return source
    if source and not url.scheme and not url.netloc and '..' not in Path(unquote(url.path)).parts:
        return '../../' + source
    return ''


def build(root):
    here = root / 'figures/graphical-abstracts'
    output = here / 'previews'
    output.mkdir(exist_ok=True)
    cards = []
    escape = html.escape
    for row in json.loads((root / 'gallery.json').read_text())['figures']:
        edit = row.get('editable') or {}
        if not edit.get('svg'):
            continue
        key = row['id'].upper()
        name = row.get('title') or row.get('chart') or {}
        en = name.get('en') or name.get('zh') or key
        zh = name.get('zh') or en
        source = row.get('thumbnail') or row.get('image') or edit.get('original') or ''
        original = edit.get('original') or row.get('image') or source
        # Both surfaces choose their final asset before painting. Favour the original's
        # detail when the catalog thumbnail is itself a small rendition.
        small = generate_image(root, output, original, 640, 86)
        large = generate_image(root, output, original, 1280, 89)
        if not small and source != original:
            small = generate_image(root, output, source, 640, 86)
            large = generate_image(root, output, source, 1280, 89)
        size = row.get('size')
        width, height = size if isinstance(size, list) and len(size) == 2 and all(type(v) is int and v > 0 for v in size) else (1, 1)
        preview, width, height = small or (fallback_url(source), width, height)
        display = large[0] if large else preview
        priority = 'loading="eager"' if len(cards) < 4 else 'loading="lazy"'
        if not cards:
            priority += ' fetchpriority="high"'
        url = '?view=figure&amp;lang=en#' + quote(key, safe='')
        image = f'<img src="{escape(preview)}" width="{width}" height="{height}" alt="" decoding="async" data-wait {priority}>' if preview else ''
        cards.append(f'<a class="collection-card" data-key="{escape(key)}" data-source="{escape(source)}" data-original="{escape(original)}" data-display="{escape(display)}" href="{url}"><span class="collection-image">{image}</span><span class="collection-caption"><span class="collection-title" data-en="{escape(en)}" data-zh="{escape(zh)}">{escape(en)}</span><span class="collection-open" aria-hidden="true">↗</span></span></a>')
    page = here / 'index.html'
    before, after = page.read_text().split(START, 1)
    _, after = after.split(END, 1)
    markup = before + START + '\n' + '\n'.join(cards) + '\n' + END + after
    for file in ('viewer.js', 'viewer.css'):
        fingerprint = hashlib.sha256((here / file).read_bytes()).hexdigest()[:12]
        markup = re.sub(re.escape(file) + r'\?v=[a-f0-9]+', file+'?v='+fingerprint, markup)
    page.write_text(markup)
    print(f'Prepared {len(cards)} editable gallery cards.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('site_root', nargs='?', type=Path, default=Path(__file__).resolve().parents[2])
    build(parser.parse_args().site_root)
