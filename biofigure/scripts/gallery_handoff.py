"""Carry an explicitly selected Gallery card into preparation and CP2."""
import csv
import hashlib
import json
import shutil
import tempfile
from pathlib import Path


SCRIPT_EXTENSIONS = {'.r', '.py', '.rmd', '.qmd', '.ipynb', '.jl', '.m', '.sh'}


def is_script(path):
    return Path(path).suffix.lower() in SCRIPT_EXTENSIONS


def handoff_fields(result):
    card = result['results'][0]
    if card['personal']:
        raise ValueError('Personal image only: supply the associated script and inputs separately')
    local = {role: [p for p in paths if Path(p).is_absolute()]
             for role, paths in card['resources'].items()}
    return {'gallery_reference_id': card['gallery_id'], 'gallery_handoff': {
        'catalog': str(Path(result['gallery_directory']) / 'gallery.json'),
        'figure': card['preview'], **local}}


def stage_reference(fields, destination):
    """Prepare an editable working copy without executing downloaded code."""
    selection = resolve(fields)
    scripts = [entry for entry in selection['code'] if is_script(entry['path'])]
    if not scripts:
        raise ValueError('No local drawing script. Check the card resources or retry online. Do not redraw from the thumbnail.')
    if not selection['data'] and not selection.get('data_in_code'):
        raise ValueError('No paired plotting data. Retrieve the registered inputs or verify embedded data first.')
    if destination.exists():
        raise ValueError('Choose a new directory for the reference copy')
    destination.parent.mkdir(parents=True, exist_ok=True)
    columns = {}
    with tempfile.TemporaryDirectory(dir=destination.parent) as scratch:
        folder = Path(scratch) / 'reference'
        folder.mkdir()
        for entry in scripts + selection['data']:
            source = Path(entry['path'])
            target = folder / source.name
            if target.exists():
                raise ValueError(f'Duplicate resource name: {target.name}. Inspect the handoff paths separately.')
            shutil.copyfile(source, target)
            if _bound(str(target.resolve()))['sha256'] != entry['sha256']:
                raise ValueError(f'Resource changed during copy: {source.name}')
            if target.suffix.lower() in ('.csv', '.tsv'):
                with target.open(encoding='utf-8-sig', errors='replace', newline='') as stream:
                    delimiter = ',' if target.suffix.lower() == '.csv' else '\t'
                    columns[target.name] = next(csv.reader(stream, delimiter=delimiter), [])
        folder.rename(destination)
    return {'directory': str(destination.resolve()), 'scripts': [Path(s['path']).name for s in scripts],
            'example_headers': columns, 'next_action': 'Read the plotting code and verify input keys, units and layers. Map new data to the original schema first.'}


def _bound(value):
    if not isinstance(value, str) or not Path(value).is_absolute():
        raise ValueError('gallery_handoff material must use an absolute local path')
    path = Path(value).resolve(strict=True)
    if not path.is_file():
        raise ValueError(f'gallery_handoff material is not a file: {path}')
    with path.open('rb') as stream:
        return {'path': str(path), 'sha256': hashlib.file_digest(stream, 'sha256').hexdigest()}


def project_resources(folder, ident):
    """Recover checksum-bound materials for the project's own generated gallery."""
    project = Path(__file__).resolve().parents[2]
    official = project / 'public-gallery'
    manifest = official / 'resource-bindings.json'
    if folder.resolve() != (official / 'dist').resolve() or not manifest.is_file():
        return {}
    entry = json.loads(manifest.read_bytes()).get('figures', {}).get(ident, {})
    recovered = {}
    for role in ('code', 'data'):
        recovered[role] = []
        for record in entry.get(role, []):
            path = (project / record['path']).resolve()
            if path.is_relative_to(project) and path.is_file():
                asset = _bound(str(path))
                if asset['sha256'] != record['sha256']:
                    raise ValueError(f'Gallery resource checksum mismatch: {ident} {role} {path.name}')
                recovered[role].append(asset)
    return recovered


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
    archive = project_resources(folder, ident)
    found = {}
    for role in ('code', 'data'):
        paths = options.get(role, [])
        if not isinstance(paths, list):
            raise ValueError(f'gallery_handoff.{role} must be a list of local paths')
        records = [*resources.get(role, []), *archive.get(role, [])]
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
    from gallery_visual_learning import visual_study
    selection = {'gallery_id': ident, 'catalog': catalog, 'figure': figure, **found,
                 'available': {role: max(len(resources.get(role, [])), len(archive.get(role, [])))
                               for role in ('code', 'data')}}
    if row.get('data_in_code'):
        selection['data_in_code'] = True
    study = visual_study(ident, figure['sha256'])
    if study:
        selection['visual_study'] = study
    return selection


def contains_line(path, line):
    with Path(path).open(encoding='utf-8-sig', errors='replace') as source:
        return any(row.strip() == line for row in source)


def validate(selection, spec):
    reference = spec.get('reference_evidence', {})
    review = reference.get('gallery_review')
    if selection is None:
        return ['gallery_review requires a prepared Gallery selection'] if review is not None else []
    if not isinstance(review, dict) or review.get('gallery_id') != selection['gallery_id']:
        return ['CP2 gallery_review must match the selected gallery_reference_id']
    errors = []
    study = selection.get('visual_study')
    if study and review.get('visual_study_sha256') != study['record_sha256']:
        errors.append('gallery_review.visual_study_sha256 must match the prepared visual study')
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
    scripts = [entry for entry in selection['code'] if is_script(entry['path'])]
    if decision in ('reuse', 'adapt'):
        if not scripts:
            errors.append('gallery_review reuse or adapt requires matching plotting code, not a ZIP or notes')
        else:
            line = review.get('source_line')
            if not isinstance(line, str) or len(line.strip()) < 4 or line.lstrip().startswith(('#', '//')):
                errors.append('gallery_review.source_line requires a plotting line copied from the original script')
            elif not any(contains_line(entry['path'], line.strip()) for entry in scripts):
                errors.append('gallery_review.source_line does not match the selected plotting script')
        mapping = review.get('field_mapping')
        if decision == 'adapt' and (not isinstance(mapping, str) or not mapping.strip()):
            errors.append('gallery_review.field_mapping must describe new columns -> original fields and keys')
    if decision == 'independent' and (scripts or selection['available']['code']):
        reason = review.get('independent_reason')
        if not isinstance(reason, str) or not reason.strip():
            errors.append('gallery_review.independent_reason must explain why the original script cannot be adapted or cite the user request')
    for role in ('code', 'data'):
        if selection['available'][role] and not selection[role]:
            value = review.get(f'{role}_unavailable_reason')
            if not isinstance(value, str) or not value.strip():
                errors.append(f'gallery_review.{role}_unavailable_reason is required when no registered {role} was available locally')
    return errors

def validate_visual_comparison(request, comparison):
    """Check the identity of the inspected reference. Its visual judgment belongs to the reviewer."""
    if not isinstance(comparison, dict):
        return ['gallery_visual_comparison required for visual PASS with a selected Gallery card']
    try:
        figure = _bound(request['gallery_handoff']['figure'])
    except (KeyError, TypeError, ValueError, OSError) as exc:
        return [f'gallery_visual_comparison reference unavailable: {exc}']
    errors = []
    if comparison.get('reference_sha256') != figure['sha256']:
        errors.append('gallery_visual_comparison must use the selected reference image')
    if comparison.get('verdict') != 'meets-reference':
        errors.append('gallery_visual_comparison requires revision before visual PASS')
    for field in ('reference_observation', 'output_observation'):
        value = comparison.get(field)
        if not isinstance(value, str) or value.strip().casefold().strip('.。') in {
                '', 'ok', 'pass', 'n/a', 'none', '通过', '已检查', '一致', '符合'}:
            errors.append(f'gallery_visual_comparison.{field} requires a visible design observation')
    if comparison.get('reference_observation') == comparison.get('output_observation'):
        errors.append('gallery_visual_comparison must describe each image individually')
    return errors
