"""Look up observations for the exact gallery image inspected by the reviewer."""
import hashlib
import json
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INDEXES = (ROOT / 'benchmark/gallery-visual/cards.json',
           ROOT / 'benchmark/library/gallery-visual-local/cards.json')


@lru_cache(maxsize=4)
def _read(path, modification_ns, size):
    return json.loads(path.read_text(encoding='utf-8'))


def visual_study(ident, image_sha):
    indexes = []
    keys = [ident]
    for path in INDEXES:
        if not path.is_file():
            continue
        stat = path.stat()
        index = _read(path, stat.st_mtime_ns, stat.st_size)
        indexes.append((path.parent, index['cards']))
        keys.extend(index.get('aliases', {}).get(ident, []))
    for key in dict.fromkeys(keys):
        for directory, cards in indexes:
            card = cards.get(key)
            if card is None or image_sha not in card['image_hashes']:
                continue
            payload = json.dumps(card, ensure_ascii=False, sort_keys=True).encode('utf-8')
            return {'id': key, 'scope': 'visual-study', 'observation': card['observation'],
                    'measured': card['measured'], 'record_sha256': hashlib.sha256(payload).hexdigest(),
                    'reading': str(directory / card['reading']) + '#card-' + key}
    return None
