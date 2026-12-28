"""Independent hand-written task briefs and invariants for the offline policy."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import analysis_policy as policy


TRIAL = dict(family="time-series", group=["treatment"], unit="animal_id", value="reading",
             time="elapsed", sampling="repeated",
             data={"columns": ["animal_id","elapsed","reading","treatment"]})
# These are hand-written probes, not user feedback or formal test statistics.
PROBES = [
    ("先看看我能做什么热图", "obtain_data", dict(family="matrix")),
    ("每只动物的变化都要能看清", "unit_trajectories", TRIAL),
    ("各批独立取样，展示时间变化", "independent_visits", dict(TRIAL, sampling="independent")),
    ("比较同一个体处理前后的响应", "unit_pairs", dict(TRIAL, time=None)),
    ("我只有每组均值和标准误", "summary_only", dict(TRIAL, time=None, unit=None, sampling="summary")),
    ("多出相同编号的观测，能直接连吗", "resolve_units", dict(TRIAL, design={"status":"needs_context"})),
    ("检验不同处理的差异和时间效应", "plan_inference", TRIAL),
    ("Use this card with my own table", "check_reference", dict(case_id="picked", data={"columns":["id","score"]})),
    ("可以把两张矩阵按样本排齐吗", "matrix_keys", dict(family="matrix", data={"columns":["row","col","score"]})),
    ("以新版本染色体位置作图", "spatial_keys", dict(family="genome", data={"columns":["chr","pos","depth"]})),
    ("画节点和边的关系", "edge_keys", dict(family="network", data={"columns":["from","to","weight"]})),
    ("看每组比例是否加到百分之百", "composition", dict(family="composition", data={"columns":["category","fraction"]})),
    ("Volcano plot of the differential expression results", "existing_results",
     dict(data={"columns":["feature","log2FC","pvalue"]})),
    ("现在有导出的两版，核对一下", "inspect_outputs", dict(stage="rendered")),
    ("横轴标签重叠且字小", "repair_layout", dict(stage="revision")),
    ("看不清楚，能不能把色彩再改一下", "repair_color", dict(stage="revision")),
    ("请复核统计标注和原始 P 值", "audit_statistics", dict(stage="revision")),
]


def actions(ctx):
    return [step["action"] for step in (policy.recommend(ctx) or {}).get("steps", [])]


def probe():
    matches = 0
    withheld, misses = [], []
    for question, target, inputs in PROBES:
        got = actions(dict(inputs, request=question))
        if target in got:
            matches += 1
        elif got:
            misses.append([question, target, got])
        else:
            withheld.append(question)
    return dict(total=len(PROBES), expected_action_present=matches, abstentions=withheld, misses=misses)


class AnalysisPolicyTests(unittest.TestCase):
    def test_same_context_changes_actions_with_sampling(self):
        subject = dict(TRIAL, request="比较两组时间响应")
        self.assertIn("unit_trajectories", actions(subject))
        self.assertIn("independent_visits", actions(dict(subject, sampling="independent")))
        for state in (dict(subject, design={"status":"needs_context"}), dict(subject, unit=None),
                      dict(subject, unit="missing"), dict(subject, time="missing"), dict(subject, group=["missing"])):
            self.assertFalse(set(actions(state)) & {"prepare", "unit_trajectories", "independent_visits"})

    def test_data_statistics_and_revisions_stay_advisory(self):
        for question, _, inputs in PROBES:
            result = policy.recommend(dict(inputs, request=question))
            if not result:
                continue
            self.assertTrue(result["advisory_only"])
            self.assertFalse(result["render_authorized"])
            self.assertGreaterEqual(len(result["steps"]), 2)
            for step in result["steps"]:
                self.assertGreaterEqual(step["score"], policy.MIN_MARGIN)
                self.assertIn(step["action"], policy.ADVICE)
        for ctx in (dict(request="火山图", data={"columns":["id","value"]}),
                    dict(request="火山图", data={"columns":["logFC","pvalue"]}, needs_review=["需数值型效应量"]),
                    dict(stage="revision", request="改正P值方向"),
                    dict(stage="revision", request="修正 padj 显示方向和图例遮挡"),
                    dict(stage="revision", request="重算统计并调整配色")):
            self.assertFalse(set(actions(ctx)) & {"preserve","prepare","rebuild","existing_results"})
        self.assertIn("inspect_outputs", actions(dict(stage="rendered")))
        self.assertIn("inspect_outputs", actions(dict(stage="rendered", request="volcano")))
        self.assertNotIn("rebuild", actions(dict(request="图例重叠，修一下")))
        self.assertIn("repair_layout", actions(dict(request="图例重叠，修一下")))
        self.assertIn("repair_color", actions(dict(stage="revision", request="请换颜色改成多色相")))
        for request in ("加星号", "计算两组P值", "处理后显著吗", "t-test please", "annotate p values"):
            self.assertFalse(set(actions(dict(TRIAL, request=request))) & {"prepare", "rebuild", "existing_results"})

    def test_abstention_and_parameter_isolation(self):
        self.assertIsNone(policy.recommend({}))
        self.assertIsNone(policy.recommend({"request":"xyz9471"}))
        with patch.object(policy, "MIN_MARGIN", 1000):
            self.assertIsNone(policy.recommend(TRIAL))
        with tempfile.TemporaryDirectory() as tmp, patch.object(policy, "MODEL", Path(tmp)/"missing"):
            self.assertIsNone(policy.recommend(TRIAL))
        model = json.loads(policy.MODEL.read_bytes())
        self.assertEqual(set(model), {"actions", "weights", "version"})
        self.assertEqual(len(model["actions"]), len(policy.STAGES))
        for key in model["weights"]:
            if key.startswith(("text","col")):
                self.assertRegex(key, r"^(text|col)[a-f0-9]{16}$")
        self.assertEqual(policy._encode(dict(TRIAL, case_id="card-A")),
                         policy._encode(dict(TRIAL, case_id="card-B")))

    def test_external_plan_routes_without_writing_preferences(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            table = folder/"time.csv"
            table.write_text("arm,id,h,y\na,1,0,2\na,1,6,4\nb,2,0,3\nb,2,6,1\n")
            profile = folder/"private.sqlite"
            cmd = [sys.executable, str(ROOT/"bin/biofigure"), "agent", "plan", "--no-search",
                   "--request", "观察处理后的时间变化", "--input", str(table), "--time", "h",
                   "--group", "arm", "--unit", "id", "--value", "y", "--sampling"]
            for sampling, expected in (("repeated","unit_trajectories"), ("independent","resolve_units")):
                result = json.loads(subprocess.check_output(cmd+[sampling], cwd=tmp, timeout=45,
                    env=dict(os.environ, BIOFIGURE_PERSONAL_DB=str(profile), BIOFIGURE_UPDATE_CHECK="off",
                             PYTHONDONTWRITEBYTECODE="1")))
                self.assertFalse(result["render_authorized"])
                self.assertIn(expected, [item["action"] for item in result["policy"]["steps"]])
            self.assertFalse(profile.exists())


if __name__ == "__main__":
    print(json.dumps(probe(), ensure_ascii=False))
    unittest.main()
