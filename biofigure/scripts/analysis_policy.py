"""Local four-stage advisory policy trained on weak labels, never an authorization.

Use --train gallery.json to evaluate grouped holdout. Add --output to fit and
write the final model. A gallery study supports the visual reference only.
Counterfactual requests and action labels are not observed user feedback.
"""
from collections import Counter
import csv
from functools import lru_cache
import hashlib
import json
import math
from pathlib import Path
import random
import re

from figure_intent import _features, _groups

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / "atlas/analysis-policy.json"
VERSION = "analysis-policy-v1"
STAGES = ("design", "analysis", "render", "review")
EPOCHS = 10  # Fixed in advance. Every round is reported, with no early stopping.
MIN_MARGIN = .4
# Broader than the learner's vocabulary. Ambiguous requests must not suggest
# moving on to rendering before resolving the statistical intent.
STATISTICS = re.compile(
    r"(?<![a-z])[qp]\s*(?:值|[- ]?value|adj|[<>=≤≥])|fdr|比较方向|对比方向|效应量|多重校正|风险比|参照组|置信限|组间检验|检验差异|检验不同|"
    r"统计(?!图)|显著|星号|加星|重算|置信区间|误差线|算差异|差异分析|log2?\s*fc|"
    r"statistic|recalculat|confidence interval|\b(?:anova|wilcoxon|tests?)\b|t[- ]?test", re.I)

ADVICE = {
    "obtain_data": "先取得原表、字段字典、问题与实验单位，确认哪些行能够独立比较。",
    "check_roles": "核对行粒度、连接键、测量尺度、缺失和零值，区分原始观测与汇总表。",
    "resolve_units": "先查重复单位、分组键、访视及技术重复，解决采样声明与表格冲突。",
    "map_units": "核对测量列、实验单位、分组和时间列，确认个体跨访视的一致性。",
    "check_statistics": "核对效应量方向、统计来源、比较范围和多重校正，区分原始 P 值与校正值。",
    "check_reference": "沿用指定图卡，核对成图、脚本和示例输入，将当前数据按键映射到原字段。",
    "inspect_change": "先对照当前成图、设计说明和输入版本，界定本次需要复核的内容。",
    "defer_analysis": "先补齐设计与输入，暂不做推断、添加显著性或连接个体。",
    "plan_inference": "明确研究假设、对比和校正范围，验证统计计划后才能计算，绘图不自动添加星号。",
    "existing_results": "沿用已核实的统计表，按特征与对比键绑定效应量和显著性，注明零值处理。",
    "unit_trajectories": "按个体键和实际访视顺序连接已验证的相邻观测，缺失计划访视处断开。",
    "independent_visits": "按组和真实时间展示观测及组趋势，不跨独立样本连线。",
    "unit_pairs": "按配对 ID 核实完整性和比较方向，保留原始点与成对变化。",
    "raw_groups": "保留独立单位的观测点，叠加组分布或已定义的不确定性。",
    "summary_only": "只展示已提供的估计量和有定义的误差范围，不能从汇总值还原个体。",
    "matrix_keys": "按行列 ID 对齐注释和数值矩阵，记录变换、色标中心和排序依据，复查格形。",
    "spatial_keys": "核对坐标、单位和参考系，按稳定 ID 对齐点位或区间与注释。",
    "edge_keys": "核对节点或集合 ID、边或归属含义及权重，避免将相关或比例当成因果与个体转移。",
    "composition": "明确分母、类别互斥性和缺失规则，逐组核对计数及比例。",
    "layers": "逐层核对字段、单位和视觉映射，保留原始值与每个派生量的来源。",
    "preserve": "保留已核实的数据与统计映射，仅修改受影响的表现层。",
    "hold": "先消除缺项或矛盾，保留探索性方案，暂停正式渲染。",
    "prepare": "核对参考与设计说明，重新 prepare 并通过 CP2 后再为当前代码和输入申请渲染授权。",
    "rebuild": "按变更范围复核设计，重新绑定当前输入和代码、取得授权后重绘，旧图检查失效。",
    "inspect_outputs": "打开当前 PDF 和 PNG，按终尺寸核对文字、图例、裁切、坐标和数值映射。",
    "audit_inputs": "补齐后复查键唯一性、样本数和缺失处理，未解决前保留待核状态。",
    "audit_statistics": "逐项核对比较方向、校正范围和结果表，保证图中标记可回查。",
    "repair_layout": "检查重复图例、字号、间距、标注和裁切，重排后重新检查终尺寸。",
    "repair_color": "按变量锁定配色，核对图例与图元一致性、透明度及色觉可辨性，修改后重验。",
    "final_check": "按 CP3、CP4 回查数据与实际导出，脚本通过不能代替终尺寸实看。",
}


def _encode(ctx):
    """Only role presence and hashed tokens. No paths, case identifiers or values."""
    data = ctx.get("data") or {}
    columns = list(data.get("columns") or [])
    issues = ctx.get("review_issues") or []
    text = str(ctx.get("request", "")) + " " + str(issues)
    stage = ctx.get("stage", "plan")
    if issues or re.search(r"重画|返修|修正|重叠|遮挡|裁切|调色|太小|修改|换颜色|revise|overlap|cropp|fix\b", text, re.I):
        stage = "revision"
    conflict = (ctx.get("design") or {}).get("status") == "needs_context"
    fields = {re.sub(r"[^a-z0-9]", "", str(v).casefold()) for v in columns}
    x = {"bias": .5, "stage="+stage: 1.5, "has_data" if columns else "no_data": 2.}
    if fields & {"effect", "logfc", "log2fc", "log2foldchange", "estimate", "nes"}:
        x["effect"] = 1.
    if fields & {"padj", "pvalue", "pval", "adjpval", "qvalue", "fdr", "porq", "p", "q"}:
        x["significance"] = 1.
    if re.search("volcano|火山", text, re.I):
        x["effect_plot"] = 1.5
    if re.search("显著性|显著差异|检验|统计标注|校正|significan|test group|adjusted p", text, re.I):
        x["stats_terms"] = 1.25
    if conflict:
        x["conflict"] = 2.
    for key in ("family", "sampling"):
        if ctx.get(key):
            x[key+"="+ctx[key]] = 1.5
    for key in ("time", "unit", "value", "group", "case_id"):
        if ctx.get(key):
            x[key] = 1.2
    for prefix, value, weight in (("text", text, .7), ("col", " ".join(map(str, columns[:40])), .25)):
        for word in _features(value):
            x[prefix+word] = weight
    return x


def _vector(x, weights):
    entries = [(weights[k], v) for k, v in x.items() if k in weights]
    norm = math.sqrt(sum(v*v for _, v in entries))
    return [(row, v/norm) for row, v in entries] if norm else []


def _scores(vector, n):
    scores = [0.] * n
    for row, value in vector:
        for i, w in enumerate(row):
            scores[i] += w * value
    return scores


def _choices(model, x):
    scores = _scores(_vector(x, model["weights"]), sum(map(len, model["actions"])))
    offset = 0
    for stage, labels in zip(STAGES, model["actions"]):
        first, second = sorted(range(len(labels)), key=lambda i: scores[offset+i], reverse=True)[:2]
        margin = round(scores[offset+first] - scores[offset+second], 4)
        yield stage, labels[first], margin
        offset += len(labels)


@lru_cache(maxsize=1)
def _read(path, mtime, size):
    return json.loads(path.read_bytes())


def recommend(context, neural=None):
    """Return high-margin actions. Scores are relative margins, not probabilities."""
    if not isinstance(context, dict):
        return None
    try:
        info = MODEL.stat()
        model = _read(MODEL, info.st_mtime_ns, info.st_size)
        if model["version"] != VERSION:
            return None
        x = _encode(context)
        if "stage=plan" in x and "no_data" in x and not context.get("family") and not context.get("case_id") and not neural and not any(
                k.startswith("text") and k in model["weights"] for k in x):
            return None
        planning = context.get("stage", "plan") == "plan"
        columns = (context.get("data") or {}).get("columns") or []
        invalid_roles = any(context.get(role) and context[role] not in columns
                            for role in ("unit", "time", "value"))
        groups = context.get("group") or []
        invalid_roles |= any(key not in columns for key in ([groups] if isinstance(groups, str) else groups))
        unresolved = ("conflict" in x or ("no_data" in x and "stage=plan" in x)
                      or (planning and "effect_plot" in x and not {"effect","significance"} <= x.keys())
                      or invalid_roles
                      or (context.get("sampling") in {"repeated","independent"} and not context.get("unit"))
                      or re.search("需数值型|不能将表达量|采样设计", str(context.get("needs_review") or [])))
        review_text = str(context.get("review_issues") or "") + " " + str(context.get("request") or "")
        statistics = "stats_terms" in x or STATISTICS.search(review_text)
        audit_export = bool(re.search(r"检查导出|打开.{0,8}PDF|终尺寸|印出来|审阅成图|检查成品",review_text,re.I))
        unchanged = bool(re.search(r"(?:统计结果|检验结果|统计量)[，、和都一律]*(?:不变|不改|别再动|保持原样|不要动)",review_text))
        stat_edit = re.search(r'重算|修正|改动|调换|反了|加星|改.*(?:P值|p值|显著)',review_text)
        statistical_change = "stage=revision" in x and statistics and (not unchanged or stat_edit)
        steps = []
        overrides = {stage:(action,gap) for stage,action,gap in (neural or {}).get('actions',[])
                     if gap>=1. and action in ADVICE}
        for phase, action, margin in _choices(model, x):
            method = VERSION
            if phase in overrides:
                action, margin = overrides[phase]
                method = neural['model']
            if not math.isfinite(margin) or margin < MIN_MARGIN:
                continue
            # Gates only suppress suggestions. They never grant permission.
            if unresolved and action not in {"resolve_units", "obtain_data", "check_statistics",
                    "check_reference", "defer_analysis", "hold", "audit_inputs", "audit_statistics"}:
                continue
            if statistical_change and action not in {"inspect_change", "check_statistics",
                    "audit_statistics", "defer_analysis", "hold", "plan_inference"}:
                continue
            if action == "inspect_outputs" and "stage=rendered" not in x and not audit_export:
                continue
            if action == "preserve" and "stage=plan" in x:
                continue
            if action in {"plan_inference","existing_results"} and not (statistics or "effect_plot" in x):
                continue
            if action in {"rebuild","prepare"} and any(s['action'] in {"defer_analysis","resolve_units","plan_inference"} for s in steps):
                continue
            if action == "check_reference" and "case_id" not in x:
                continue
            if action in {"prepare", "rebuild"} and ("stage=rendered" in x or audit_export or (planning and not columns)):
                continue
            if action in {"prepare", "rebuild"} and (context.get("needs_review") or statistics):
                continue
            if action in {"raw_groups", "independent_visits"} and context.get("sampling") != "independent":
                continue
            if action in {"unit_trajectories","independent_visits"} and "time" not in x:
                continue
            if action == "summary_only" and context.get("sampling") != "summary":
                continue
            if action in {"unit_trajectories", "unit_pairs"} and (
                    context.get("sampling") != "repeated" or not context.get("unit")):
                continue
            if action == "existing_results" and not {"effect","significance"} <= x.keys():
                continue
            steps.append(dict(stage=phase, action=action, advice=ADVICE[action], score=margin, model=method))
        if neural and statistical_change:
            # A request touching statistical meaning always reopens the evidence check.
            steps = [s for s in steps if s['stage'] not in {'render','review'}]
            for stage, action in (('render','hold'),('review','audit_statistics')):
                steps.append(dict(stage=stage,action=action,advice=ADVICE[action],model='statistics-guard',score=None))
        if len(steps) >= 2:
            return dict(model=neural['model'] if neural and any(s['model']!=VERSION for s in steps) else VERSION,
                        advisory_only=True, render_authorized=False, steps=steps)
    except (OSError, ValueError, KeyError, IndexError, TypeError, AttributeError):
        return None
    return None


FAMILIES = {"heatmap":"matrix", "bars":"distribution", "difference":"enrichment",
            "time":"time-series", "maps":"map", "multi":"multipanel", "sets":"other",
            "flow":"network", "correlation":"matrix", "scatter":"other", "curve":"other"}
LAYERS = {"matrix":"matrix_keys", "genome":"spatial_keys", "map":"spatial_keys",
          "tree":"edge_keys", "network":"edge_keys", "composition":"composition"}


def _sources(gallery):
    import yaml
    from gallery_visual_learning import visual_study
    base = gallery.resolve().parent
    rows = []
    for row in json.loads(gallery.read_bytes())["figures"]:
        if row["category"] in {"graphical-abstracts", "mechanism", "anatomy"}:
            continue
        image = (base / row["image"]).resolve()
        if not image.is_relative_to(base) or not image.is_file():
            continue
        if not visual_study(row["id"], hashlib.sha256(image.read_bytes()).hexdigest()):
            continue
        columns = []
        for item in row["resources"]["data"]:
            file = (base / item["url"]).resolve()
            if file.suffix.lower() not in {".csv", ".tsv"} or not file.is_relative_to(base) or not file.is_file():
                continue
            if hashlib.sha256(file.read_bytes()).hexdigest() != item.get("sha256"):
                continue
            with file.open(encoding="utf-8-sig", errors="replace") as stream:
                columns.extend(next(csv.reader(stream, delimiter="\t" if file.suffix.lower()==".tsv" else ","), [])[:15])
        category = row["category"]
        rows.append(dict(row, family=FAMILIES.get(category, category), columns=columns))
    groups = _groups(sorted(rows, key=lambda r: r["id"]))
    patterns = ROOT / "patterns"
    domains = {"differential":"enrichment", "chromatin":"genome", "multiomics":"matrix",
               "ordination":"other", "multipanel":"multipanel"}
    by_task = {}
    for entry in yaml.safe_load((patterns / "index.yaml").read_bytes())["patterns"]:
        spec = yaml.safe_load((patterns / entry["path"]).read_bytes())
        key = entry["path"].split("/")[0]
        title = " ".join([entry["task"], entry["message_type"], *entry["tags"]])
        by_task.setdefault(entry["task"], []).append(dict(id=entry["pattern_id"],
            chart={"en":title}, family=domains.get(key, key), columns=spec["data_contract"]["required"]))
    report = dict(reviewed=len(rows), bound_headers=sum(bool(r["columns"]) for r in rows),
                  reviewed_groups=len(groups), patterns=sum(map(len, by_task.values())), pattern_groups=len(by_task))
    if not rows or not report["bound_headers"]:
        raise ValueError("Training requires local reviewed cards with hash-bound tabular inputs")
    return groups + list(by_task.values()), report


def _examples(row, i, held, failures):
    """Weak action labels. Edits are simulated requests, not actual defects."""
    family, columns = row["family"], row["columns"]
    title = row["chart"].get("zh" if i % 2 else "en", row["chart"]["en"])
    base = dict(request=title, family=family, data={"columns": columns})
    layer = LAYERS.get(family, "layers")
    if columns:
        yield base, ("check_roles", layer, "prepare", "final_check")
        yield dict(base, case_id=True), ("check_reference", layer, "prepare", "final_check")
    yield dict(base, data={}), ("obtain_data", "defer_analysis", "hold", "audit_inputs")
    issues = [("图例重叠，标注太小", "legend overlap and small text", "repair_layout"),
              ("修改配色和透明度", "fix color and opacity", "repair_color"),
              ("修正 P 值和统计标注", "fix adjusted p values", "audit_statistics")]
    chinese, english, target = issues[i % 3]
    wording = [chinese, english][i % 2]
    if held:
        wording = ["文字太小且图例遮挡", "图中颜色太淡，修改配色", "核查统计标注与校正范围"][i % 3]
    problems = [failures[i % len(failures)]] if target == "repair_layout" else []
    change = (
        "inspect_change", "defer_analysis" if target == "audit_statistics" else "preserve",
        "hold" if target == "audit_statistics" else "rebuild", target)
    yield dict(base, request=wording, stage="revision", review_issues=problems), change
    yield dict(base, stage="rendered"), ("inspect_change", "preserve", "inspect_outputs", "final_check")
    # A rendered image may arrive without its source table. Teach review separately.
    stage_only = dict(base, data={}, stage="rendered")
    yield stage_only, ("inspect_change", "preserve", "inspect_outputs", "final_check")
    phrases = (["标签遮挡", "色彩太淡需要调整", "显著性标注不对"] if held else
               ["文字重叠或图例太小", "换颜色，调整色彩或透明度", "核实 P 值方向和统计标注"])
    yield dict(stage_only, stage="revision", review_issues=[phrases[i % 3]]), change

    # Counterfactual role declarations, with different wording and keys in holdout.
    if family in {"distribution", "time-series", "matrix", "other", "clinical"}:
        unit, group, time, value = ("fish","arm","hour","response") if held else (
            ("subject_id","group","time","value") if i % 2 else ("sample","condition","visit","measurement"))
        for sampling, timed, target in [("repeated", True, "unit_trajectories"),
                ("repeated", False, "unit_pairs"), ("independent", True, "independent_visits"),
                ("independent", False, "raw_groups"), ("summary", False, "summary_only")]:
            fields = [group, value] + ([time] if timed else []) + ([unit] if sampling != "summary" else [])
            extra = [c for c in columns if c not in fields][:4]
            sample = dict(base, group=[group], value=value, sampling=sampling, data={"columns": fields},
                          unit=None if sampling=="summary" else unit, time=time if timed else None,
                          request="比较各组观测" if not held else "比较处理后的响应")
            sample["data"]["columns"] += extra
            yield sample, ("map_units", target, "prepare", "final_check")
            if timed:
                yield dict(sample, design={"status":"needs_context"}), (
                    "resolve_units", "defer_analysis", "hold", "audit_inputs")
            if sampling == "repeated" and timed:
                ask = "检验时间效应" if held else "计算两组的显著性"
                yield dict(sample, request=ask), ("check_statistics", "plan_inference", "hold", "audit_statistics")
        ask = "计算显著性并比较各组" if i % 2 else "test group differences and compute significance"
        yield dict(base, request="组间差异显著性检验" if held else ask), (
            "check_statistics", "plan_inference", "hold", "audit_statistics")
    if family in {"enrichment", "genome", "matrix", "other"}:
        fields = ["gene","logFC","adj.P.Val"] if held else (
            ["feature","log2FoldChange","padj"] if i % 2 else ["gene","log2FC","FDR"])
        title = "基因表达火山图" if held else ("volcano plot" if i % 2 else "差异火山图")
        extra = ["source_"+c for c in columns[:4]]
        yield dict(base, request=title, data={"columns": fields+extra}), (
            "check_statistics", "existing_results", "prepare", "audit_statistics")
        yield dict(base, request=title, data={"columns": fields[:-1]+extra}), (
            "check_statistics", "defer_analysis", "hold", "audit_inputs")


def _fit(train, test):
    # Online multiclass passive-aggressive updates, one label space per stage.
    actions = [sorted({y[i] for x,y in train}) for i in range(len(STAGES))]
    n = sum(map(len, actions))
    counts = Counter(k for x,y in train for k in x)
    model = dict(version=VERSION, actions=actions, weights={k:[0.] * n for k,v in counts.items() if v >= 12})
    examples = [(_vector(x, model["weights"]), [a.index(b) for a,b in zip(actions,y)]) for x,y in train]
    rng = random.Random(77)
    rounds = []
    for epoch in range(1, EPOCHS+1):
        rng.shuffle(examples)
        for vector, labels in examples:
            scores = _scores(vector, n)
            offset = 0
            for ids, label in zip(actions, labels):
                true = offset + label
                rival = max((j for j in range(offset,offset+len(ids)) if j!=true), key=scores.__getitem__)
                delta = min(.5, (1.-scores[true]+scores[rival])/2)
                if delta > 0:
                    for weight, value in vector:
                        weight[true] += delta*value
                        weight[rival] -= delta*value
                offset += len(ids)
        if test:
            rounds.append(dict(epoch=epoch, **_evaluate(model, test)))
    model["weights"] = {k:[round(x,4) for x in row] for k,row in model["weights"].items()}
    return model, rounds


def _evaluate(model, test):
    correct = Counter()
    exact = offered = accepted_correct = 0
    for x,y in test:
        decisions = list(_choices(model,x))
        exact += tuple(d[1] for d in decisions) == y
        for (stage,action,margin),label in zip(decisions,y):
            correct[stage] += action==label
            if margin >= MIN_MARGIN:
                offered += 1
                accepted_correct += action==label
    return dict(routes=len(test), correct_by_stage=dict(correct), exact_routes=exact,
                offered_steps=offered, correct_offered=accepted_correct)


def train(gallery):
    import yaml
    groups, report = _sources(gallery)
    contract = yaml.safe_load((ROOT/"static/core/execution-contract.yaml").read_bytes())
    if not {"validate_cp2_spec_and_receipt_before_formal_render",
            "resolve_statistical_intent_and_design_before_requested_inference"} <= set(contract["workflow"]):
        raise ValueError("Review the current statistics and CP2 policies before training")
    failures = contract["layout_quality"]["CP3_and_CP4_hard_failures"]
    training, test = [], []
    for index, group in enumerate(groups):
        held = index % 5 == 0
        target = test if held else training
        for row in group:
            seed = int(hashlib.sha256(row["id"].encode()).hexdigest()[:8], 16)
            target.extend((_encode(x), y) for x,y in _examples(row,seed,held,failures))
    # Do not inflate metrics by counting identical synthetic inputs many times.
    def unique(samples):
        return {tuple(sorted(x.items())): (x, y) for x,y in samples}
    train_keys, test_keys = unique(training), unique(test)
    training = list(train_keys.values())
    test = [sample for key,sample in test_keys.items() if key not in train_keys]
    majority = [Counter(y[i] for x,y in training).most_common(1)[0][0] for i in range(len(STAGES))]
    common_route = Counter(y for x,y in training).most_common(1)[0][0]
    report.update(training=len(training), held_out=len(test), held_out_groups=len(groups[::5]),
                  majority_exact=sum(common_route==y for x,y in test),
                  majority_steps=sum(a==b for _,y in test for a,b in zip(majority,y)))
    model, report["rounds"] = _fit(training,test)
    report["quantized_holdout"] = _evaluate(model,test)
    # Holdout evaluates the learner before a separate refit on all groups.
    return _fit(training+test, [])[0], report


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--train", type=Path, required=True)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    model, report = train(args.train)
    raw = json.dumps(model, sort_keys=True, separators=(",",":")).encode()+b"\n"
    if args.output:
        args.output.write_bytes(raw)
    print(json.dumps(dict(report, model_sha256=hashlib.sha256(raw).hexdigest()), indent=2))
