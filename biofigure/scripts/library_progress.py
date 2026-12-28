"""Apply user exclusions and case-level completion without changing scientific qualification."""
import json
from functools import lru_cache
from copy import deepcopy
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


@lru_cache(maxsize=1)
def _progress_records(raw):
    # Re-read the current bytes on every lookup, including after manual updates.
    return {r['id']:r for r in json.loads(raw).get('entries', [])}


def apply_library_progress(catalog, root=ROOT, unrendered_only=False):
    root = Path(root)
    def read(name):
        path = root / 'atlas' / name
        return json.loads(path.read_text()) if path.is_file() else {}
    policy = read('gallery-user-exclusions.json')
    overrides = read('reproduction-progress-overrides.json')
    denied = (set(policy.get('excluded_ids', [])) | set(overrides.get('excluded_ids', []))
              | set(overrides.get('excluded_retrieval_ids', [])))
    progress_file = root / 'atlas/reproduction-progress.json'
    progress = _progress_records(progress_file.read_bytes()) if progress_file.is_file() else {}
    cards = []
    for original in catalog['cards']:
        mid = original['method_id']
        if mid in denied or original.get('collection') in policy.get('excluded_collections', []):
            continue
        record = deepcopy(progress.get(mid, {}))
        if unrendered_only and record.get('status') != 'unrendered':
            continue
        card = dict(original)
        recovered_code = overrides.get('recovered_code_by_method', {}).get(mid, [])
        if recovered_code:
            recovered_paths = {r['path'] for r in recovered_code}
            card['code_files'] = recovered_code + [r for r in card.get('code_files', []) if (r if isinstance(r, str) else r.get('path')) not in recovered_paths]
        card['reproduction_progress'] = {
            'status': record.get('status', 'unresolved'),
            'status_label': record.get('status_label', '待核对；不能当作未复现'),
            'can_select_as_unreproduced': record.get('can_select_as_unreproduced', False),
            'completed_outputs': record.get('linked_outputs', []),
            'completed_sibling_methods': record.get('completed_sibling_methods', []),
            'scope_notes': record.get('reasons', []),
        }
        qualification = overrides.get('reference_qualification_by_method', {}).get(mid, {})
        for field in ('qualification_label', 'source_reproduction_status',
                      'source_reference_images', 'identity_warnings'):
            if field in qualification or field in record:
                card['reproduction_progress'][field] = qualification.get(field, record.get(field))
        if qualification:
            card['reproduction_progress']['reference_qualification'] = qualification
        cards.append(card)
    return dict(catalog, cards=cards)
