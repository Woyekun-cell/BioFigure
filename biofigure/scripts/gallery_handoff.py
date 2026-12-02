"""Carry an explicitly selected Gallery card into preparation and CP2."""
import hashlib
import json
from pathlib import Path


def _bound(value):
    if not isinstance(value, str) or not Path(value).is_absolute():
        raise ValueError('gallery_handoff material must use an absolute local path')
    path = Path(value).resolve(strict=True)
    if not path.is_file():
        raise ValueError(f'gallery_handoff material is not a file: {path}')
    checksum = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            checksum.update(block)
    return {'path': str(path), 'sha256': checksum.hexdigest()}


def resolve(request):
    """Read the selected card and validate the supplied local copies against it."""
    ident = request.get('gallery_reference_id')
    options = request.get('gallery_handoff')
    if ident is None and options is None:
        return None
    if not isinstance(ident, str) or not ident.strip() or not isinstance(options, dict):
        raise ValueError('gallery_reference_id requires gallery_handoff with the selected catalog and resources')
    catalog = _bound(options.get('catalog'))
    folder = Path(catalog['path']).parent
    rows = json.loads(Path(catalog['path']).read_bytes()).get('figures', [])
    matches = [row for row in rows if row.get('id') == ident]
    if len(matches) != 1:
        raise ValueError('gallery_reference_id must identify exactly one card in the selected catalog')
    row = matches[0]
    choices = [row[key] for key in ('image', 'thumbnail') if isinstance(row.get(key), str)]
    figure = _bound(options.get('figure'))
    if not any(Path(name).name == Path(options['figure']).name and
               not Path(name).is_absolute() and (folder / name).resolve() == Path(figure['path'])
               and Path(figure['path']).is_relative_to(folder) for name in choices):
        raise ValueError('gallery_handoff.figure must resolve to the selected card image in this catalog')
    resources = row.get('resources', {})
    found = {}
    for role in ('code', 'data'):
        paths = options.get(role, [])
        if not isinstance(paths, list):
            raise ValueError(f'gallery_handoff.{role} must be a list of local paths')
        records = resources.get(role, [])
        resolved = []
        for path in paths:
            asset = _bound(path)
            if not any(record.get('sha256') == asset['sha256'] or
                       (not record.get('sha256') and record.get('url') and
                        (folder / record['url']).resolve() == Path(asset['path']) and
                        Path(asset['path']).is_relative_to(folder))
                       for record in records):
                raise ValueError(f'gallery_handoff.{role} is not registered for card {ident}: {path}')
            if asset not in resolved:
                resolved.append(asset)
        found[role] = resolved
    return {'gallery_id': ident, 'catalog': catalog, 'figure': figure, **found,
            'available': {role: len(resources.get(role, [])) for role in ('code', 'data')}}


def validate(selection, spec):
    reference = spec.get('reference_evidence', {})
    review = reference.get('gallery_review')
    if selection is None:
        return ['gallery_review requires a prepared Gallery selection'] if review is not None else []
    if not isinstance(review, dict) or review.get('gallery_id') != selection['gallery_id']:
        return ['CP2 gallery_review must match the selected gallery_reference_id']
    errors = []
    decision = review.get('decision')
    if decision not in ('reuse', 'adapt', 'independent'):
        errors.append('gallery_review.decision must be reuse, adapt, or independent')
    if review.get('figure_opened') is not True:
        errors.append('gallery_review.figure_opened must record actual source inspection')
    for key in ('code_observation', 'data_compatibility', 'design_reason'):
        value = review.get(key)
        if not isinstance(value, str) or value.strip().casefold().strip('.。') in (
                '', 'ok', 'pass', 'n/a', 'none', '已检查', '通过', '无'):
            errors.append(f'gallery_review.{key} requires a concrete observation or decision')
    if decision in ('reuse', 'adapt') and not selection['code']:
        errors.append('gallery_review reuse or adapt requires matching plotting code')
    for role in ('code', 'data'):
        if selection['available'][role] and not selection[role]:
            value = review.get(f'{role}_unavailable_reason')
            if not isinstance(value, str) or not value.strip():
                errors.append(f'gallery_review.{role}_unavailable_reason is required when no registered {role} was available locally')
    return errors
