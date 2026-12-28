"""Read current, local-only finished figures. Never scan project output folders."""
import hashlib
import json
from pathlib import Path
import re

from gallery_handoff import is_script, material_status


PROJECT = Path(__file__).resolve().parents[2]
CATALOG = PROJECT / 'docs/reproductions/catalog.json'
ACCEPTED = {'completed-example', 'completed-reproduction', 'scoped-fixed-reproduced'}
EMBEDDED = {'inline-fixed-seed-simulation', 'in-script-simulation'}


def _relative(value):
    if not isinstance(value, str) or not value:
        raise ValueError('Missing local gallery path')
    parts = (PROJECT / value).parts
    prefix = len(PROJECT.parts)
    if parts[:prefix] != PROJECT.parts or any(p.startswith('.') for p in parts[prefix:]):
        raise ValueError('Local gallery path outside project')
    return '/'.join(parts[prefix:])


def _path(value):
    return PROJECT / _relative(value)


def _file(path):
    resolved = path.resolve()
    _relative(str(resolved))  # Some registered links resolve to a shared file inside the project.
    if not resolved.is_file():
        raise ValueError('Missing registered local gallery file')
    return resolved


def _index(name):
    path = PROJECT / name
    return json.loads(_file(path).read_bytes()) if path.is_file() else {}


def _slug(ident):
    return hashlib.sha256(ident.encode()).hexdigest()[:20]


def _row(entry, label, panels):
    ident = entry['id']
    image = _file(_path(entry['image']))
    # Older records may bind an archived pre-revision image or PDF instead.
    digest = entry.get('image_sha256')
    if not digest and (not entry.get('primary_artifact') or _path(entry['primary_artifact']) == image):
        digest = entry.get('primary_artifact_sha256')
    title = entry['title']
    chart = label.get('chart') or {'zh': title, 'en': ''}
    types = entry.get('types', [])
    families = label.get('family_ids') or types
    family = entry.get('primary_family') or next(iter(families), 'other')
    tags = [s for t in label.get('tags', []) for s in (t.values() if isinstance(t, dict) else [t])]
    keywords = list(dict.fromkeys(s for s in [*types, *tags] if isinstance(s, str) and s))
    simulated = bool(entry.get('simulation_disclosed') or entry.get('uses_simulated_data')
                     or entry.get('input_kind') in EMBEDDED
                     or re.search(r'simulat|synthetic|模拟|_sim_', title + ' ' + str(entry.get('data_origin', '')), re.I))
    resources = {}
    for role, field in [('code', 'scripts'), ('data', 'inputs')]:
        resources[role] = [{'url': _relative(p)}
                           for p in dict.fromkeys(entry.get(field, []))]
    return dict(id=ident, chart=chart, title=label.get('title') or chart,
                intro={'zh': title, 'en': ''}, category=family, categories=families, keywords=keywords,
                packages=label.get('key_packages', []), simulated=simulated,
                resources=resources, data_in_code=entry.get('input_kind') in EMBEDDED,
                _completed=True, _image=image, _image_sha256=digest,
                # Whole figures and their public panel crops have different scopes.
                _aliases=[ident, _slug(ident)],
                _panel_ids=[_slug(ident + '::panel-' + p['panel']) for p in panels])


def completed_rows():
    """Only the active main cards. User variants and learning records are not extra figures."""
    if not CATALOG.is_file():
        return []
    raw = _file(CATALOG).read_bytes()
    edition = hashlib.sha256(raw).hexdigest()
    focused = json.loads(raw)['focused']
    labels = _index('tools/reproduction_labels.json').get('entries', {})
    panels = _index('results/reproductions/gallery-panel-splits/github-panels.json').get('sources', {})
    policy = _index('biofigure/atlas/gallery-user-exclusions.json')
    overrides = _index('biofigure/atlas/reproduction-progress-overrides.json')
    blocked = set(policy.get('excluded_ids', [])) | set(overrides.get('excluded_ids', []))
    blocked.update(overrides.get('excluded_retrieval_ids', []))
    blocked_paths = {PROJECT / path for path in overrides.get('excluded_artifact_paths', [])}
    blocked_hashes = frozenset(overrides.get('excluded_artifact_sha256', []))
    seen, rows = set(), []
    for entry in focused:
        ident = entry['id']
        if not isinstance(ident, str) or not ident.strip() or ident in seen:
            raise ValueError('Invalid or duplicate completed gallery ID')
        seen.add(ident)
        ids = {ident, *entry.get('alias_ids', []), *entry.get('method_ids', [])}
        if (entry.get('status') not in ACCEPTED or ids & blocked or entry.get('unfinished')
                or entry.get('hide_in_focus_default') or entry.get('collection') in policy.get('excluded_collections', [])):
            continue
        try:
            row = _row(entry, labels.get(ident, {}), panels.get(ident, {}).get('panels', []))
        except (KeyError, OSError, RuntimeError, ValueError):
            continue  # A moved or incomplete local archive must not prevent public searches.
        if row['_image'] in blocked_paths or row['_image_sha256'] in blocked_hashes:
            continue
        row['_excluded_hashes'] = blocked_hashes
        row['_edition'] = edition
        rows.append(row)
    return rows


def _asset(path):
    resolved = _file(path)
    digest = hashlib.sha256()
    with resolved.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    return {'path': str(resolved), 'sha256': digest.hexdigest()}


def _selection(row):
    figure = _asset(row['_image'])
    if (figure['sha256'] in row['_excluded_hashes']
            or row['_image_sha256'] and row['_image_sha256'] != figure['sha256']):
        raise ValueError('Excluded or changed local gallery figure')
    selected = {'gallery_id': row['id'], 'catalog': {'path': str(CATALOG), 'sha256': row['_edition']},
                'figure': figure, 'available': {}}
    for role in ('code', 'data'):
        records = row['resources'][role]
        selected['available'][role] = len(records)
        selected[role] = [_asset(_path(record['url'])) for record in records]
    if row['data_in_code']:
        selected['data_in_code'] = True
    return selected


def _binding(selection):
    return hashlib.sha256(json.dumps(selection, sort_keys=True, separators=(',', ':')).encode()).hexdigest()


def completed_card(row, preview_path):
    """Resolve and hash paired resources only after choosing one local figure."""
    if Path(preview_path) != row['_image']:
        raise ValueError('Wrong local gallery preview')
    selection = _selection(row)
    resources = {role: [a['path'] for a in selection[role]] for role in ('code', 'data')}
    card = dict(resources=resources, local_scripts=[p for p in resources['code'] if is_script(p)],
                data_in_code=row['data_in_code'], completed_catalog=str(CATALOG),
                completed_binding=_binding(selection))
    card['material_status'] = material_status(card)
    return card


def completed_selection(request):
    """Re-derive paths from the local register. Never open request-provided files."""
    options = request.get('gallery_handoff')
    if not isinstance(options, dict) or options.get('catalog') != str(CATALOG):
        raise ValueError('Expected the active local completed gallery catalogue')
    ident = request.get('gallery_reference_id')
    row = next((r for r in completed_rows() if r['id'] == ident), None)
    if not row or options.get('figure') != str(row['_image']):
        raise ValueError('Unknown local gallery ID or unregistered figure')
    selected = _selection(row)
    if _binding(selected) != options.get('completed_binding'):
        raise ValueError('Changed local gallery catalogue, figure, code or data. Reselect the same ID.')
    for role in ('code', 'data'):
        if options.get(role) != [a['path'] for a in selected[role]]:
            raise ValueError(f'Unregistered or missing local gallery {role}')
    return selected
