"""Refresh the editable collection's first paint from the published gallery.json."""
import argparse
import base64
import hashlib
import html
import io
import json
from pathlib import Path
from urllib.parse import quote, urlsplit

from PIL import Image, ImageOps

START = '<!-- generated editable collection -->'
END = '<!-- end generated editable collection -->'


def encode(image, limit, quality):
    view = image.copy()
    view.thumbnail((limit, limit), Image.Resampling.LANCZOS)
    buffer = io.BytesIO()
    view.save(buffer, 'WEBP', quality=quality, method=6)
    return buffer.getvalue(), view.width, view.height


def build(root):
    here = root / 'figures/graphical-abstracts'
    target = here / 'previews'
    target.mkdir(exist_ok=True)
    cards = []
    escape = lambda value: html.escape(str(value), quote=True)
    for row in json.loads((root / 'gallery.json').read_text())['figures']:
        edit = row.get('editable') or {}
        if not edit.get('svg'):
            continue
        key = row['id']
        name = row.get('title') or row.get('chart') or {}
        en, zh = name.get('en') or name.get('zh') or key, name.get('zh') or name.get('en') or key
        source = row.get('thumbnail') or row.get('image') or edit.get('original') or ''
        uri = urlsplit(source)
        local = root / uri.path
        valid_source = not uri.scheme and not uri.netloc and not uri.path.startswith('/') and '..' not in Path(uri.path).parts
        image = None
        if valid_source and source and local.is_file():
            try:
                with Image.open(local) as img:
                    # Scientific artwork sits on white, including transparent panels.
                    rgba = ImageOps.exif_transpose(img).convert('RGBA')
                    image = Image.new('RGB', rgba.size, 'white')
                    image.paste(rgba, mask=rgba.getchannel('A'))
            except (OSError, ValueError, Image.DecompressionBombError):
                # SVG and some other browser image formats have no Pillow decoder.
                image = None
        if image is not None:
            data, width, height = encode(image, 480, 73)
            digest = hashlib.sha256(data).hexdigest()[:16]
            preview = f'previews/{digest}.webp'
            if not (here / preview).exists():
                (here / preview).write_bytes(data)
            # The first visible row has real, miniature artwork in the HTML itself.
            if len(cards) < 4:
                mini, _, _ = encode(image, 96, 43)
                base = base64.b64encode(mini).decode('ascii')
            else:
                base = ''
        else:
            if source and valid_source:
                preview = '../../' + source
            elif uri.scheme in ('http', 'https') or (uri.path.startswith('/') and not uri.scheme):
                preview = source
            else:
                preview = ''
            size = row.get('size')
            width, height = size if isinstance(size, list) and len(size) == 2 and all(type(v) is int and v > 0 for v in size) else (1, 1)
            base = ''
        card_id = key.upper()
        url = '?view=figure&amp;lang=en#' + quote(card_id, safe='')
        priority = 'loading="eager"' if len(cards) < 4 else 'loading="lazy"'
        if not cards:
            priority += ' fetchpriority="high"'
        tile_style = f' style="background-image:url(data:image/webp;base64,{base})"' if base else ''
        image_tag = f'<img src="{escape(preview)}" width="{width}" height="{height}" alt="" decoding="async" {priority}>' if preview else ''
        cards.append(f'<a class="collection-card" data-key="{escape(card_id)}" data-source="{escape(source)}" href="{url}"><span class="collection-image"{tile_style}>{image_tag}</span><span class="collection-caption"><span class="collection-title" data-en="{escape(en)}" data-zh="{escape(zh)}">{escape(en)}</span><span class="collection-open" aria-hidden="true">↗</span></span></a>')
    page = here / 'index.html'
    before, after = page.read_text().split(START, 1)
    _, after = after.split(END, 1)
    page.write_text(before + START + '\n' + '\n'.join(cards) + '\n' + END + after)
    print(f'Prepared {len(cards)} editable gallery cards.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('site_root', nargs='?', type=Path, default=Path(__file__).resolve().parents[2])
    build(parser.parse_args().site_root)
