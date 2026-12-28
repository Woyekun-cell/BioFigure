import csv
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import plate_memory as plates


class PlateMemoryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        self.package = self.work / "package"
        self.package.mkdir()
        self.path = self.work / "profile" / "plate-memory.json"
        env = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.path.with_name("test.sqlite")),
                         BIOFIGURE_UPDATE_CHECK="off")
        env.start()
        self.addCleanup(env.stop)
        self.rows = []
        for name, panels in [("Fig02", [("上左", "物种树与家族扩缩", "tree", "Expansion"),
                                         ("下右", "蛋白模型分类", "alluvial", "Class")]),
                             ("S03", [("S3g", "物种树", "tree", "Node"),
                                      ("S3a", "通路富集", "sankey", "joint_q")])]:
            (self.package / (name + ".pdf")).write_bytes(b"%PDF-1.4\n")
            for pos, content, script, field in panels:
                table = pos + ".tsv"
                (self.package / table).write_text(f"sample\t{field}\nSECRET_DATA\t3\n", encoding="utf-8")
                (self.package / (script + ".R")).write_text('stop("do not run")')
                self.rows.append([pos, content, name + ".pdf", table, script + ".R", "assemble.py"])
        (self.package / "assemble.py").write_text("raise RuntimeError()")
        self.write_index()

    def write_index(self):
        with (self.package / "Index.tsv").open("w", encoding="utf-8-sig", newline="") as stream:
            writer = csv.writer(stream, delimiter="\t")
            writer.writerow(["分图位置", "内容", "终版PDF", "绘图输入", "绘图脚本", "拼版脚本"])
            writer.writerows(self.rows)

    def test_cli_and_local_lookup(self):
        self.assertEqual(plates.lookup("物种树"), [])
        subprocess.run([sys.executable, plates.__file__, "--learn", self.package, "--output", self.path],
                       cwd=self.work, check=True, capture_output=True)
        data = self.path.read_text(encoding="utf-8")
        self.assertNotIn("SECRET_DATA", data)
        self.assertNotIn("RuntimeError", data)
        self.assertNotIn(str(self.package), data)
        self.assertEqual(len(json.loads(data)["figures"]), 2)
        hits = plates.lookup("物种树、家族扩缩和冲积图", limit=1)
        self.assertEqual([hit["figure"] for hit in hits], ["Fig02"])
        self.assertEqual([p["position"] for p in hits[0]["panels"]], ["上左", "下右"])
        self.assertIn("alluvial", hits[0]["matched"])
        self.assertIn("家族扩缩", hits[0]["matched"])
        self.assertNotIn("族扩", hits[0]["matched"])
        self.assertEqual(plates.lookup("joint_q", self.path)[0]["figure"], "S03")
        self.assertEqual(plates.lookup("S03")[0]["panels"][0]["position"], "S3g")
        self.assertEqual(plates.lookup("请画一张复杂组图"), [])
        self.assertEqual(plates.lookup("物种树", limit=0), [])
        with self.assertRaises(FileExistsError):
            plates.save({}, self.path)
        self.assertEqual(self.path.read_text(encoding="utf-8"), data)

    def test_local_source_is_separate_and_never_executes_scripts(self):
        plates.save(plates.build(self.package), self.path)
        subprocess.run([sys.executable, plates.__file__, "--learn", self.package, "--output", self.path,
                        "--bind"], cwd=self.work, check=True, capture_output=True)
        self.assertEqual(self.path.with_suffix(".source").stat().st_mode & 0o777, 0o600)
        hit = plates.lookup("Fig02 物种树")[0]
        self.assertTrue(Path(hit["pdf"]).samefile(self.package/"Fig02.pdf"))
        self.assertIn("tree.R",hit["panels"][0]["scripts"])
        self.assertNotIn(str(self.package),self.path.read_text())
        (self.package/"Index.tsv").write_text("changed")
        self.assertNotIn("package",plates.lookup("Fig02 物种树")[0])

    def test_current_pdf_number_takes_priority_over_old_script_name(self):
        (self.package / "assemble_s03.py").write_text("raise RuntimeError()")
        self.rows[0][5] = "assemble_s03.py"
        self.write_index()
        plates.save(plates.build(self.package), self.path)
        for query in ("S03", "S3", "S03 物种树"):
            self.assertEqual([h["figure"] for h in plates.lookup(query)], ["S03"])

    def test_exclude_the_entire_incomplete_or_unsafe_plate(self):
        outside = self.work / "outside.tsv"
        outside.write_text("hidden\nSECRET_DATA\n")
        link = self.package / "leak.tsv"
        try:
            link.symlink_to(outside)
        except OSError:
            link = None
        bad_paths = [(3, "../outside.tsv"), (3, str(outside)), (3, "上左.tsv | missing.tsv"),
                     (4, "tree.R | missing.R"), (5, ""), (2, "missing.pdf")]
        if link:
            bad_paths.append((3, link.name))
        for column, value in bad_paths:
            with self.subTest(path=value):
                previous = self.rows[0][column]
                self.rows[0][column] = value
                self.write_index()
                self.rows[0][column] = previous
                index = plates.build(self.package)
                self.assertEqual([item["figure"] for item in index["figures"]], ["S03"])
                self.assertTrue(index["skipped"])

    def test_corrupt_or_wrong_version_is_not_used(self):
        self.path.parent.mkdir()
        for raw in ("{", "[]", '{"version":123,"figures":[]}'):
            self.path.write_text(raw)
            self.assertEqual(plates.lookup("物种树"), [])
