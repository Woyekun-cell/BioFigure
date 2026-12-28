#!/usr/bin/env python3
"""Measured, localized visual feedback; never a substitute for scientific/CP4 review.

Retired from the active workflow on 2026-10-25; functions remain only for historical
experiment scripts and evidence inspection. Use the frozen runtime for historical
workflow replay. The current CLI issues no new evidence.

Independent implementation of published reference-measurement and localized-review
ideas (FigMirror, arXiv:2608.28814). No upstream source code is copied.
"""
from __future__ import annotations

from collections import Counter
import hashlib
import json
import math
from pathlib import Path
import sys

from PIL import Image, ImageDraw

POLICY = 'adaptive-visual-feedback-v1'


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def binding(path):
    path = Path(path).resolve()
    return {'path': str(path), 'sha256': digest(path)}


def bound_file(record):
    if not isinstance(record, dict) or not isinstance(record.get('path'), str):
        raise ValueError('file binding requires path and sha256')
    path = Path(record['path']).expanduser()
    if not path.is_absolute() or not path.is_file():
        raise ValueError('file binding requires an existing absolute path')
    if record.get('sha256') != digest(path):
        raise ValueError('stale file hash: ' + str(path))
    return path


def valid_box(box):
    return (isinstance(box, list) and len(box) == 4
            and all(type(x) in (int, float) and math.isfinite(x) for x in box)
            and 0 <= box[0] < box[2] <= 1 and 0 <= box[1] < box[3] <= 1)


def finite_json(value):
    if isinstance(value, float):
        return math.isfinite(value)
    if isinstance(value, dict):
        return all(isinstance(k, str) and finite_json(v) for k, v in value.items())
    if isinstance(value, list):
        return all(finite_json(v) for v in value)
    return value is None or type(value) in (str, int, bool)


def validate_contract(contract):
    errors = []
    if not isinstance(contract, dict):
        return ['visual_feedback_contract must be a mapping']
    if contract.get('policy_id') != POLICY:
        errors.append('visual_feedback_contract policy_id invalid')
    cap = contract.get('max_revisions')
    if type(cap) is not int or not 0 <= cap <= 4:
        errors.append('max_revisions must be an integer from 0 to 4; default is 2')
    try:
        bound_file(contract.get('reference'))
    except (OSError, ValueError) as exc:
        errors.append(str(exc))
    inventory = contract.get('signature_inventory')
    if (not isinstance(inventory, dict) or not str(inventory.get('chart_type', '')).strip()
            or not isinstance(inventory.get('motifs'), list) or not inventory['motifs']
            or any(not isinstance(v, str) or not v.strip() for v in inventory['motifs'])):
        errors.append('signature_inventory requires chart_type and observed motifs')
    measurements = contract.get('measurements')
    if not isinstance(measurements, list) or not measurements:
        return errors + ['reference measurements/observations are required before code']
    ids = set()
    for item in measurements:
        if not isinstance(item, dict) or not isinstance(item.get('id'), str) or not item['id'].strip():
            errors.append('measurement requires an id'); continue
        if item['id'] in ids:
            errors.append('duplicate measurement id')
        ids.add(item['id'])
        if not valid_box(item.get('bbox')):
            errors.append('measurement bbox must be finite normalized x0,y0,x1,y1')
        if item.get('method') not in ('reference-observation', 'image-region', 'native-metrics'):
            errors.append('measurement method must identify observation, pixels or native objects')
        if not isinstance(item.get('observation'), str) or not item['observation'].strip():
            errors.append('measurement requires a concrete observation and adaptation basis')
        if item.get('method') != 'reference-observation':
            try:
                bound_file(item.get('evidence'))
            except (OSError, ValueError) as exc:
                errors.append('measurement evidence: ' + str(exc))
    return errors


def measure_regions(image_path, regions):
    """Measure observer-selected regions. This does not discover semantic objects."""
    image_path = Path(image_path)
    with Image.open(image_path) as raw:
        rgba = raw.convert('RGBA')
        image = Image.alpha_composite(Image.new('RGBA', rgba.size, 'white'), rgba).convert('RGB')
    result = {'source': binding(image_path), 'size_px': list(image.size),
              'boundary': 'Observer-selected regions; no font/line-width inference or visual PASS.', 'regions': []}
    for item in regions:
        if not isinstance(item, dict) or not valid_box(item.get('bbox')):
            raise ValueError('region requires a finite normalized bbox')
        if item.get('method') not in {'flat-color', 'geometry'}:
            raise ValueError('supported region methods are flat-color and geometry')
        x0, y0, x1, y1 = item['bbox']; w, h = image.size
        box = (int(x0*w), int(y0*h), min(w, math.ceil(x1*w)), min(h, math.ceil(y1*h)))
        if box[2] <= box[0] or box[3] <= box[1]:
            raise ValueError('region is empty at image resolution')
        row = {'id': item.get('id'), 'bbox': item['bbox'], 'method': item['method'],
               'width_px': box[2]-box[0], 'height_px': box[3]-box[1],
               'width_fraction': x1-x0, 'height_fraction': y1-y0}
        if item['method'] == 'flat-color':
            crop = image.crop(box); crop.thumbnail((256, 256))
            pixels = list(crop.get_flattened_data())
            foreground = [p for p in pixels if min(p) < 245 and max(p)-min(p) > 12]
            color, count = Counter(foreground).most_common(1)[0] if foreground else (None, 0)
            coverage = len(foreground)/len(pixels)
            confidence = min(coverage, count/max(1, len(foreground)))
            row.update(sample_count=len(pixels), foreground_fraction=coverage,
                       confidence=confidence, color_hex=('#%02X%02X%02X' % color) if color and confidence >= .2 else None,
                       reliability='flat chromatic fills only; anti-aliasing and thin marks may invalidate the estimate')
        result['regions'].append(row)
    return result


def compose_review(reference, draft, output, defects=()):
    """Write audit-only images; never paint annotations onto deliverable figures."""
    output = Path(output); output.mkdir(parents=True, exist_ok=True)
    with Image.open(reference) as im:
        ref = im.convert('RGB')
    with Image.open(draft) as im:
        current = im.convert('RGB')
    near = current.copy(); pen = ImageDraw.Draw(near)
    for i, item in enumerate(defects, 1):
        if not valid_box(item.get('bbox')):
            raise ValueError('defect bbox must be normalized and within the draft')
        x0, y0, x1, y1 = item['bbox']
        box = (round(x0*near.width), round(y0*near.height),
               min(near.width-1, round(x1*near.width)), min(near.height-1, round(y1*near.height)))
        pen.rectangle(box, outline='#C83838', width=max(2, near.width//500))
        pen.text((box[0]+3, box[1]+3), str(i), fill='#C83838')
    near.save(output/'annotated.png')
    views = []
    for im in (ref, current):
        resized = im.copy(); resized.thumbnail((1200, 900)); views.append(resized)
    canvas = Image.new('RGB', (sum(im.width for im in views)+24, max(im.height for im in views)), 'white')
    canvas.paste(views[0], (0, 0)); canvas.paste(views[1], (views[0].width+24, 0))
    canvas.save(output/'comparison.png')
    metadata = {'reference': binding(reference), 'draft': binding(draft),
                'comparison': binding(output/'comparison.png'), 'annotated': binding(output/'annotated.png'),
                'defects': list(defects), 'boundary': 'Review aids only; inspect original full-resolution images as well.'}
    (output/'view.json').write_text(json.dumps(metadata, indent=2, ensure_ascii=False))
    return metadata


def evaluate_review(review, previous=None, *, _depth=0):
    errors, regressions = [], []
    if _depth > 4:
        return {'status': 'INVALID', 'action': 'stop', 'errors': ['revision chain exceeds the maximum budget']}
    if not isinstance(review, dict):
        return {'status': 'INVALID', 'action': 'stop', 'errors': ['review must be a mapping']}
    contract = review.get('contract'); errors.extend(validate_contract(contract))
    iteration = review.get('iteration')
    if type(iteration) is not int or iteration < 0:
        errors.append('iteration must be a nonnegative integer')
    fingerprint = review.get('input_fingerprint')
    if not isinstance(fingerprint, str) or len(fingerprint) != 64 or any(c not in '0123456789abcdef' for c in fingerprint):
        errors.append('input_fingerprint must bind frozen scientific inputs')
    metrics = {}
    for key in ('draft', 'metrics'):
        try:
            path = bound_file(review.get(key))
            if key == 'metrics':
                metrics = json.loads(path.read_text())
                if not isinstance(metrics, dict) or not finite_json(metrics):
                    errors.append('metrics must be finite JSON objects')
                    metrics = {}
                else:
                    metric_artifact = bound_file(metrics.get('artifact'))
                    if metric_artifact.resolve() != bound_file(review.get('draft')).resolve():
                        errors.append('metrics artifact differs from the current draft')
        except (OSError, ValueError) as exc:
            errors.append(key + ': ' + str(exc))
    observer = review.get('reviewer', {})
    if (not isinstance(observer, dict) or observer.get('type') not in ('human', 'model')
            or not isinstance(observer.get('id'), str) or not observer['id'].strip()
            or observer.get('artifact_opened') is not True
            or not str(observer.get('observation', '')).strip()):
        errors.append('actual human/model observation is required; automatic measurements do not accept a figure')
    science = review.get('scientific', {})
    if (not isinstance(science, dict) or science.get('status') not in ('PASS', 'FAIL', 'NOT_ASSESSED')
            or not str(science.get('evidence', '')).strip()):
        errors.append('separate scientific review with evidence is required')
    defects = review.get('defects')
    if not isinstance(defects, list):
        errors.append('defects must be a list'); defects = []
    defect_ids = set()
    for item in defects:
        if (not isinstance(item, dict) or not valid_box(item.get('bbox'))
                or item.get('severity') not in ('hard', 'major', 'minor')
                or any(not isinstance(item.get(k), str) or not item[k].strip() for k in ('id', 'issue', 'fix'))):
            errors.append('each defect requires id, normalized box, severity, visible issue and concrete fix')
        elif item['id'] in defect_ids:
            errors.append('duplicate defect id')
        else:
            defect_ids.add(item['id'])
    verdict = review.get('verdict')
    if verdict not in ('PASS', 'REVISE', 'FAIL') or (verdict == 'PASS' and defects) or (verdict == 'REVISE' and not defects):
        errors.append('visual verdict and unresolved defects must agree')
    preserve = {}
    if previous is None:
        if iteration != 0:
            errors.append('iteration above zero requires a previous REVISE receipt')
    elif not isinstance(previous, dict) or previous.get('policy_id') != POLICY:
        errors.append('previous receipt must use the current policy')
    else:
        prior = evaluate_review(previous.get('review'), previous.get('previous'), _depth=_depth+1)
        if prior != previous or prior.get('status') != 'REVISE':
            errors.append('previous receipt must be a current, valid REVISE receipt')
        else:
            if iteration != prior['iteration']+1:
                errors.append('revision must follow the prior iteration without skipping')
            draft = review.get('draft')
            if isinstance(draft, dict) and draft.get('sha256') == prior['draft']['sha256']:
                errors.append('unchanged draft cannot count as a repair')
            if fingerprint != prior['input_fingerprint'] or contract != prior['contract']:
                errors.append('scientific inputs/reference contract changed; start a new workflow')
            preserve = dict(prior['preserve'])
    for name, anchor in preserve.items():
        observed = metrics.get(name)
        expected = anchor['value']; tol = anchor.get('tolerance', 0)
        equal = (type(observed) in (int, float) and type(expected) in (int, float)
                 and abs(observed-expected) <= tol) if type(expected) in (int, float) else observed == expected
        if name not in metrics or not equal:
            regressions.append('preserved metric changed or missing: ' + name)
    requested = review.get('preserve')
    if not isinstance(requested, list):
        errors.append('preserve must list accepted metrics'); requested = []
    for item in requested:
        if not isinstance(item, dict):
            errors.append('preserve entry must be a mapping'); continue
        name = item.get('metric'); tol = item.get('tolerance', 0)
        if (not isinstance(name, str) or name not in metrics or not str(item.get('reason', '')).strip()
                or type(tol) not in (int, float) or not math.isfinite(tol) or tol < 0):
            errors.append('preserve requires an observed metric, finite tolerance and reason'); continue
        if name not in preserve:
            preserve[name] = {'value': metrics[name], 'tolerance': tol, 'reason': item['reason']}
    if not preserve:
        errors.append('at least one actually checked property must be preserved')
    if type(iteration) is int and isinstance(contract, dict) and type(contract.get('max_revisions')) is int and iteration > contract['max_revisions']:
        errors.append('revision budget exceeded')
    if errors:
        status, action = 'INVALID', 'stop'
    elif science['status'] != 'PASS' or verdict == 'FAIL':
        status, action = 'FAIL', 'stop'
    elif defects or regressions:
        status, action = ('REVISE_EXHAUSTED', 'stop') if iteration >= contract['max_revisions'] else ('REVISE', 'revise')
    else:
        status, action = 'PASS', 'accept'
    return {'policy_id': POLICY, 'status': status, 'action': action, 'iteration': iteration,
            'input_fingerprint': fingerprint, 'reference': (contract or {}).get('reference') if isinstance(contract, dict) else None,
            'draft': review.get('draft'), 'metrics': review.get('metrics'), 'contract': contract,
            'preserve': preserve, 'regressions': regressions, 'errors': errors,
            'review': review, 'previous': previous,
            'boundary': 'Workflow consistency and reviewer judgment; not independent scientific proof or anti-forgery security.'}


def validate_final_feedback(evidence, artifact, contract):
    """Recompute a current receipt before allowing existing CP4/critic gates onward."""
    errors = validate_contract(contract)
    try:
        path = bound_file(evidence)
        receipt = json.loads(path.read_text())
        fresh = evaluate_review(receipt.get('review'), receipt.get('previous'))
        if fresh != receipt:
            errors.append('visual feedback receipt differs from current evidence')
        if fresh.get('status') != 'PASS':
            errors.append('visual feedback has unresolved defects/regressions or scientific failures')
        if fresh.get('contract') != contract:
            errors.append('visual feedback contract differs from Design Spec')
        inspected = bound_file(fresh.get('draft'))
        if inspected.resolve() != Path(artifact).resolve() or digest(inspected) != digest(artifact):
            errors.append('visual feedback belongs to a different final artifact')
    except (OSError, ValueError, TypeError, AttributeError) as exc:
        errors.append('visual feedback: ' + str(exc))
    return errors


def main():
    print('Adaptive visual feedback is retired. Use normal prepare/CP2 and actual-artifact review. '
          'Audit historical evidence with its frozen runtime; this CLI cannot issue new receipts.', file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main())
