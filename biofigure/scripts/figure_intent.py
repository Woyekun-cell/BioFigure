"""Optional bilingual gallery-category suggestion. Never verifies data fitness.

Train and evaluate with --train PATH/TO/gallery.json. Pass --output explicitly
to write parameters. Only hashed features, class labels and weights are saved.
"""
from collections import Counter
from functools import lru_cache
import hashlib
import json
import math
from pathlib import Path
import random
import re
import unicodedata


MODEL = Path(__file__).resolve().parents[1] / "atlas/figure-intent.json"
VERSION = "gallery-softmax-v1"
MIN_SCORE = 0.60
MIN_MARGIN = 0.30
FOLDS = 5


def _normalize(text):
    return unicodedata.normalize("NFKC", text).casefold()


def _features(text):
    """Latin words and Chinese bigrams/trigrams. No identifiers or asset paths."""
    words = set()
    for part in re.findall(r"[a-z][a-z0-9]+|[\u4e00-\u9fff]+", _normalize(text)):
        if part.isascii():
            if part not in {"the", "and", "with", "for", "of", "by", "in", "plot", "chart", "figure"}:
                words.add(part)
        else:
            for n in (2, 3):
                words.update(part[i:i+n] for i in range(len(part) - n + 1))
    return tuple(sorted(hashlib.sha256(w.encode()).hexdigest()[:16] for w in words))


def _vector(tokens, weights):
    return [weights[t] for t in tokens if t in weights]


def _predict(vector, count):
    # Unit-length binary input avoids favoring long titles.
    scale = 1 / math.sqrt(len(vector))
    logits = [sum(column) * scale for column in zip(*vector)]
    peak = max(logits)
    exp = [math.exp(x - peak) for x in logits]
    total = sum(exp)
    return [exp[i] / total for i in range(count)]


def _decision(model, tokens):
    labels = model["labels"]
    vector = _vector(tokens, model["weights"])
    if not vector:
        return None
    scores = _predict(vector, len(labels))
    first, second = sorted(range(len(labels)), key=scores.__getitem__, reverse=True)[:2]
    score = scores[first]
    return {"category": labels[first], "score": round(score, 5),
            "margin": round(score - scores[second], 5), "model": VERSION}


def _confident(result):
    return result and result["score"] >= MIN_SCORE and result["margin"] >= MIN_MARGIN


@lru_cache(maxsize=1)
def _read_model(path, mtime_ns, size):
    return json.loads(path.read_bytes())


def suggest(text):
    """Return a relative model score (not calibrated probability), or abstain."""
    if not isinstance(text, str) or not text.strip():
        return None
    try:
        stat = MODEL.stat()
        model = _read_model(MODEL, stat.st_mtime_ns, stat.st_size)
        if model["version"] != VERSION:
            return None
        result = _decision(model, _features(text))
        return result if _confident(result) else None
    except (OSError, ValueError, KeyError, TypeError, IndexError):
        # An installation without the optional model still uses normal routing.
        return None


def _keys(row):
    """Keep either-language duplicates and known shared sources together."""
    for lang in ("zh", "en"):
        yield "title:" + re.sub(r"[^a-z0-9\u4e00-\u9fff]", "", _normalize(row["chart"][lang]))
    source = row.get("source") or {}
    for field in ("doi", "paper_url", "tutorial_url"):
        if source.get(field):
            url = source[field].split("#")[0].split("?")[0].rstrip("/")
            doi = re.search(r"10\.\d{4,9}/[^/]+", url)
            if not doi:
                doi = re.search(r"/articles/(s\d{5}-[\w-]+)", url)
                if doi:
                    url = "10.1038/" + doi[1]
            else:
                url = doi[0]
            yield "source:" + url.casefold()
    if row.get("method_id"):
        yield "method:" + row["method_id"]
    for asset in row.get("resources", {}).get("code", []):
        if asset.get("sha256") and Path(asset.get("name", "")).suffix.lower() in {".r", ".py", ".rmd"}:
            yield "code:" + asset["sha256"]


def _groups(rows):
    parents = list(range(len(rows)))
    def root(i):
        while i != parents[i]:
            parents[i] = parents[parents[i]]
            i = parents[i]
        return i
    owner = {}
    for i, row in enumerate(rows):
        for key in _keys(row):
            parents[root(i)] = root(owner.setdefault(key, i))
    groups = {}
    for i, row in enumerate(rows):
        groups.setdefault(root(i), []).append(row)
    return sorted(groups.values(), key=lambda g: (-len(g), g[0]["id"]))


def _fit(samples):
    labels = sorted({label for tokens, label in samples})
    counts = Counter(t for tokens, label in samples for t in tokens)
    weights = {t: [0.] * len(labels) for t, n in counts.items() if n >= 2}
    examples = [(_vector(tokens, weights), labels.index(label)) for tokens, label in samples]
    rng = random.Random(17)
    for epoch in range(16):
        rng.shuffle(examples)
        for vector, label in examples:
            if not vector:
                continue
            scores = _predict(vector, len(labels))
            rate = 0.8 / math.sqrt((1 + epoch / 4) * len(vector))
            delta = [rate * ((i == label) - p) for i, p in enumerate(scores)]
            for weight in vector:
                for i, d in enumerate(delta):
                    weight[i] += d
    return {"version": VERSION, "labels": labels,
            "weights": {t: [round(x, 3) for x in w] for t, w in weights.items()}}


def _nearest(tokens, references, fallback):
    """Untrained baseline: highest Jaccard overlap, training majority if none."""
    best = 0
    label = fallback
    query = set(tokens)
    for features, category in references:
        common = len(query & features)
        if common:
            similarity = common / (len(query) + len(features) - common)
            if similarity > best:
                label, best = category, similarity
    return label


def train(rows):
    rows = sorted((r for r in rows if r["category"] not in
                   {"graphical-abstracts", "mechanism", "anatomy"}), key=lambda r: r["id"])
    if len({r["id"] for r in rows}) != len(rows):
        raise ValueError("Duplicate gallery IDs")
    if any(not r["chart"].get(lang, "").strip() for r in rows for lang in ("zh", "en")):
        raise ValueError("Training needs both Chinese and English chart titles")
    groups = _groups(rows)
    if len(groups) < FOLDS:
        raise ValueError("Not enough independent groups for cross-validation")
    folds = [[] for _ in range(FOLDS)]
    for group in groups:
        fold = min(folds, key=len)
        for row in group:
            fold.extend((_features(row["chart"][lang]), row["category"]) for lang in ("zh", "en"))
    report = {"cards": len(rows), "groups": len(groups), "fold_sizes": list(map(len, folds)),
              "titles": 2 * len(rows), "majority_correct": 0, "nearest_correct": 0, "top1_correct": 0,
              "offered": 0, "correct_offered": 0}
    for i, held in enumerate(folds):
        train_set = [sample for j, fold in enumerate(folds) if i != j for sample in fold]
        majority = Counter(label for _, label in train_set).most_common(1)[0][0]
        references = [(set(features), label) for features, label in train_set]
        model = _fit(train_set)
        if len(model["labels"]) < 2:
            raise ValueError("Each training fold needs at least two categories")
        for tokens, label in held:
            report["majority_correct"] += label == majority
            report["nearest_correct"] += label == _nearest(tokens, references, majority)
            result = _decision(model, tokens)
            if result:
                correct = result["category"] == label
                report["top1_correct"] += correct
                if _confident(result):
                    report["offered"] += 1
                    report["correct_offered"] += correct
    return _fit([sample for fold in folds for sample in fold]), report


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--train", type=Path, required=True, help="Local gallery.json")
    parser.add_argument("--output", type=Path, help="Write model parameters after grouped evaluation")
    args = parser.parse_args()
    model, results = train(json.loads(args.train.read_bytes())["figures"])
    encoded = json.dumps(model, separators=(",", ":"), sort_keys=True).encode() + b"\n"
    if args.output:
        args.output.write_bytes(encoded)
    print(json.dumps(dict(results, classes=len(model["labels"]), features=len(model["weights"]),
                          model_sha256=hashlib.sha256(encoded).hexdigest())))
