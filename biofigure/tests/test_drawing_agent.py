"""Public CLI regressions with synthetic data, offline previews and isolated profiles."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from PIL import Image, ImageColor

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "bin/biofigure"


class DrawingAgentTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name)
        self.db = self.work / "profile.sqlite"
        self.gallery = self.work / "gallery"
        self.gallery.mkdir()
        (self.gallery / "gallery.json").write_text('{"figures":[]}', encoding="utf-8")

    def cli(self, *args, db=None, error=False):
        env = dict(os.environ, BIOFIGURE_PERSONAL_DB=str(db or self.db), BIOFIGURE_UPDATE_CHECK="off",
                   BIOFIGURE_GALLERY_DIR=str(self.gallery), PYTHONDONTWRITEBYTECODE="1")
        result = subprocess.run([sys.executable, str(CLI), *map(str, args)], cwd=self.work, env=env,
                                capture_output=True, text=True, encoding="utf-8", timeout=120)
        if error:
            self.assertNotEqual(result.returncode, 0, result.stdout[:500])
            self.assertNotIn("Traceback", result.stderr)
            return result
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def plan(self, text, *args, db=None):
        result = self.cli("agent", "plan", "--request", text, *args, db=db)
        self.assertTrue(result["advisory_only"])
        self.assertFalse(result["render_authorized"])
        return result

    def test_linked_folder_prioritizes_a_plate_without_a_layout_keyword(self):
        tables = self.work/'linked'
        tables.mkdir()
        for name, header, data in [('counts','A\tB','2\t1'),('matrix','M1\tM2','3\t2'),
                                   ('bubble','A\tB','1\t0'),('effect','effect\tlower\tupper','0\t-1\t1')]:
            (tables/(name+'.tsv')).write_text(f'id\t{header}\n01\t{data}\n02\t{data}\n')
        d = self.plan('帮我看看这几张表，画成适合论文的图','--input',tables,'--no-preferences')
        self.assertEqual(d['family'],'multipanel')
        self.assertEqual(d['data']['layout'],'aligned')
        self.assertEqual(d['data']['shared_ids'],2)
        self.assertFalse(d['data']['verified_values'])
        self.assertEqual(len(d['composition']['unavailable']),4)
        self.assertFalse(d['composition']['references'])
        for q in ['只画表达热图','画一张物种树','不要组合图','单独画散点图','仅修改图例']:
            issue = self.cli('agent','plan','--request',q,'--input',tables,error=True)
            self.assertIn('单表',issue.stderr)
            self.assertNotIn('Is a directory',issue.stderr)
        (tables/'matrix.tsv').write_text('id\tM1\tM2\n01\t3\t2\n03\t4\t5\n')
        issue = self.cli('agent','plan','--request','画成论文图','--input',tables,error=True)
        self.assertIn('连接键',issue.stderr)

    def test_multi_evidence_plan_and_specific_requests(self):
        for q in ('物种树、拷贝数和表达量，帮我选图','同一批样本的转录组和代谢组怎么展示'):
            d = self.plan(q,'--no-preferences')
            self.assertEqual(d['family'],'multipanel')
            self.assertGreaterEqual(len(d['composition']['unavailable']),2)
        for q in ('物种树和拷贝数，只画拷贝数热图','表达量、丰度画一个散点图',
                  '物种树上标注基因拷贝数','只改热图的图例，别画组图','表达量和拷贝数不要整合'):
            self.assertNotIn('composition',self.plan(q,'--no-preferences'))
        self.assertEqual(self.plan('物种树、拷贝数和表达量','--family','matrix')['family'],'matrix')

    def feedback(self, task, text):
        return self.cli("agent", "feedback", "--family", "time-series", "--task", task, "--request", text)

    def test_mechanism_finish_only_follows_the_named_revision(self):
        family = ("--family","schematic-mechanism")
        plan = (*family,"--no-search","--task","cell-A")
        setting = "mechanism_finish=preserve_detail"
        save = ("agent","feedback",*family,"--task-only","--set")
        for task in ("cell-A","cell-A","cell-B","cell-C"):
            row = self.cli(*save,setting,"--task",task)
            self.assertEqual(row["task_only"],["mechanism_finish"])
            self.assertFalse(row["defaults"])
            self.assertFalse(row["accepted_artifact"])
        self.assertEqual(self.cli("feedback","audit")["style_events"],{"task":3})
        before = self.db.read_bytes()
        same = self.plan("继续修改机制图",*plan)
        self.assertEqual(same["task_id"],"cell-A")
        self.assertEqual(same["style"]["task"],{"mechanism_finish":"preserve_detail"})
        self.assertIn("质感", " ".join(same["needs_review"]))
        other = self.plan("继续修改机制图",*family,"--no-search","--task","other")
        self.assertFalse(other["style"]["task"])
        self.assertFalse(other["style"]["learned"])
        for q,flags in [("继续修改机制图",("--no-preferences",)),
                        ("只根据摘要盲画机制图",()),("改成纯线稿机制图",())]:
            row = self.plan(q,*plan,*flags)
            self.assertNotIn("preserve_detail",json.dumps(row))
            if "线稿" in q:
                self.assertIn("线稿",row["art_direction"])
        ref=self.work/"new.png"
        Image.new("RGB",(128,128),"white").save(ref)
        pinned=self.plan("按这张图改机制图",*plan,"--reference-image",ref)
        self.assertTrue(pinned["pinned"])
        self.assertNotIn("preserve_detail",json.dumps(pinned))
        self.assertEqual(self.db.read_bytes(),before)
        self.cli(*save,"mechanism_finish=reset","--task","cell-A")
        self.assertFalse(self.plan("继续修改机制图",*plan)["style"]["task"])
        self.assertEqual(self.cli("feedback","audit")["style_events"],{"task":2})

    def test_mechanism_finish_rejects_unscoped_and_cross_family_votes(self):
        for args in [("--family","matrix","--task-only"),("--family","schematic-mechanism")]:
            self.cli("agent","feedback",*args,"--task","a","--set","mechanism_finish=preserve_detail",error=True)
        self.assertFalse(self.db.exists())

    def test_unique_requests_revision_scope_and_read_only_fourth_plan(self):
        request = "低饱和，图例放右边。P < 0.05"
        first = self.feedback("one", request)
        self.assertEqual(first["recorded"], {"palette_tone": "muted", "legend_position": "right"})
        self.assertFalse(first["accepted_artifact"])
        self.assertEqual(self.feedback("one", request)["votes"]["palette_tone"]["muted"]["request"], 1)
        self.assertEqual(self.feedback("two", request)["defaults"], {})
        third = self.feedback("three", request)
        self.assertEqual(third["defaults"], first["recorded"])
        before = self.db.read_bytes()
        args = ("--family", "time-series", "--no-search", "--levels", "Control", "Exposure")
        fourth = self.plan("画两组变化趋势", *args, "--task", "four")
        self.assertEqual(fourth["style"]["learned"], first["recorded"])
        self.assertEqual(fourth["palette_decision"]["preferences_used"]["palette_tone"], "muted")
        self.assertEqual(fourth["palette_decision"]["filters"]["tone"], "muted")
        override = self.plan("明快色彩", *args)
        self.assertEqual(override["palette_decision"]["filters"]["tone"], "vivid")
        self.assertNotIn("palette_tone", override["style"]["learned"])
        self.assertFalse(self.plan("箱线图", "--no-search")["style"]["learned"])
        self.assertFalse(self.plan("时序图", "--no-preferences", "--no-search")["style"]["learned"])
        other = self.work / "second.sqlite"
        self.assertFalse(self.plan("时序图", "--no-search", db=other)["style"]["learned"])
        self.assertFalse(other.exists())
        self.assertEqual(self.db.read_bytes(), before)
        revised = self.feedback("three", "鲜艳，图例放底部")
        self.assertEqual(revised["defaults"], {})
        self.assertEqual(revised["votes"]["palette_tone"]["muted"]["request"], 2)
        self.assertFalse(self.plan("时序图", "--no-search")["style"]["learned"])

    def test_statistics_cannot_be_stored_as_visual_feedback(self):
        for flags in (("--request", "用配对 t 检验，显著性阈值 0.05"),
                      ("--request", "柔和色调", "--set", "p_value=0.05")):
            self.cli("agent", "feedback", "--task", "one", "--family", "distribution", *flags, error=True)
        self.assertFalse(self.db.exists())

    def test_missing_inputs_are_review_items_not_render_permission(self):
        result = self.plan("帮我画时序图", "--no-search")
        self.assertNotIn("data", result)
        self.assertTrue(result["needs_review"])
        self.assertIsNone(result.get("chart_hint"))
        self.assertFalse(self.db.exists())
        self.cli("agent", "plan", "--request", "时序图", "--time", "hour", error=True)

    def test_repeated_sampling_and_conflicting_units(self):
        table = self.work / "trial.csv"
        rows = "id,arm,hour,response\na,C,0,0\na,C,6,4\nb,E,0,3\nb,E,6,5\n"
        table.write_text(rows, encoding="utf-8")
        args = ("--input", table, "--group", "arm", "--time", "hour", "--unit", "id",
                "--value", "response", "--color-by", "arm", "--no-search", "--sampling")
        report = self.plan("比较时间响应", *args, "repeated")
        self.assertEqual(report["design"]["recommended"], "unit-linked-points")
        self.assertEqual(report["data"]["rows"], 4)
        self.assertFalse(report["data"]["missing"])
        self.assertEqual(set(report["palette_decision"]["mapping"]), {"C", "E"})
        conflict = self.plan("比较时间响应", *args, "independent")
        self.assertEqual(conflict["design"]["status"], "needs_context")
        self.assertIsNone(conflict["design"]["recommended"])
        self.assertTrue(conflict["needs_review"])
        table.write_text(rows + "a,C,6,9\n", encoding="utf-8")
        duplicate = self.plan("比较时间响应", *args, "repeated")
        self.assertEqual(duplicate["design"]["status"], "needs_context")
        self.assertTrue(duplicate["needs_review"])
        volcano = self.plan("基因表达火山图", "--input", table, "--no-search")
        self.assertIn("效应量", " ".join(volcano["needs_review"]))
        self.assertFalse(self.db.exists())

    def test_selected_id_never_gets_replaced_by_the_text_query(self):
        cards = []
        for ident, title, color in (("chosen", "分组箱线图", "blue"), ("other", "表达热图", "red")):
            name = ident + ".png"
            Image.new("RGB", (12, 12), color).save(self.gallery / name)
            cards.append(dict(id=ident, chart={"zh": title}, image=name, thumbnail=name,
                              resources={"code": [], "data": []}))
        (self.gallery / "gallery.json").write_text(json.dumps({"figures": cards}), encoding="utf-8")
        request = "使用指定图卡，数据来自上次的表达热图"
        choice = self.plan(request, "--case-id", "chosen")
        self.assertEqual([r["gallery_id"] for r in choice["references"]], ["chosen"])
        self.assertIsNone(choice.get("chart_hint"))
        missing = self.plan(request, "--case-id", "unavailable")
        self.assertFalse(missing.get("references"))
        self.assertTrue(missing["needs_review"])
        self.assertFalse(self.db.exists())

    @unittest.skipUnless(shutil.which("Rscript"), "the bundled preview requires Rscript")
    def test_learned_colors_reach_actual_time_preview_without_new_votes(self):
        for task in ("a", "b", "c"):
            self.feedback(task, "柔和多色相，图例放右边")
        before = self.db.read_bytes()
        fourth = self.plan("时序图", "--input", ROOT / "examples/personal-time-response/plot_data.csv",
                           "--value", "value", "--time", "time", "--unit", "subject_id",
                           "--group", "group", "--sampling", "repeated", "--color-by", "group",
                           "--task", "d", "--no-search")
        self.assertEqual(fourth["palette_decision"]["preferences_used"]["palette_tone"], "muted")
        plan = self.work / "plan.json"
        plan.write_text(json.dumps(fourth), encoding="utf-8")
        out = self.work / "preview"
        report = self.cli("preview-time", out, "--palette", plan, "--task-id", "d")
        expected = fourth["palette_decision"]["mapping"]
        self.assertEqual(report["group_colors"], expected)
        self.assertEqual(report["visual_style"]["legend_position"], "right")
        self.assertEqual(report["style_origins"]["legend_position"], "learned")
        self.assertEqual(self.db.read_bytes(), before)
        self.assertIsNone(report["gallery_id"])
        checks = json.loads((out / "checks.json").read_bytes())
        for name in ("preview.png", "preview.pdf"):
            self.assertEqual(hashlib.sha256((out / name).read_bytes()).hexdigest(), checks["files"][name])
        with Image.open(out / "preview.png") as image:
            colors = image.convert("RGB").getcolors(maxcolors=image.width * image.height)
        for hex_color in expected.values():
            # PDF colour quantization and raster rounding may differ by one channel value.
            rgb = ImageColor.getrgb(hex_color)
            matches = sum(n for n, pixel in colors if max(abs(a-b) for a, b in zip(rgb, pixel)) <= 1)
            self.assertGreater(matches, 20, hex_color)

    def test_prepare_binds_palette_request_and_rejects_invalid_constraints(self):
        request = dict(reference_mode="reference-guided", figure_task="marker-expression-across-cell-types",
                       figure_family="single-cell", data_shape="genes by cells with pct and average expression",
                       primary_domain="single-cell-spatial", primary_role="discovery", backend="R",
                       deliverable="quick-png")
        path, receipt = self.work / "request.yaml", self.work / "receipt.json"
        palette = dict(kind="categorical", levels=["Control", "Exposure"], locked={"Control": "#336699"})
        path.write_text(json.dumps(dict(request, palette_request=palette)), encoding="utf-8")
        self.cli("prepare", path, "--output", receipt)
        ready = json.loads(receipt.read_bytes())
        self.assertEqual(ready["status"], "PREFLIGHT_COMPLETE")
        self.assertIn("BLOCKED", ready["code_gate"])
        self.assertEqual(ready["palette_decision"]["mapping"]["Control"], "#336699")
        for rel in ("scripts/palette_select.py", "scripts/palette_check.py", "palettes/palette-library.yaml"):
            self.assertEqual(ready["source_hashes"][rel], hashlib.sha256((ROOT / rel).read_bytes()).hexdigest())
        for invalid in (dict(palette, levels=["Control", "Control"]), dict(palette, preferences={"p": 0.05})):
            path.write_text(json.dumps(dict(request, palette_request=invalid)), encoding="utf-8")
            self.cli("prepare", path, "--output", receipt, error=True)
            rejected = json.loads(receipt.read_bytes())
            self.assertEqual(rejected["status"], "INVALID_REQUEST")
            self.assertEqual(rejected["code_gate"], "BLOCKED")
            self.assertNotIn("palette_decision", rejected)
        self.assertFalse(self.db.exists())


if __name__ == "__main__":
    unittest.main()
