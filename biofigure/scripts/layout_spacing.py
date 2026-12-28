"""Final-size checks for gutters between visible panel and legend bounds."""
from itertools import combinations
import math


LIMITS = {'legend_gap_mm': 6, 'panel_gap_mm': 8, 'legend_canvas_fraction': .20, 'outer_margin_mm': 8}


def number(value):
    return type(value) in (float, int) and math.isfinite(value)


def validate_allowances(items):
    if not isinstance(items, list):
        return ['layout_spacing_allowances must be a list']
    seen = set()
    for item in items:
        if not isinstance(item, dict):
            return ['layout spacing allowance must name the objects and measured limit']
        metric, ids = item.get('metric'), item.get('objects')
        if (not isinstance(metric, str) or metric not in LIMITS or not isinstance(ids, list)
                or not all(isinstance(x, str) and x.strip() for x in ids)
                or len(set(ids)) != (1 if metric == 'legend_canvas_fraction' else 2)
                or len(ids) != len(set(ids)) or not number(item.get('limit'))
                or item['limit'] <= LIMITS[metric] or not isinstance(item.get('basis'), str)
                or not item['basis'].strip() or (metric == 'legend_canvas_fraction' and item['limit'] > 1)):
            return ['invalid layout spacing allowance: specify objects, physical limit and design basis']
        key = (metric, tuple(sorted(ids)))
        if key in seen:
            return ['duplicate layout spacing allowance']
        seen.add(key)
    return []


def gap(a, b):
    x = max(0, a[0] - b[2], b[0] - a[2])
    y = max(0, a[1] - b[3], b[1] - a[3])
    return math.hypot(x, y)


def legend_type_issues(obj, design):
    """Compare actual guide text against its own roles, including manual and shared keys."""
    font = design.get('font_contract', {})
    roles = font.get('size_roles_pt', {})
    if 'legend_title' not in roles:  # Archived designs did not distinguish titles.
        return []
    ident = obj.get('id', 'legend')
    failures = []
    for field, role in [('label_pt', 'legend_text'), ('title_pt', 'legend_title')]:
        actual, limit = obj.get(field), roles.get(role)
        if not number(actual) or actual < 0 or not number(limit):
            failures.append(f'{ident}: measure {field} at final size (0 if absent)')
        elif actual and (actual < font.get('minimum_final_text_pt', 5) - .01 or actual > limit + .01):
            failures.append(f'{ident}: {field} {actual:g} pt outside the approved {role} range')
    if obj.get('title_pt'):
        if not isinstance(obj.get('title_bold'), bool):
            failures.append(f'{ident}: record title_bold for the rendered legend')
        elif (obj['title_bold'] and not design.get('legend', {}).get('typography_basis')
              and 'source_typography_contract' not in design):
            failures.append(f'{ident}: use a regular legend title or document legend.typography_basis')
    return failures


def check(evidence, design, size, artifact):
    """Coordinates in mm from the top left, including each panel's own tick labels."""
    records = evidence.get('layout_objects')
    if not isinstance(records, list) or not records:
        return ['layout_objects missing: measure panels and legends on the current export'], []
    width, height = size.get('width_mm'), size.get('height_mm')
    if not all(number(n) and n > 0 for n in (width, height)):
        return ['invalid final physical dimensions for layout measurements'], []
    allowances = design.get('layout_spacing_allowances', [])
    failures = validate_allowances(allowances)
    if failures:
        return failures, []
    custom = {(a['metric'], tuple(sorted(a['objects']))): a['limit'] for a in allowances}
    panels, legends, annotations, owners, measured = {}, {}, {}, {}, []
    mask = None
    if artifact.suffix.lower() in {'.png', '.tif', '.tiff'}:
        from PIL import Image, ImageChops
        with Image.open(artifact) as image:
            rgba = image.convert('RGBA')
            rgb = Image.new('RGB', rgba.size, 'white')
            rgb.paste(rgba, mask=rgba.getchannel('A'))
            r, g, b = rgb.split()
            mask = ImageChops.darker(ImageChops.darker(r, g), b).point(lambda n: 255 if n < 248 else 0)
    for obj in records:
        if not isinstance(obj, dict):
            return ['invalid measured layout object'], []
        ident, role, box = obj.get('id'), obj.get('role'), obj.get('bbox_mm')
        if (not isinstance(ident, str) or not ident.strip() or ident in panels or ident in legends or ident in annotations
                or role not in ('panel', 'legend', 'annotation') or not isinstance(box, list)
                or len(box) != 4 or not all(number(n) for n in box)):
            return ['invalid layout id, role or bbox_mm [left,top,right,bottom]'], []
        l, t, r, b = box
        if not (0 <= l < r <= width and 0 <= t < b <= height):
            return [f'{ident}: measured bounds outside final canvas'], []
        if mask is not None:
            sx, sy = mask.width / width, mask.height / height
            rect = (math.floor(l*sx), math.floor(t*sy), math.ceil(r*sx), math.ceil(b*sy))
            ink = mask.crop(rect).getbbox()
            if not ink:
                return [f'{ident}: crop contains no visible content on current artifact'], []
            box = [(rect[i % 2] + ink[i]) / (sx if i % 2 == 0 else sy) for i in range(4)]
        if role == 'panel':
            panels[ident] = box
        elif role == 'annotation':
            annotations[ident] = box
        else:
            legends[ident] = box
            owners[ident] = obj.get('panels')
            failures.extend(legend_type_issues(obj, design))
    planned = design.get('output_size', {}).get('size_rationale', {}).get('panel_count')
    if not panels or (planned is not None and len(panels) != planned):
        failures.append('measured panel count differs from the layout plan or no panels measured')
    place = design.get('legend', {}).get('place')
    if place in {'outside_plot','outside_left','outside_right','outside_top','outside_bottom','shared_outside','inside_top'} and not legends:
        failures.append('planned legend missing from final layout measurements')
    if place in {'none', 'direct'} and legends:
        failures.append('unexpected legend in a direct-label or legend-free layout')

    def compare(metric, ids, value):
        limit = custom.get((metric, tuple(sorted(ids))), LIMITS[metric])
        measured.append({'metric': metric, 'objects': ids, 'value': round(value, 3), 'limit': limit})
        if value > limit + 1e-6:
            failures.append(f'{metric} {ids}: {value:.3f} exceeds {limit:g}')

    for ident, box in legends.items():
        owner = owners[ident]
        if not isinstance(owner, list) or not owner or any(not isinstance(x, str) or x not in panels for x in owner):
            failures.append(f'{ident}: name the associated panels')
            continue
        nearest = min(owner, key=lambda p: gap(panels[p], box))
        panel = panels[nearest]
        on_side = {'outside_left':box[2] <= panel[0], 'outside_right':panel[2] <= box[0],
                   'outside_top':box[3] <= panel[1], 'outside_bottom':panel[3] <= box[1]}
        if place in on_side and not on_side[place]:
            failures.append(f'{ident}: visible legend is not in planned position {place}')
        elif place in {'outside_plot','shared_outside'} and not any(on_side.values()):
            failures.append(f'{ident}: outside legend overlaps its associated panel')
        compare('legend_gap_mm', [nearest, ident], gap(panel, box))
        compare('legend_canvas_fraction', [ident], (box[2]-box[0])*(box[3]-box[1])/(width*height))
    visible = {**panels, **legends, **annotations}
    if visible:
        for side, distances in {
            'left': {i: b[0] for i, b in visible.items()},
            'top': {i: b[1] for i, b in visible.items()},
            'right': {i: width-b[2] for i, b in visible.items()},
            'bottom': {i: height-b[3] for i, b in visible.items()},
        }.items():
            nearest = min(distances, key=distances.get)
            compare('outer_margin_mm', [nearest, 'canvas.' + side], distances[nearest])
    # Connect neighboring panels by the shortest gaps. Non-neighbors in a row
    # and diagonals across a compact grid are not independent gutters.
    joined = {p: {p} for p in panels}
    distances = sorted((gap(panels[a], panels[b]), a, b) for a, b in combinations(panels, 2))
    for distance, a, b in distances:
        if b in joined[a]:
            continue
        compare('panel_gap_mm', [a, b], distance)
        merged = joined[a] | joined[b]
        for member in merged:
            joined[member] = merged
    return failures, measured
