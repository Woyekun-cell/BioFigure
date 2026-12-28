"""Synthetic requests held out of training, for advisory routing only."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import figure_intent as intent


# Written as requests, not copied from the catalogue. Report abstentions too.
REQUESTS = {
    "heatmap": ("用热图画这些样本的标准化表达，加分组注释", "Display expression as a heatmap with column annotations"),
    "scatter": ("给每个细胞的 UMAP 坐标按细胞类型上色", "Colour the UMAP embedding by cell identity"),
    "distribution": ("用小提琴图比较三种处理的观测分布", "Compare sample distributions using violin plots"),
    "bars": ("画分组柱状图比较每个组织中的细胞数量", "Compare totals across tissues using grouped bars"),
    "tree": ("沿系统发育树标出每个物种的性状", "Annotate a phylogenetic tree with species traits"),
    "difference": ("差异分析结果做火山图标出候选基因", "Show fold changes and adjusted p values in a volcano plot"),
    "network": ("把调控关系画成网络图，边宽表示强度", "Visualize regulatory interactions as a weighted network"),
    "genome": ("按染色体位置展示基因组选择信号", "Align genomic tracks by chromosome position"),
    "maps": ("画地图展示各采样地点的丰度", "Mark observed sites on a regional map"),
    "time": ("展示两次干预前后的时间轨迹", "Trace the individual response trajectories across visits"),
    "flow": ("请用桑基图展示样本在访视间的流向", "Connect states across visits with a Sankey diagram"),
    "sets": ("请用 UpSet 比较五个基因集合", "Display overlaps among five cohorts with an UpSet plot"),
}
AMBIGUOUS = ("帮我画张好看的图", "这几列怎么分析", "不知道选什么",
             "Make a nice figure", "Which should I use?", "Please summarize my notes")

# Intended category for each brief. Other choices can be defensible for the same data.
BRIEFS = {
    "heatmap": ("逐格用颜色编码基因和样本之间的表达强度", "Encode a matrix of gene expression levels using colour"),
    "distribution": ("想比较三个品种性状的中位数、离群值和分布", "Compare medians, spread and outliers across treatments"),
    "genome": ("想沿每条染色体标出检测到的选择区间", "Show selected genomic intervals along each chromosome"),
    "network": ("我有蛋白互作关系和每条边的权重", "Encode proteins as nodes and interactions as edges"),
    "maps": ("根据采样点经纬度展示区域差异", "Place each sampling site at its longitude and latitude"),
    "flow": ("想按访视顺序展示患者状态转移，连线粗细表示人数", "Show how patients move between states using ribbons for counts"),
    "sets": ("比较五个物种共有与独有的基因集合", "Count overlapping sets of genes shared by five species"),
    "time": ("追踪不同处理组随访期间的变化轨迹", "Track repeated measurements over time for each subject"),
}


def probe(requests):
    correct = offered = 0
    mistakes = []
    for category, questions in requests.items():
        for question in questions:
            result = intent.suggest(question)
            if result:
                offered += 1
                if result["category"] == category:
                    correct += 1
                else:
                    mistakes.append([question, category, result["category"]])
    return {"total": sum(map(len, requests.values())), "offered": offered, "correct": correct,
            "mistakes": mistakes}


class IntentTests(unittest.TestCase):
    def test_advisory_output_and_rejection(self):
        for query in ("", "xyzabz747876", *AMBIGUOUS):
            self.assertIsNone(intent.suggest(query))
        results = probe(REQUESTS)
        self.assertGreaterEqual(results["correct"], len(REQUESTS))
        for questions in REQUESTS.values():
            for query in questions:
                result = intent.suggest(query)
                if result:
                    self.assertGreaterEqual(result["score"], intent.MIN_SCORE)
                    self.assertGreaterEqual(result["margin"], intent.MIN_MARGIN)

    def test_transitive_grouping_across_language_source_and_script(self):
        rows = [dict(id=str(i), chart={"zh": "题" + str(i), "en": "Title " + str(i)}) for i in range(6)]
        rows[1]["chart"]["zh"] = rows[0]["chart"]["zh"]
        rows[1]["source"] = {"doi": "10.1038/s44161-025-00656-8"}
        rows[2]["source"] = {"paper_url": "https://www.nature.com/articles/s44161-025-00656-8#fig1"}
        rows[2]["chart"]["en"] = rows[3]["chart"]["en"]
        for i in (3, 4):
            rows[i]["resources"] = {"code": [{"name": "example.R", "sha256": "a" * 64}]}
        groups = intent._groups(rows)
        self.assertEqual([len(g) for g in groups], [5, 1])

    def test_training_is_reproducible_and_only_stores_hashed_features(self):
        rows = [dict(id=str(i), category=label, chart={"zh": title + str(i), "en": term + " " + str(i)})
                for i, (label, title, term) in enumerate([
                    ("heatmap", "热图", "heatmap"), ("tree", "树状图", "phylogeny")] * 8)]
        model, report = intent.train(rows)
        self.assertEqual((model, report), intent.train(list(reversed(rows))))
        self.assertEqual(report["titles"], 32)
        self.assertTrue(model["weights"])
        for key, values in model["weights"].items():
            self.assertRegex(key, "^[a-f0-9]{16}$")
            self.assertEqual(len(values), len(model["labels"]))
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            intent.train(rows + [rows[0]])

    def test_missing_or_incompatible_model_abstains(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(intent, "MODEL", Path(folder) / "missing.json"):
            self.assertIsNone(intent.suggest("heatmap"))
            intent.MODEL.write_text('{"version":"unknown"}')
            self.assertIsNone(intent.suggest("heatmap"))


if __name__ == "__main__":
    print(json.dumps({"named": probe(REQUESTS), "descriptive": probe(BRIEFS),
                      "ambiguous": len(AMBIGUOUS),
                      "rejected_ambiguous": sum(intent.suggest(q) is None for q in AMBIGUOUS)}, ensure_ascii=False))
    unittest.main()
