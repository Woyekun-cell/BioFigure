"""Refresh the public atlas's early image links and standalone-file fallback."""
import hashlib
import html
import json
import re


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(',', ':')).replace('<', r'\u003c')


def refresh(site):
    catalog = json.loads((site / 'gallery.json').read_text())
    previews = json.loads((site / 'card-previews/index.json').read_text())
    rows = catalog['figures']
    # Only lightweight display metadata belongs in the initial document.
    ready = []
    for row in rows:
        preview = previews['figures'].get(row['id'])
        if not preview:
            continue
        label = row.get('chart') or row.get('title') or {}
        ready.append([row['id'], preview[1], label.get('en') or row['id'],
                      label.get('zh') or label.get('en') or row['id'], row.get('categories') or [], preview[0],
                      preview[4], preview[2], preview[3], preview[5], preview[6]])
    page = site / 'index.html'
    markup = page.read_text()
    # Keep the catalog, preview index and file-mode backup on the same release.
    stamp = hashlib.sha256((compact(catalog) + compact(previews)).encode('utf-8')).hexdigest()[:12]
    markup = re.sub(r'(id="atlas-data")(?: data-version="[^"]*")?',
                    lambda m: m[1] + ' data-version="' + stamp + '"', markup, count=1)
    # Start the same catalogue request before parsing the card routing table.
    markup = re.sub(r'<link rel="preload" as="fetch" href="gallery[.]json[?]v=[a-f0-9]+" crossorigin>\n?', '', markup)
    hint = f'<link rel="preload" as="fetch" href="gallery.json?v={stamp}" crossorigin>'
    markup = markup.replace('</title>', '</title>\n' + hint, 1)
    # Strip stale inline data if an older publisher populated this slot.
    markup = re.sub(r'(<script type="application/json" id="atlas-data"[^>]*>).*?</script>',
                    lambda m: m[1] + '</script>', markup, count=1, flags=re.S)
    def insert(match):
        return match[1] + compact({'cards': ready}) + '</script>'
    markup, count = re.subn(r'(<script type="application/json" id="atlas-routes">).*?</script>', insert, markup, count=1, flags=re.S)
    if count != 1:
        raise ValueError('Missing atlas-routes in the homepage template')
    # The six hero links are parser-discoverable and display their final image from the start.
    def refresh_hero(match):
        record = previews['figures'].get(match[2])
        if not record:
            return match[0]
        tag = match[3]
        for key,value in [('src','card-previews/' + record[1]),('width',str(record[2])),
                          ('height',str(record[3])),('data-thumbnail',record[0])]:
            tag = re.sub(r'(\s' + key + r'=)"[^"]*"', lambda m: m[1] + '"' + html.escape(value, quote=True) + '"', tag)
        return match[1] + tag
    markup = re.sub(r'(<a class="sky-model" data-figure="([^"]+)"[^>]*><span[^>]*><span[^>]*>)(<img[^>]+>)',
                    refresh_hero, markup)
    for filename in ('atlas.css', 'atlas.js', 'atlas-start.js', 'sky.js'):
        version = hashlib.sha256((site / filename).read_bytes()).hexdigest()[:12]
        pattern = r'((?:src|href)="\./' + re.escape(filename) + r')(?:\?v=[^"]+)?"'
        markup = re.sub(pattern, lambda m: m[1] + '?v=' + version + '"', markup)
    page.write_text(markup)
    # Local file URLs cannot fetch JSON. A classic script also backs up failed HTTP requests.
    fallback = 'window.biofigureOffline = ' + compact({'catalog':catalog,'previews':previews}) + ';\n'
    (site / 'card-previews/offline.js').write_text(fallback)
