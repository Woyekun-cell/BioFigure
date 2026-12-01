"""Refresh the public atlas's early image links and standalone-file fallback."""
import hashlib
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
                      label.get('zh') or label.get('en') or row['id'], row.get('categories') or [], preview[0]])
    first = {row['id'] for row in rows[:12]} | set(catalog.get('featured', [])) | set(catalog.get('editorial', []))
    seed = {k: v for k, v in previews['figures'].items() if k in first}
    page = site / 'index.html'
    markup = page.read_text()
    # Strip stale inline data if an older publisher populated this slot.
    markup = re.sub(r'(<script type="application/json" id="atlas-data"[^>]*>).*?</script>',
                    lambda m: m[1] + '</script>', markup, count=1, flags=re.S)
    def insert(match):
        return match[1] + compact({'cards': ready, 'first': seed}) + '</script>'
    markup, count = re.subn(r'(<script type="application/json" id="atlas-routes">).*?</script>', insert, markup, count=1, flags=re.S)
    if count != 1:
        raise ValueError('Missing atlas-routes in the homepage template')
    for filename in ('atlas.css', 'atlas.js', 'atlas-start.js', 'sky.js'):
        version = hashlib.sha256((site / filename).read_bytes()).hexdigest()[:12]
        pattern = r'((?:src|href)="\./' + re.escape(filename) + r')(?:\?v=[^"]+)?"'
        markup = re.sub(pattern, lambda m: m[1] + '?v=' + version + '"', markup)
    page.write_text(markup)
    # Local file URLs cannot fetch JSON. A classic script also backs up failed HTTP requests.
    fallback = 'window.biofigureOffline = ' + compact({'catalog':catalog,'previews':previews}) + ';\n'
    (site / 'card-previews/offline.js').write_text(fallback)
