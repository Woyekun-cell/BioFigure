"""Carry an explicitly selected Gallery card into preparation and CP2."""
import csv
import hashlib
import json
import shutil
import tempfile
from pathlib import Path


SCRIPT_EXTENSIONS = {'.r', '.py', '.rmd', '.qmd', '.ipynb', '.jl', '.m', '.sh'}
REUSE_ACTION = ('Use the selected figure, script and example inputs. Verify keys and units, map user data to '
                'the original schema and reuse the plotting layers. Skip paper lookup and reselection.')


def is_script(path):
    return Path(path).suffix.lower() in SCRIPT_EXTENSIONS


def material_status(card):
    """Describe availability only. Actual reuse still requires resolve and CP2."""
    if card.get('resource_errors'):
        return 'incomplete'
    if card.get('local_scripts'):
        if any(Path(p).is_absolute() for p in card['resources']['data']):
            return 'paired'
        if card.get('data_in_code'):
            return 'embedded'
        if card['resources']['data']:
            return 'external_inputs'
    if 'editable' in card:
        return 'editable' if card['editable'] else 'incomplete'
    return 'incomplete' if any(card['resources'].values()) else 'preview_only'


def handoff_fields(result):
    card = result['results'][0]
    if card['personal']:
        raise ValueError('Personal image only: supply the associated script and inputs separately')
    local = {role: [p for p in paths if Path(p).is_absolute()]
             for role, paths in card['resources'].items()}
    status = material_status(card)
    info = {'catalog': str(Path(result['gallery_directory']) / 'gallery.json'),
            'figure': card['preview'], 'status': status, **local}
    if card.get("completed_binding"):
        info.update(catalog=card["completed_catalog"],completed_binding=card["completed_binding"])
    if status == 'external_inputs':
        info['external_inputs'] = card['resources']['data']
    if card.get('editable'):
        info['editable'] = card['editable']
    return {'gallery_reference_id': card['gallery_id'], 'gallery_handoff': info}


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
    copied = {}
    card_root = None
    ident = selection.get('gallery_id', '')
    if fields.get('gallery_handoff',{}).get('completed_binding'):
        from gallery_completed import PROJECT
        # Keep original relative paths. Different inputs often share a basename.
        card_root = PROJECT.resolve()
        scripts = selection['code']
    elif ident.startswith('BENCH-protein-'):
        from protein_design import directory_for
        local = directory_for(ident)
        if local and Path(selection['catalog']['path']).resolve() == local / 'gallery.json':
            card_root = (local / ident).resolve()
            if card_root.parent != local:
                raise ValueError('Invalid local card root')
            scripts = selection['code']
    with tempfile.TemporaryDirectory(dir=destination.parent) as scratch:
        folder = Path(scratch) / 'reference'
        folder.mkdir()
        for entry in scripts + selection['data']:
            source = Path(entry['path'])
            if card_root:
                relative = source.resolve().relative_to(card_root)
            else:
                relative = Path(entry.get('name', source.name))
                if relative.name != str(relative):
                    raise ValueError('Unsafe resource name')
            target = folder / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            key = relative.as_posix()
            # The published copy and project archive can name the same file.
            if copied.get(key) == entry['sha256']:
                continue
            if target.exists():
                raise ValueError(f'Duplicate resource name: {key}. Inspect the handoff paths separately.')
            shutil.copyfile(source, target)
            if _bound(str(target.resolve()))['sha256'] != entry['sha256']:
                raise ValueError(f'Resource changed during copy: {source.name}')
            copied[key] = entry['sha256']
            if target.suffix.lower() in ('.csv', '.tsv'):
                with target.open(encoding='utf-8-sig', errors='replace', newline='') as stream:
                    delimiter = ',' if target.suffix.lower() == '.csv' else '\t'
                    columns[key] = next(csv.reader(stream, delimiter=delimiter), [])
        folder.rename(destination)
    return {'directory': str(destination.resolve()), 'scripts': [name for name in copied if is_script(name)],
            'example_headers': columns, 'next_action': REUSE_ACTION}


def _bound(value):
    if not isinstance(value, str) or not Path(value).is_absolute():
        raise ValueError('gallery_handoff material must use an absolute local path')
    path = Path(value).resolve(strict=True)
    if not path.is_file():
        raise ValueError(f'gallery_handoff material is not a file: {path}')
    digest = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    return {'path': str(path), 'sha256': digest.hexdigest()}


def project_resources(folder, ident, *, published=None):
    """The official cache can reuse only matching published files from this same card."""
    project = Path(__file__).resolve().parents[2]
    official = project / 'public-gallery'
    manifest = official / 'resource-bindings.json'
    if (published is None and folder.resolve() != (official / 'dist').resolve()) or not manifest.is_file():
        return {}
    entry = json.loads(manifest.read_bytes()).get('figures', {}).get(ident, {})
    recovered = {}
    for role in ('code', 'data'):
        recovered[role] = []
        if published is not None:
            allowed = {(r.get('sha256'), Path(r['url']).name) for r in published.get(role, [])
                       if isinstance(r, dict) and isinstance(r.get('url'), str) and r.get('sha256')}
        for record in entry.get(role, []):
            path = (project / record['path']).resolve()
            if published is not None and (record['sha256'], path.name) not in allowed:
                continue
            if path.is_relative_to(project) and path.is_file():
                asset = _bound(str(path))
                if asset['sha256'] != record['sha256']:
                    if published is not None:
                        continue  # An outdated mirror must not replace or block a current published file.
                    raise ValueError(f'Gallery resource checksum mismatch: {ident} {role} {path.name}')
                name = record.get('name', path.name)
                if name != path.name and published is None:
                    if Path(name).name != name or Path(name).suffix != path.suffix or name.startswith('.'):
                        raise ValueError(f'Invalid registered Gallery filename: {name}')
                    asset['name'] = name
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
    if options.get("completed_binding"):
        from gallery_completed import CATALOG, completed_selection
        if Path(options.get("catalog") or "").resolve()!=CATALOG.resolve():
            raise ValueError("Expected the registered local completed figure catalog")
        return completed_selection(request)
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
            for registered in archive.get(role, []):
                if registered['path'] == asset['path'] and registered['sha256'] == asset['sha256']:
                    asset = registered
                    break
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
