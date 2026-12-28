"""External checks of the advisory palette language model and its training."""
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import style_intent as model

# Second set of short requests, written after fitting and threshold development.
# These are simulated commands, not feedback supplied by users.
SHORT = (
    "我喜欢那种水蓝和薄荷糖的颜色", "像蛋糕店橱窗里的淡粉", "带点灰的冷调蓝绿行吗",
    "夏日饮料感，放两片柠檬", "来点偏紫的丁香花瓣", "很深的海色加暖暖的一点珊瑚",
    "给我一版浓绿树林的效果", "我喜欢青瓷的素净", "warm golden grain, end of summer",
    "沙地被落霞照成橙色", "想起小时候的彩色胶卷", "用瓦罐烧过后的红褐色",
    "配点带紫的葡萄酒色调", "把整体改成拿铁那样的颜色", "浓烈点，像宝石发亮",
    "橙配靛蓝，要醒目些", "我要游戏机那种霓虹感", "只突出一组红，其他都去色",
    "一张只用灰度的稿子", "色盲的朋友看起来能方便些",
)


def short_report():
    styles = model._read_styles()
    hits = baseline = 0
    absent, wrong = [], []
    for code, text in zip(model.CODES, SHORT):
        baseline += model._baseline(styles, text) == code
        ranked = model.suggest(text)
        if not ranked:
            absent.append(code)
        elif ranked[0]["style_code"] != code:
            wrong.append((code, ranked[0]["style_code"]))
        else:
            hits += 1
    return dict(total=len(SHORT), correct=hits, keyword_correct=baseline, abstained=absent, wrong=wrong)


class StyleIntentTests(unittest.TestCase):
    def test_fit_reproduces_committed_weights(self):
        params, report = model.train()
        self.assertEqual(params, json.loads(model.MODEL.read_bytes()))
        self.assertEqual(len(report["rounds"]), model.EPOCHS)
        self.assertGreater(report["saved_model"]["correct"], report["keyword_correct"])
        self.assertLessEqual(report["saved_model"]["false_offers"], report["keyword_false_offers"])
        for token in params["weights"]:
            self.assertRegex(token, "^[0-9a-f]{16}$")

    def test_library_coverage(self):
        for row in model._read_styles():
            for text in [row["label"], row["brief"]]:
                with self.subTest(text=text):
                    ranked = model.suggest(text)
                    self.assertEqual(ranked[0]["style_code"], row["style_code"])
                    self.assertLessEqual(len(ranked), 3)
                    self.assertEqual(ranked, sorted(ranked, key=lambda x: -x["score"]))
                    self.assertTrue(all(0 <= p["score"] <= 1 for p in ranked))

    def test_negative_clauses_and_abstentions(self):
        for text in (None, "", "xyzvqw", "不要樱花奶霜", "不要选B08", "no blue please",
                     "森林图", "红色渐变", "组一用 #ABCDEF", "统计图画置信区间", "B17"):
            self.assertEqual(model.suggest(text), [], text)
        for text, code in (("不要森林风，改成奶茶", "B14"), ("no neon, use wine velvet", "B13")):
            self.assertEqual(model.suggest(text)[0]["style_code"], code)
        with patch.object(model, "MODEL", ROOT / "missing-model.json"):
            self.assertEqual(model.suggest("日落"), [])

    def test_extra_probes_disjoint_from_training(self):
        self.assertEqual(len(SHORT), len(model.CODES))
        samples = dict(model._samples(model._read_styles()))
        for text in SHORT:
            self.assertNotIn(model._tokens(text), samples)


if __name__ == "__main__":
    print(json.dumps(short_report(), ensure_ascii=False))
    unittest.main()
