"""Value-distribution hints for chart selection, not measurement or design claims.

Only fixed feature names and bounded aggregate ratios leave the sampler. Gallery
hashes are separate grouping metadata and must not be model inputs.
"""
import csv
import hashlib
from itertools import islice
import math
from pathlib import Path


_ROWS = 256
_COLUMNS = 32
_DELIMITER = {".csv": ",", ".tsv": "\t"}
_MISSING = {"", ".", "na", "n/a", "#n/a", "nan", "null", "none"}


def _cell(raw):
    value = raw.strip()
    if value.casefold() in _MISSING:
        return None
    try:
        x = float(value[:-1]) / 100 if value.endswith("%") else float(value)
    except ValueError:
        return value
    return x if math.isfinite(x) else None


def _lines(stream):
    # Bound even a malformed record with a very long or unterminated field.
    left = 8 * 1024 * 1024
    while raw := stream.readline(left + 1):
        left -= len(raw)
        if left < 0 or b"\x00" in raw:
            raise ValueError("invalid or oversized sample")
        yield raw.decode("utf-8-sig")


def _closed(values):
    if len(values) < 2 or any(x is None or not 0 <= x <= 100 for x in values):
        return False
    total = sum(values)
    return any(math.isclose(total, target, rel_tol=.005) for target in (1, 100))


def _sample(stream, suffix):
    reader = csv.reader(_lines(stream), delimiter=_DELIMITER[suffix], strict=True)
    names = [v.strip() for v in next(reader, [])]
    if not names or not all(names) or len(set(names)) != len(names):
        return {}
    rows = []
    for row in islice(reader, _ROWS):
        if len(row) != len(names):
            return {}
        rows.append(tuple(map(_cell, row[:_COLUMNS])))
    if not rows:
        return {}
    n, m = len(rows), len(rows[0])
    result = dict.fromkeys((
        "missing", "numeric", "categorical", "continuous", "binary", "integer",
        "constant", "cardinality", "repeated", "unique_text", "sparse",
        "signed", "proportion", "monotone", "composition_columns",
    ), 0.)
    numeric = []
    numbers = []
    for index, column in enumerate(zip(*rows)):
        values = [v for v in column if v is not None]
        size = len(values)
        result["missing"] += (n - size) / n
        if not size:
            continue
        distinct = len(set(values))
        result["cardinality"] += distinct / size
        result["constant"] += distinct == 1
        result["repeated"] += distinct < size
        result["binary"] += distinct == 2
        if not all(isinstance(x, float) for x in values):
            result["categorical"] += 1
            result["unique_text"] += distinct == size and size > 1
            continue
        numeric.append(index)
        numbers.extend(values)
        low, high = min(values), max(values)
        integer = all(x.is_integer() for x in values)
        # A repeated small integer vocabulary may encode groups. Numeric IDs
        # and measured counts cannot be identified unambiguously from values.
        discrete = distinct <= 2 or (integer and distinct <= min(12, size / 2))
        result["numeric"] += 1
        result["categorical"] += discrete
        result["continuous"] += not discrete
        result["integer"] += integer
        result["sparse"] += values.count(0) * 2 >= size
        result["signed"] += low < 0 < high
        result["proportion"] += 0 <= low and high <= 1 and not integer
        result["composition_columns"] += _closed(column)
        result["monotone"] += distinct >= 3 and (
            all(a <= b for a, b in zip(values, values[1:])) or
            all(a >= b for a, b in zip(values, values[1:])))
    features = {f"table_{key}": value / m for key, value in result.items()}
    features.update(
        table_rows=math.log1p(n) / math.log1p(_ROWS),
        table_columns=math.log1p(m) / math.log1p(_COLUMNS),
        table_wide=m / (m + n),
        table_duplicate_rows=(n - len(set(rows))) / n,
        table_zero=numbers.count(0) / max(1, len(numbers)),
        table_negative=sum(x < 0 for x in numbers) / max(1, len(numbers)),
        table_positive=sum(x > 0 for x in numbers) / max(1, len(numbers)),
        table_composition_rows=sum(_closed([row[i] for i in numeric]) for row in rows) / n,
    )
    return features


def signature(path: Path) -> dict[str, float]:
    """Sample the first 256 records and 32 columns of a local UTF-8 CSV/TSV."""
    path = Path(path)
    suffix = path.suffix.lower()
    try:
        if suffix in _DELIMITER and path.is_file():
            with path.open("rb") as stream:
                return _sample(stream, suffix)
    except (OSError, csv.Error, ValueError):
        pass
    return {}


def source(row: dict, base: Path) -> tuple[dict[str, float], list[str]]:
    """Use the first parseable verified table, group by all verified table hashes."""
    resources = row.get("resources")
    items = resources.get("data") if isinstance(resources, dict) else None
    if not isinstance(items, list):
        return {}, []
    base = Path(base).resolve()
    features, hashes = {}, []
    for item in items:
        if not isinstance(item, dict):
            continue
        url, sha = item.get("url"), item.get("sha256")
        if not isinstance(url, str) or not isinstance(sha, str) or len(sha) != 64:
            continue
        try:
            file = (base / url).resolve()
            suffix = file.suffix.lower()
            if suffix not in _DELIMITER or not file.is_relative_to(base) or not file.is_file():
                continue
            with file.open("rb") as stream:
                digest = hashlib.sha256()
                for block in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(block)
                key = digest.hexdigest()
                if key != sha.lower() or key in hashes:
                    continue
                hashes.append(key)
                if not features:
                    stream.seek(0)
                    features = _sample(stream, suffix)
        except (OSError, RuntimeError, csv.Error, ValueError):
            continue
    return features, hashes
