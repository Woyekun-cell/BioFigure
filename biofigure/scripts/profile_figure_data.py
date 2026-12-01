#!/usr/bin/env python3
"""Describe CSV/TSV facts and check explicit table keys for figure mapping."""
from __future__ import annotations
import argparse
from collections import Counter
import csv
import hashlib
import io
import json
import math
from pathlib import Path
from statistics import median


def _read_table(path: Path, *, strict=False, allow_empty=False):
    raw = path.read_bytes()
    delimiter = '\t' if path.suffix.lower() in {'.tsv', '.tab'} else ','
    if path.suffix.lower() not in {'.csv', '.tsv', '.tab'}:
        raise ValueError('supported input: CSV/TSV only; convert with provenance')
    records = list(csv.reader(io.StringIO(raw.decode('utf-8-sig')), delimiter=delimiter, strict=strict))
    if not records or not records[0]:
        raise ValueError('missing header')
    names = records[0]
    if any(not name.strip() for name in names) or len(set(names)) != len(names):
        raise ValueError('empty or duplicate column names')
    rows = records[1:]
    if not rows and not allow_empty:
        raise ValueError('no data rows')
    if any(len(row) != len(names) for row in rows):
        raise ValueError('ragged table: row width differs from header')
    source = {'path': str(path.resolve()), 'sha256': hashlib.sha256(raw).hexdigest(),
              'delimiter': delimiter, 'encoding': 'utf-8-sig'}
    return source, names, rows


def profile(path: Path, groups=(), unit=None, missing_tokens=()) -> dict:
    source, names, rows = _read_table(path)
    groups = list(dict.fromkeys(groups))
    for name in groups + ([unit] if unit else []):
        if name not in names:
            raise ValueError(f'unknown column: {name}')
    missing = {'', *missing_tokens}
    def absent(value):
        return value.strip() in missing
    columns = {}
    for index, name in enumerate(names):
        values = [row[index] for row in rows if not absent(row[index])]
        numbers, nonfinite, nonnumeric = [], 0, 0
        for value in values:
            try:
                number = float(value)
            except ValueError:
                nonnumeric += 1
                continue
            if math.isfinite(number):
                numbers.append(number)
            else:
                nonfinite += 1
        columns[name] = {
            'observed_type': ('empty' if not values else 'numeric' if not nonnumeric and not nonfinite
                              else 'nonfinite_numeric' if not nonnumeric else 'text_or_mixed'),
            'semantic_role': 'unresolved',
            'nonmissing_rows': len(values), 'missing_rows': len(rows)-len(values),
            'unique_nonmissing_values': len(set(values)),
            'finite_numeric_rows': len(numbers), 'nonfinite_numeric_rows': nonfinite,
            'nonnumeric_rows': nonnumeric,
            'finite_numeric_summary': ({'min': min(numbers), 'median': median(numbers),
                                        'max': max(numbers), 'zeros': numbers.count(0),
                                        'negative_rows': sum(x < 0 for x in numbers)} if numbers else None),
        }
    group_indices = [names.index(name) for name in groups]
    unit_index = names.index(unit) if unit else None
    buckets = {}
    for row in rows:
        key = tuple(None if absent(row[i]) else row[i] for i in group_indices)
        buckets.setdefault(key, []).append(row)
    group_facts = []
    for key, bucket in buckets.items():
        units = [row[unit_index] for row in bucket if not absent(row[unit_index])] if unit else []
        group_facts.append({
            'group': dict(zip(groups, key)), 'rows': len(bucket),
            'unique_declared_units': len(set(units)) if unit else None,
            'missing_unit_rows': len(bucket)-len(units) if unit else None,
            'extra_rows_per_unit_group_key': len(units)-len(set(units)) if unit else None,
        })
    return {
        'schema': 'biofigure.data-profile.v1',
        'source': source,
        'rows': len(rows), 'columns': columns,
        'missing_tokens': sorted(missing),
        'duplicate_full_rows': len(rows)-len(set(map(tuple, rows))),
        'declared_unit_column': unit,
        'unique_declared_units_total': (len({row[unit_index] for row in rows
                                           if not absent(row[unit_index])}) if unit else None),
        'groups': group_facts,
        'limitations': [
            'Observed numeric type does not establish a continuous measurement; numeric IDs remain unresolved.',
            'Declared unit counts do not prove biological independence or valid pairing.',
            'Repeated unit/group keys may be time points, technical repeats, or duplicates; inspect the design.',
            'Only explicit missing tokens count as missing; other strings remain visible.',
            'No chart selection, statistical inference, or data cleaning is performed.',
        ],
    }


def _key_profile(side, path, columns, missing_tokens):
    try:
        source, names, rows = _read_table(path, strict=True, allow_empty=True)
    except (ValueError, OSError, csv.Error) as exc:
        raise ValueError(f'{side} table: {exc}') from exc
    missing_columns = [column for column in columns if column not in names]
    facts = {'source': source, 'rows': len(rows), 'missing_key_columns': missing_columns,
             'empty_key_rows': None, 'distinct_complete_keys': None, 'duplicate_keys': None}
    if missing_columns:
        return facts, None
    indices = [names.index(column) for column in columns]
    counts = Counter()
    for row in rows:
        key = tuple(row[index] for index in indices)
        if all(value.strip() and value not in missing_tokens for value in key):
            counts[key] += 1
    facts.update(empty_key_rows=len(rows)-sum(counts.values()), distinct_complete_keys=len(counts),
                 duplicate_keys=sum(count > 1 for count in counts.values()))
    return facts, counts


def join_preflight(left: Path, right: Path, keys, missing_tokens=()) -> dict:
    """Report whether every left row has exactly one right record by the declared text keys."""
    if not keys:
        raise ValueError('declare at least one --join-key LEFT_COLUMN RIGHT_COLUMN')
    left_columns, right_columns = zip(*keys)
    if len(set(left_columns)) != len(keys) or len(set(right_columns)) != len(keys):
        raise ValueError('each key column can be declared only once per table')
    missing_tokens = set(missing_tokens)
    primary, left_keys = _key_profile('left', left, left_columns, missing_tokens)
    lookup, right_keys = _key_profile('right', right, right_columns, missing_tokens)
    blockers, warnings = [], []
    if not primary['rows']:
        blockers.append({'code': 'left_no_data_rows'})
    for side, facts in (('left', primary), ('right', lookup)):
        if facts['missing_key_columns']:
            blockers.append({'code': f'{side}_missing_key_columns', 'columns': facts['missing_key_columns']})
    if primary['empty_key_rows']:
        blockers.append({'code': 'left_empty_key_rows', 'rows': primary['empty_key_rows']})
    if lookup['empty_key_rows']:
        warnings.append({'code': 'right_empty_key_rows', 'rows': lookup['empty_key_rows']})
    matches = None
    if left_keys is not None and right_keys is not None:
        matched = unmatched = ambiguous = 0
        for key, count in left_keys.items():
            occurrences = right_keys.get(key, 0)
            if occurrences == 1:
                matched += count
            elif occurrences == 0:
                unmatched += count
            else:
                ambiguous += count
        unused_counts = [count for key, count in right_keys.items() if key not in left_keys]
        matches = {'matched_left_rows': matched, 'unmatched_left_rows': unmatched,
                   'ambiguous_left_rows': ambiguous, 'unused_right_rows': sum(unused_counts),
                   'unused_right_duplicate_keys': sum(count > 1 for count in unused_counts)}
        if unmatched:
            blockers.append({'code': 'left_unmatched_rows', 'rows': unmatched})
        if ambiguous:
            blockers.append({'code': 'referenced_right_key_duplicates', 'left_rows': ambiguous})
        if matches['unused_right_rows']:
            warnings.append({'code': 'unused_right_rows', 'rows': matches['unused_right_rows']})
        if matches['unused_right_duplicate_keys']:
            warnings.append({'code': 'unused_right_duplicate_keys', 'keys': matches['unused_right_duplicate_keys']})
    return {
        'schema': 'biofigure.join-preflight.v1',
        'status': 'BLOCKED' if blockers else 'READY',
        'keys': [{'left': column, 'right': mapped} for column, mapped in keys],
        'left': primary, 'right': lookup, 'matches': matches,
        'blockers': blockers, 'warnings': warnings,
        'limitations': [
            'Keys are compared as exact text. Blank or whitespace-only fields and explicitly declared missing tokens cannot match.',
            'Ready means each left row matches one right row. Multiple left rows may match the same right row.',
            'No key values, joined data, data cleaning, or biological interpretation are produced.',
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('input', type=Path)
    parser.add_argument('--group', action='append', default=[])
    parser.add_argument('--unit')
    parser.add_argument('--missing-token', action='append', default=[])
    parser.add_argument('--join-to', type=Path, help='Check a second CSV/TSV table for key-based mapping')
    parser.add_argument('--join-key', action='append', nargs=2, default=[], metavar=('LEFT_COLUMN', 'RIGHT_COLUMN'),
                        help='Declare a pair of key columns. Repeat for a composite key.')
    args = parser.parse_args()
    if bool(args.join_to) != bool(args.join_key):
        parser.error('--join-to and at least one --join-key must be used together')
    if args.join_to and (args.group or args.unit):
        parser.error('--group and --unit apply to the single-table profile only')
    try:
        if args.join_to:
            result = join_preflight(args.input, args.join_to, args.join_key, args.missing_token)
        else:
            result = profile(args.input, args.group, args.unit, args.missing_token)
    except (ValueError, OSError, UnicodeError, csv.Error) as exc:
        parser.exit(2, f'profile error: {exc}\n')
    print(json.dumps(result, ensure_ascii=False, indent=2, allow_nan=False))
    return 2 if result.get('status') == 'BLOCKED' else 0


if __name__ == '__main__':
    raise SystemExit(main())
