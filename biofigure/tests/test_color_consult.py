"""Public color consultation from a separate directory with a throwaway profile."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))


class ColorConsultTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.work = Path(work.name)
        self.db = self.work / "private.sqlite"
        self.history = self.work / "private.sqlite.colors.sqlite"
        self.previous = self.work / "first.json"

    def cli(self, *argv, raw=False, error=False, action="colors"):
        env = dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.db), BIOFIGURE_UPDATE_CHECK="off",
                   BIOFIGURE_COLOR_HISTORY="on", PYTHONDONTWRITEBYTECODE="1")
        env.setdefault("MPLCONFIGDIR", str(self.work / "mpl"))
        cmd = [sys.executable, str(ROOT / "bin/biofigure"), "agent", action, *map(str, argv)]
        if not raw and action == "colors":
            cmd.append("--json")
        result = subprocess.run(cmd, cwd=self.work, env=env, text=True, capture_output=True, timeout=90)
        if error:
            self.assertNotEqual(result.returncode, 0)
            self.assertNotIn("Traceback", result.stderr)
            return result.stderr
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout if raw else json.loads(result.stdout)

    def test_explicitly_no_gradient(self):
        result = self.cli("--request","表达量只按组别分色，不要渐变","--levels","对照","处理")
        self.assertNotIn("gradients",result)

    def test_catalog_plain_and_defaults(self):
        catalog = self.cli("--list")
        self.assertEqual([row["style_code"] for row in catalog["styles"]],
                         [f"B{i:02}" for i in range(1, 21)])
        self.assertTrue(all(len(row["colors"]) == 6 for row in catalog["styles"]))
        self.assertIn("B14 深棕·浅棕·棕", self.cli("--request", "奶茶色调", raw=True))
        offer = self.cli("--no-preferences")
        self.assertFalse(offer["render_authorized"])
        self.assertTrue(offer["palette_decision"]["simulated_levels"])
        self.assertIn("模拟", offer["reply"])
        self.assertEqual(offer["palette_decision"]["levels"], list("ABCDE"))
        self.assertEqual(offer["palette_decision"]["mark"], "stack")
        self.assertFalse(self.history.exists() or self.db.exists())

    def test_scientific_names_aliases_and_true_label_colors(self):
        result = self.cli("--request","紫藤花园","--levels","对照","处理","恢复")
        self.assertIn("B05 紫·浅橙·浅蓝",result["reply"])
        self.assertIn("对照 #9274C8",result["reply"])
        self.assertNotIn("紫藤花园",json.dumps(result,ensure_ascii=False))
        catalog = self.cli("--list")
        self.assertNotIn("青瓷竹影",catalog["reply"])
        self.assertEqual(len(catalog["gradients"]),12)
        self.assertEqual([r["code"] for r in self.cli("--request","用渐变")["gradients"]],
                         [f"G{i:02d}" for i in range(1,13)])

    def test_plate_colors_are_not_unrelated_discrete_groups(self):
        data = self.cli("--request","银鲳组合图，家族扩缩、拷贝数、表达量","--no-search",action="plan")
        self.assertEqual({x["code"] for x in data["color_guide"]["gradients"]},{"G01","G02","G03","G04"})
        data = self.cli("--request","组图，分类 B05，表达 G01，标准分数 G05","--levels","A","B","C")
        self.assertEqual(data["palette_decision"]["style_code"],"B05")
        self.assertEqual([x["code"] for x in data["gradients"]],["G01","G05"])
        self.assertFalse(self.db.exists() or self.history.exists())

    def test_gradient_reference_and_no_invented_numeric_bounds(self):
        informal = self.cli("--request","表达量用什么渐变")
        self.assertNotIn("palette_decision",informal)
        self.assertEqual(informal["gradients"][0]["code"],"G01")
        first = self.cli("--request","家族拷贝数","--limits","0","81")["palette_decision"]
        self.assertEqual(first["palette_id"],"bf-g02")
        self.assertEqual(first["endpoints"],["#F5F8F9","#241435"])
        for i in (5,6):
            self.cli("--request",f"G0{i}","--limits","-3","3",error=True)
        scale = self.cli("--request","表达热图按行标准化","--limits","-1","3","--center","0")["palette_decision"]
        self.assertEqual(scale["palette_id"],"bf-g05")
        self.assertEqual(scale["stops"][128],"#F9F5EF")
        self.assertEqual(self.cli("--request","拷贝数净变化")["gradients"][0]["code"],"G06")
        self.assertNotIn("G01",self.cli("--request","样本G01和样本G02，按B08画")["reply"])

    def test_scientific_scale_aliases_and_direction(self):
        from scientific_palette import gradients, scale_mentions
        from palette_select import choose
        rows = gradients()
        self.assertEqual(len({tuple(g['stops']) for g in rows}),12)
        self.assertEqual(sum(g['kind']=='sequential' for g in rows),8)
        terms = ('富集强度','细胞密度','拟时序','荧光强度','相关系数','相对基线偏差')
        hues = ('黄橙红','粉紫','紫绿黄','黑紫黄','橙紫','棕青绿')
        for g, term, hue in zip(rows[6:],terms,hues):
            div = g['kind']=='diverging'
            for q in (term,g['scheme'].swapcase(),g['label']+'渐变',hue+'渐变'):
                with self.subTest(q=q):
                    d = choose(kind=g['kind'], limits=[-1,2] if div else [0,1],
                               center=0 if div else None, request=q)
                    self.assertEqual(d['scale_code'],g['code'])
                    self.assertEqual(d['endpoints'],[g['stops'][0],g['stops'][-1]])
                    if div:
                        self.assertEqual(d['stops'][128],g['stops'][len(g['stops'])//2])
        self.assertEqual(list(scale_mentions("样本 G12、基因 G09、viridis-10、viridis-magma、粉紫分组")),[])
        self.assertIn('G12',self.cli("--request","渐变用 G13",error=True))

    def test_named_ramp_comparison_and_replay(self):
        first = self.cli("--request","比较 G07、viridis、magma","--limits","0","1",
                         "--output",self.previous)["palette_decision"]
        self.assertEqual([r["scale_code"] for r in [first,*first["alternatives"]]],["G07","G09","G10"])
        again = self.cli("--request","选第二套","--previous",self.previous)["palette_decision"]
        self.assertEqual((again["palette_id"],again["endpoints"]),("bf-g09",["#440154","#FDE725"]))
        for code in ("PuOr","G12"):
            self.cli("--request",code,"--limits","-1","2",error=True)
        self.cli("--request","G07 和 G12","--limits","-1","2",error=True)
        d = self.cli("--palette-id","BrBG","--limits","-1","2","--center","0")["palette_decision"]
        self.assertEqual(d["stops"][128],"#F5F5F5")

    def test_named_comparison_restore_and_seen(self):
        first = self.cli("--request", "对照=#345678，比较 B06、青瓷竹影、B12",
                         "--levels", "对照", "处理", "重复", "--output", self.previous)
        decision = json.loads(self.previous.read_text())
        self.assertEqual(first["palette_decision"], decision)
        self.assertFalse(decision["simulated_levels"])
        self.assertEqual(decision["seen"], ["bf-b06", "bf-b08", "bf-b12"])
        self.assertTrue(all(x["mapping"]["对照"] == "#345678" for x in [decision, *decision["alternatives"]]))
        picked = self.work / "picked.json"
        restored = self.cli("--previous", self.previous, "--request", "用上一轮第二套",
                            "--output", picked)["palette_decision"]
        self.assertEqual(restored["style_code"], "B08")
        self.assertEqual(restored["mapping"], decision["alternatives"][0]["mapping"])
        retry = self.cli("--previous", picked, "--request", "换一批")["palette_decision"]
        self.assertEqual(retry["locked"], {"对照": "#345678"})
        self.assertNotEqual(retry["mapping"], restored["mapping"])
        output = self.work / "second.json"
        second = self.cli("--previous", self.previous, "--request", "换一批", "--output", output)["palette_decision"]
        self.assertEqual(second["locked"]["对照"], "#345678")
        third = self.cli("--previous", output, "--request", "换一批")["palette_decision"]
        self.assertEqual(len(set(third["seen"])), 9)
        self.assertEqual(len(third["seen"]), 9)
        self.assertFalse(self.history.exists() or self.db.exists())

    def test_diverging_and_full_json_selection(self):
        first = self.cli("--kind", "diverging", "--limits", "-1", "3", "--center", "0")
        self.assertIn("以 0 为中心", first["reply"])
        self.assertNotIn("模拟类别", first["reply"])
        self.previous.write_text(json.dumps(first))
        restored = self.cli("--previous", self.previous, "--request", "选第2套")["palette_decision"]
        self.assertEqual(restored["palette_id"], first["palette_decision"]["alternatives"][0]["palette_id"])
        self.assertEqual(restored["limits"], [-1, 3])
        self.assertEqual(restored["center"], 0)

    def test_next_page_preserves_explicit_brief(self):
        self.cli("--request", "低饱和，不要红色，禁用 B08", "--output", self.previous)
        second=self.cli("--previous",self.previous,"--request","换一批")["palette_decision"]
        self.assertEqual(second["explicit"]["palette_tone"],"muted")
        self.assertEqual(second["filters"]["avoid"],["red"])
        self.assertIn("bf-b08",second["filters"]["exclude"])

    def test_rejections_and_no_overwrite(self):
        first = self.cli("--request", "不要 B06，改成 B08", "--output", self.previous)
        self.assertEqual(first["palette_decision"]["style_code"], "B08")
        saved = self.previous.read_bytes()
        image = self.work / "not-created.png"
        self.cli("--preview", image, "--output", self.previous, error=True)
        self.assertFalse(image.exists())
        self.assertEqual(self.previous.read_bytes(), saved)
        self.cli("--previous", self.previous, "--request", "选第二套", error=True)
        self.cli("--request", "选上一轮第二套", error=True)
        self.cli("--request", "B01 B02 B03 B04", error=True)
        self.cli("--request", "B06", "--levels", *list("ABCDEFG"), error=True)
        self.cli("--request", "B06 B12", "--palette-id", "B17", error=True)
        self.assertFalse(self.history.exists() or self.db.exists())

    @unittest.skipUnless(importlib.util.find_spec("matplotlib") or
                         (ROOT.parent / ".biofigure-gallery-venv/bin/python").exists(), "requires matplotlib")
    def test_only_preview_registers_candidates_and_exact_colors(self):
        from PIL import Image, ImageColor
        preview = self.work / "colors.png"
        data = self.cli("--request", "B06 B08 B12", "--preview", preview, "--task", "try")
        self.assertEqual(len(data["candidate_ids"]), 3)
        self.assertTrue(self.history.is_file())
        self.assertFalse(self.db.exists())
        options = data["palette_decision"]
        with Image.open(preview) as picture:
            colors = {rgb for _, rgb in picture.convert("RGB").getcolors(picture.width * picture.height)}
            for item in [options, *options["alternatives"]]:
                self.assertTrue(all(ImageColor.getrgb(code) in colors for code in item["mapping"].values()))
        candidates = self.cli("--family", "composition", action="candidates")["candidates"]
        self.assertEqual({item["id"] for item in candidates}, set(data["candidate_ids"]))
        self.assertTrue(all(item["rating"] == "candidate" for item in candidates))


if __name__ == "__main__":
    unittest.main()
