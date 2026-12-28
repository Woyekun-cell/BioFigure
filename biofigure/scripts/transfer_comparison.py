"""Bind a comparison a reader should be able to make on a new input table."""
from decimal import Decimal, InvalidOperation
from pathlib import Path

from profile_figure_data import _read_table


def resolve(check):
    if not isinstance(check, dict) or not isinstance(check.get('question'), str) or not check['question'].strip():
        raise ValueError('transfer_comparison requires a reader question')
    if not isinstance(check.get('table'), str):
        raise ValueError('transfer_comparison.table requires a file path')
    path = Path(check['table'])
    if not path.is_absolute():
        raise ValueError('transfer_comparison.table requires an absolute CSV or TSV path')
    source, names, rows = _read_table(path, strict=True)
    column = check.get('column')
    left, right = check.get('left'), check.get('right')
    if not (isinstance(left, dict) and isinstance(right, dict) and left and
            left.keys() == right.keys() and left != right and left.keys() <= set(names)
            and column in names and column not in left):
        raise ValueError('comparison requires two distinct row keys and a separate value column')
    positions = {name: i for i, name in enumerate(names)}
    values = []
    for key in (left, right):
        matches = [row[positions[column]] for row in rows
                   if all(row[positions[name]] == value for name, value in key.items())]
        if len(matches) != 1:
            raise ValueError('comparison row key must identify exactly one observation')
        try:
            value = Decimal(matches[0])
        except InvalidOperation as exc:
            raise ValueError('comparison value is missing or nonnumeric') from exc
        if not value.is_finite():
            raise ValueError('comparison value must be finite')
        values.append(value)
    a, b = values
    return {'source': source, 'values': [str(a), str(b)], 'relation': 'higher' if a > b else 'lower' if a < b else 'equal'}


def inspect(check, observation):
    try:
        expected = resolve(check)
    except (ValueError, OSError, TypeError) as exc:
        return [f'CP4 comparison input: {exc}']
    if not isinstance(observation, dict) or observation.get('relation') != expected['relation']:
        return ['CP4 reader comparison disagrees with the input or is missing']
    for field, value in zip(('left_value', 'right_value'), expected['values']):
        try:
            if Decimal(str(observation.get(field))) != Decimal(value):
                return [f'CP4 reader comparison {field} disagrees with the input']
        except InvalidOperation:
            return [f'CP4 reader comparison requires numeric {field}']
    for side in ('left_location', 'right_location'):
        if not isinstance(observation.get(side), str) or not observation[side].strip():
            return ['CP4 reader comparison requires the two observed mark locations']
    if observation['left_location'].strip() == observation['right_location'].strip():
        return ['CP4 reader comparison locations must distinguish the two marks']
    return []
