"""Readable reference choices use existing gallery images, without drawing."""
import importlib
from contextlib import closing
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))


class GalleryReferenceCardsTests(unittest.TestCase):
    def setUp(self):
        self.m = importlib.import_module("find_figure_reference")
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)
        self.site = self.base / "gallery with spaces"
        self.site.mkdir()
        self.profile = self.base / "private/personal.sqlite"
        self.env = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.profile),
                              BIOFIGURE_GALLERY_DIR=str(self.site))
        self.env.start()
        self.addCleanup(self.env.stop)
        self.rows = []

    def add(self, ident, title, color, *, simulated=False, image=None):
        relative = image or f"assets/{ident}.png"
        if image is None:
            path = self.site / relative
            path.parent.mkdir(exist_ok=True)
            Image.new("RGB", (30, 24), color).save(path)
        row = {"id": ident, "title": {"zh": title, "en": title},
               "chart": {"zh": title, "en": title}, "intro": {"zh": "示例数据"},
               "category": "heatmap", "categories": ["heatmap"],
               "image": relative, "thumbnail": relative, "simulated": simulated,
               "resources": {"code": [], "data": []}}
        self.rows.append(row)
        return row

    def save(self):
        (self.site / "gallery.json").write_text(json.dumps({"figures": self.rows}), encoding="utf-8")

    def test_batch_order_equivalence_and_no_selection(self):
        from gallery_reference_cards import gallery_batch, gallery_cards
        self.add('one', '上三角相关矩阵', 'red')
        self.add('two', '热图', 'blue')
        self.save()
        qs=['热图', '找不到xyz987', '样本表达矩阵热图', '上三角相关矩阵', '热图']
        expected=[gallery_cards(q, directory=self.site) for q in qs]
        with patch('gallery_reference_cards.collect', wraps=importlib.import_module('gallery_sources').collect) as resolve:
            results=gallery_batch(qs, directory=self.site)
            resolve.assert_called_once()
        self.assertEqual(results,expected)
        results[0]['results'][0]['matched'].append('mutated')
        self.assertEqual(results[-1],expected[-1])
        cmd=[sys.executable, str(ROOT/'bin/biofigure'), 'find', '--cards', '--offline',
             '--gallery-dir', str(self.site), *[v for q in qs for v in ('--query',q)]]
        self.assertEqual(json.loads(subprocess.check_output(cmd)),expected)
        for flags in (['--case-id','one'],['--inventory'],['--handoff'],['--query','']):
            self.assertEqual(subprocess.run(cmd+flags,capture_output=True).returncode,2)

    def test_cards_cli_preserves_explicit_offline_and_profile_default(self):
        for options in ([], ["--offline"], ["--refresh"]):
            argv = ["find", "--cards", "--inventory", *options]
            with self.subTest(options=options), patch.object(sys, "argv", argv), \
                    patch.object(self.m, "gallery_cards", return_value={"results": [{}]}) as cards, patch("builtins.print"):
                self.assertEqual(self.m.main(), 0)
                self.assertIs(cards.call_args.kwargs["offline"], True if "--offline" in options else None)
                self.assertEqual(cards.call_args.kwargs["refresh"], "--refresh" in options)

    def test_draft_case_lookup_does_not_download_selected_files(self):
        import draft_figure
        argv = ["draft", "input.tsv", "--query", "热图", "--case-id", "chosen", "--plan"]
        result = {"results": [{"personal": True}]}
        with patch.object(sys, "argv", argv), patch.object(draft_figure, "profile", return_value={}), \
                patch.object(draft_figure, "gallery_cards", return_value=result) as cards, patch("builtins.print"):
            self.assertEqual(draft_figure.main(), 0)
            self.assertTrue(cards.call_args.kwargs["offline"])

    def test_rejected_reference_is_not_recommended_but_explicit_id_opens(self):
        import personal_style
        self.add("keep", "相关性热图", "red")
        self.add("refused", "相关性气泡热图", "green")
        self.save()
        db = personal_style.connect(self.profile)
        personal_style.reject(db, "refused", "不要这种")
        db.close()
        cards = self.m.gallery_cards("相关性热图", directory=self.site)["results"]
        self.assertNotIn("refused", [card["gallery_id"] for card in cards])
        opened = self.m.gallery_cards("相关性气泡热图", case_id="refused", directory=self.site)["results"]
        self.assertEqual(opened[0]["gallery_id"], "refused")
        self.assertTrue(opened[0]["rejected"])

    def test_only_previewable_distinct_gallery_structures_are_choices(self):
        self.add("plain", "相关性热图", "red")
        self.add("recolored", "相关性热图", "blue")
        self.add("same-pixels", "相关性气泡热图", "red")
        self.add("bubble", "相关性气泡热图", "green")
        self.add("triangle", "上三角相关性热图", "purple")
        self.add("missing", "相关性热图", "white", image="assets/missing.png")
        self.add("unsafe", "相关性热图", "white", image="../outside.png")
        self.add("unrelated", "火山图", "black")
        self.save()
        before = {p: p.read_bytes() for p in self.site.rglob("*") if p.is_file()}
        with patch.object(self.m, "load_catalog", side_effect=AssertionError("full archive read")):
            result = self.m.gallery_cards("相关性热图", directory=self.site)
        cards = result["results"]
        self.assertEqual(len(cards), 3)
        self.assertEqual(len({tuple(card["structure"]) for card in cards}), 3)
        self.assertEqual(len({card["preview_sha256"] for card in cards}), 3)
        self.assertFalse({"missing", "unsafe", "unrelated"} & {c["gallery_id"] for c in cards})
        self.assertTrue(all(Path(c["preview"]).is_file() for c in cards))
        self.assertEqual(result["next_action"], "await-user-selection")
        self.assertEqual(before, {p: p.read_bytes() for p in self.site.rglob("*") if p.is_file()})
        self.assertFalse(self.profile.exists())

    def test_real_data_wins_equal_matches_and_duplicates_are_not_backfilled(self):
        self.add("a-sim", "相关性热图", "blue", simulated=True)
        self.add("z-real", "相关性热图", "red")
        self.save()
        result = self.m.gallery_cards("相关性热图", directory=self.site)
        self.assertEqual([c["gallery_id"] for c in result["results"]], ["z-real"])
        self.assertTrue(result["results"][0]["recommended"])
        self.assertEqual(self.m.gallery_cards("不匹配 xyz987", directory=self.site)["results"], [])

    def test_explicit_chart_geometry_beats_incidental_related_statistics(self):
        incidental = self.add("incidental", "年龄轨迹与相关性", "green")
        incidental["intro"] = {"zh": "相关性热图与组成数据"}
        self.add("matrix", "三角相关热图", "red")
        self.save()
        result = self.m.gallery_cards("相关性热图", directory=self.site)
        self.assertEqual(result["results"][0]["gallery_id"], "matrix")

    def test_temporal_correlation_prioritizes_combined_geometry(self):
        mixed = self.add("combined", "三角矩阵与轨迹热图", "red")
        mixed["intro"] = {"zh": "左侧拟合轨迹，右侧上下三角展示不同关联指标",
                          "en": "Upper triangle shows Spearman correlation"}
        self.add("association-only", "双分组相关热图", "blue")
        self.add("time-only", "时序热图", "green")
        self.save()
        for query in ("时序相关性热图", "time course correlation heatmap"):
            with self.subTest(query=query):
                result = self.m.gallery_cards(query, directory=self.site)["results"]
                self.assertEqual(result[0]["gallery_id"], "combined")
                self.assertTrue(any("访视" in value for value in result[0]["required_inputs"]))

    def test_cluster_outlines_are_not_hierarchical_clustering(self):
        row = self.add("embedding", "黑色轮廓与分时着色 UMAP", "red")
        row["chart"]["en"] = "UMAP with cluster outlines and harvest day colours"
        row["category"] = "scatter"
        self.add("clustered", "双向聚类热图", "blue")
        self.save()
        card = self.m.gallery_cards("UMAP", directory=self.site)["results"][0]
        self.assertNotIn("clustered", card["structure"])
        self.assertTrue(any("坐标" in x for x in card["required_inputs"]))
        self.assertFalse(any("聚类树" in x for x in card["required_inputs"]))
        heatmap = self.m.gallery_cards("热图", directory=self.site)["results"][0]
        self.assertTrue(any("聚类树" in x for x in heatmap["required_inputs"]))

    def test_bilingual_geometry_and_qualified_volcano_fallback(self):
        row = self.add("intersection", "六集合交集", "green")
        row["chart"]["en"] = "Six-set Venn diagram"
        self.add("volcano", "多组火山图", "red")
        self.add("bubble", "富集气泡图", "blue")
        self.save()
        for query in ("韦恩图", "Venn"):
            card = self.m.gallery_cards(query, directory=self.site)["results"][0]
            self.assertEqual(card["gallery_id"], "intersection")
        for query in ("基因表达火山图", "gene expression volcano plot"):
            card = self.m.gallery_cards(query, directory=self.site)["results"][0]
            self.assertEqual(card["gallery_id"], "volcano")
            self.assertTrue(any("差异分析" in x and "表达矩阵" in x for x in card["required_inputs"]))
            self.assertTrue(any("布局参考" in x for x in card["required_inputs"]))
        self.assertFalse(self.m.gallery_cards("表达气泡图", directory=self.site)["results"])
        self.assertFalse(self.m.gallery_cards("富集火山图", directory=self.site)["results"])

    def test_sankey_stacked_bar_matches_alluvial_composition(self):
        row = self.add("composition", "流向与堆积组成图", "blue")
        row["chart"]["en"] = "Alluvial composition plot"
        self.add("plain", "多组学桑基图", "green")
        self.save()
        for query in ("sankey 堆叠柱状图", "Sankey stacked bar"):
            results = self.m.gallery_cards(query, directory=self.site)["results"]
            self.assertEqual([c["gallery_id"] for c in results], ["composition"])

    def test_current_profile_star_breaks_comparable_matches_without_importing_unrelated_figures(self):
        from personal_style import connect
        self.add("a-catalog", "相关性热图", "red")
        self.add("z-star", "相关性热图", "blue")
        self.add("volcano-star", "火山图", "green")
        self.save()
        with closing(connect(self.profile)) as db, db:
            for ident in ("z-star", "volcano-star"):
                db.execute("INSERT INTO figures(id,title,image,family,starred) VALUES(?,?,?,?,1)",
                           (ident, ident, str(self.site / f"assets/{ident}.png"), "matrix"))
        result = self.m.gallery_cards("相关性热图")
        self.assertEqual([card["gallery_id"] for card in result["results"]], ["z-star"])
        self.assertIn("（已星标）（推荐）", self.m.format_gallery_cards(result))
        isolated = self.m.gallery_cards("相关性热图", directory=self.site)
        self.assertEqual([card["gallery_id"] for card in isolated["results"]], ["a-catalog"])
        self.assertFalse(isolated["results"][0]["starred"])

    def test_explicit_directory_never_falls_back_and_type_filter_stays_honest(self):
        self.add("chosen", "相关性热图", "red")
        self.save()
        with self.assertRaisesRegex(ValueError, "missing"):
            self.m.gallery_cards("热图", directory=self.base / "absent")
        self.assertEqual(self.m.gallery_cards("热图", directory=self.site, category="森林图")["results"], [])
        with self.assertRaisesRegex(ValueError, "between 1 and 3"):
            self.m.gallery_cards("热图", directory=self.site, limit=4)

    def test_sample_expression_matrix_choices_exclude_extra_statistics_in_both_languages(self):
        self.add("forest", "森林图与差异基因表达热图", "red")
        self.add("correlations", "相关性因子分面表达热图", "blue")
        bubble = self.add("bubble", "带聚类树的气泡热图", "black")
        bubble["intro"] = {"zh": "气泡面积表示表达细胞比例，颜色为平均表达。"}
        self.add("annotation", "样本注释热图（分组内聚类）", "green", simulated=True)
        self.add("clustering", "双向聚类热图", "purple", simulated=True)
        self.add("modules", "模块表达注释热图", "orange", simulated=True)
        self.add("circular", "环形聚类热图", "yellow", simulated=True)
        self.add("species-tree", "环形系统发育树与环形热图", "gray")
        self.add("sets", "环形热图与集合交叠", "navy")
        self.save()
        for query in ("热图 标准化 蛋白表达矩阵 样本分组",
                      "heatmap normalized protein expression matrix sample groups",
                      "heatmap protein expression samples group clustered standardized"):
            with self.subTest(query=query):
                result = self.m.gallery_cards(query, directory=self.site)
                ids = [c["gallery_id"] for c in result["results"]]
                self.assertEqual(set(ids), {"annotation", "clustering", "modules"})
                self.assertEqual(ids[0], "annotation")
                module = next(c for c in result["results"] if c["gallery_id"] == "modules")
                self.assertTrue(any("模块" in value for value in module["required_inputs"]))
                self.assertIn("可迁移层", self.m.format_gallery_cards(result))
        explicit = self.m.gallery_cards("热图 森林 差异表达", directory=self.site)
        forest = next(c for c in explicit["results"] if c["gallery_id"] == "forest")
        self.assertTrue(any("置信区间" in value for value in forest["required_inputs"]))
        for query in ("样本表达矩阵与分组，画环形热图", "sample expression matrix, grouped circular heatmap"):
            explicit = self.m.gallery_cards(query, directory=self.site)
            self.assertEqual([card["gallery_id"] for card in explicit["results"]], ["circular"])
            self.assertTrue(any("布局参考" in text for text in explicit["results"][0]["required_inputs"]))

    def test_explicit_gallery_id_lookup_exposes_existing_resources_only_after_selection(self):
        row = self.add("chosen", "相关性热图", "red")
        script = self.site / "resources/draw.R"
        script.parent.mkdir()
        script.write_text("# fixture")
        row["resources"]["code"] = [{"name": "draw.R", "url": "resources/draw.R"},
                                      {"name": "private", "url": "../private.R"}]
        row["resources"]["data"] = [{"name": "source", "url": "https://example.test/source.csv"}]
        self.save()
        normal = self.m.gallery_cards("热图", directory=self.site)["results"][0]
        self.assertNotIn("resources", normal)
        result = self.m.gallery_cards("", directory=self.site, case_id="chosen")
        self.assertEqual(result["id_namespace"], "gallery")
        selected = result["results"][0]
        self.assertEqual(selected["resources"]["code"], [str(script.resolve())])
        self.assertEqual(selected["resources"]["data"], ["https://example.test/source.csv"])
        self.assertIsNone(selected["source"])
        with self.assertRaisesRegex(ValueError, "unknown gallery"):
            self.m.gallery_cards("", directory=self.site, case_id="SCICASE-024")

    def test_reuse_dir_pairs_only_selected_code_and_tables_without_execution(self):
        row = self.add("picked", "配对点图", "blue")
        row["source"] = {"paper_url": "https://example.test/unused-paper"}
        self.add("other", "散点图", "red")
        for kind, name, contents in [("code", "draw.R", "stop('never run')"), ("data", "pairs.csv", "id,x\na,2\n")]:
            (self.site / name).write_text(contents)
            row["resources"][kind].append({"url": name})
        self.save()
        with (patch("gallery_reference_cards.rank_catalog", side_effect=AssertionError("unexpected reranking")),
              patch("gallery_cache.urlopen", side_effect=AssertionError("unexpected download"))):
            result = self.m.gallery_cards("", case_id="picked", offline=True)
        self.assertEqual((result["indexed_records"], result["candidate_records"]), (2, 1))
        self.assertEqual(result["results"][0]["gallery_id"], "picked")
        cmd = [str(ROOT / "bin/biofigure"), "find", "--cards", "--case-id", "picked",
               "--offline", "--handoff", "--reuse-dir", "copy"]
        def run():
            return subprocess.run(cmd, cwd=self.base, text=True, capture_output=True)
        from personal_style import recent_cards
        self.assertEqual(recent_cards(self.profile), [])
        first = run()
        self.assertEqual(first.returncode, 0, first.stderr)
        saved = recent_cards(self.profile)
        self.assertEqual([(row["gallery_id"],row["stage"]) for row in saved], [("picked","export")])
        self.assertFalse(self.profile.exists())
        self.assertEqual(json.loads(first.stdout)["gallery_reference_id"], "picked")
        self.assertEqual(json.loads(first.stdout)["gallery_handoff"]["status"], "paired")
        self.assertNotIn("unused-paper", first.stdout + first.stderr)
        self.assertEqual(json.loads(first.stderr)["example_headers"]["pairs.csv"], ["id", "x"])
        self.assertEqual((self.base / "copy/draw.R").read_bytes(), (self.site / "draw.R").read_bytes())
        self.assertNotEqual(run().returncode, 0)
        row["resources"]["data"].append({"url": "missing.csv"})
        self.save()
        cmd[-1] = "partial"
        self.assertNotEqual(run().returncode, 0)
        self.assertFalse((self.base / "partial").exists())
        self.assertEqual(recent_cards(self.profile), saved)

    def test_handoff_distinguishes_editable_artwork_external_inputs_and_preview(self):
        import hashlib
        editable = self.add("art", "组织图解", "blue")
        editable["category"] = "graphical-abstracts"
        external = self.add("external", "气泡图", "red")
        self.add("preview", "散点图", "purple")
        (self.site / "figure.svg").write_bytes(b"<svg/>")
        editable["editable"] = {"svg": "figure.svg", "svg_sha256": hashlib.sha256(b"<svg/>").hexdigest()}
        (self.site / "draw.R").write_text("# no execution")
        external["resources"] = {"code": [{"url": "draw.R"}], "data": [{"url": "https://example.test/data.csv"}]}
        self.save()
        def handoff(ident, *extra):
            return subprocess.run([str(ROOT / "bin/biofigure"), "find", "--cards", "--case-id",
                                   ident, "--offline", "--handoff", *extra], cwd=self.base,
                                  text=True, capture_output=True)
        art = handoff("art")
        self.assertEqual(art.returncode, 0, art.stderr)
        info = json.loads(art.stdout)["gallery_handoff"]
        self.assertEqual(info["status"], "editable")
        self.assertEqual(info["editable"]["svg"], str((self.site / "figure.svg").resolve()))
        rendered = self.m.format_gallery_cards(self.m.gallery_cards("", case_id="art", offline=True))
        self.assertIn("figure.svg", rendered)
        self.assertNotIn("原始观测", rendered)
        self.assertNotEqual(handoff("art", "--reuse-dir", "copy").returncode, 0)
        self.assertFalse((self.base / "copy").exists())
        for ident, status in (("external", "external_inputs"), ("preview", "preview_only")):
            response = handoff(ident)
            self.assertNotEqual(response.returncode, 0)
            payload = json.loads(response.stdout)["gallery_handoff"]
            self.assertEqual(payload["status"], status)
            if ident == "external":
                self.assertEqual(payload["external_inputs"], ["https://example.test/data.csv"])
        (self.site / "figure.svg").write_bytes(b"changed")
        changed = handoff("art")
        self.assertNotEqual(changed.returncode, 0)
        self.assertEqual(json.loads(changed.stdout)["gallery_handoff"]["status"], "incomplete")

    def test_handoff_hash_does_not_require_python311(self):
        import hashlib
        from gallery_handoff import _bound
        target = self.site / "example.tsv"
        target.write_bytes(b"alpha\tbeta")
        with patch.object(hashlib, "file_digest", None, create=True):
            self.assertEqual(_bound(str(target))["sha256"], hashlib.sha256(target.read_bytes()).hexdigest())

    def test_handoff_collapses_identical_mirrors_but_never_overwrites_different_files(self):
        from gallery_handoff import handoff_fields, stage_reference
        row = self.add("paired", "配对点图", "blue")
        for folder in ("published", "archive"):
            (self.site / folder).mkdir()
            for role, name, text in (("code", "draw.R", "plot(1)"), ("data", "input.csv", "x,y\n1,2\n")):
                (self.site / folder / name).write_text(text)
                row["resources"][role].append({"url": folder + "/" + name})
        self.save()
        fields = handoff_fields(self.m.gallery_cards("", case_id="paired", offline=True))
        summary = stage_reference(fields, self.base / "copy")
        self.assertEqual(summary["scripts"], ["draw.R"])
        self.assertEqual(summary["example_headers"], {"input.csv": ["x", "y"]})
        (self.site / "archive/input.csv").write_text("x,y\n9,8\n")
        with self.assertRaisesRegex(ValueError, "Duplicate resource name"):
            stage_reference(fields, self.base / "conflict")
        self.assertFalse((self.base / "conflict").exists())

    def test_selected_official_card_distinguishes_uncached_resource_from_missing_file(self):
        from gallery_cache import DEFAULT_BASE
        row = self.add("paper", "样本注释热图", "blue")
        row["source"] = {"paper_url": "https://example.test/paper"}
        row["resources"]["code"] = [{"url": "resources/paper/draw.R", "sha256": "a" * 64}]
        self.save()
        local = self.m.gallery_cards("", directory=self.site, case_id="paper")["results"][0]
        self.assertEqual(local["resources"]["code"], [])
        cache = self.profile.parent / "gallery" / self.profile.stem
        cache.parent.mkdir(parents=True)
        self.site.rename(cache)
        (cache / ".revision").write_text("a" * 64)
        (cache / "index.html").write_text('<script id="atlas-data" type="application/json">' +
                                          (cache / "gallery.json").read_text() + '</script>')
        (cache / row["thumbnail"]).touch()
        with patch.dict(os.environ):
            os.environ.pop("BIOFIGURE_GALLERY_DIR")
            selected = self.m.gallery_cards("", case_id="paper", offline=True)["results"][0]
        self.assertEqual(selected["resources"]["code"], [DEFAULT_BASE + "resources/paper/draw.R"])
        self.assertEqual(selected["source"], row["source"]["paper_url"])

    def test_official_cache_reuses_only_the_selected_cards_verified_project_inputs(self):
        import gallery_handoff
        from hashlib import sha256
        project = self.base / "project"
        site = project / "public-gallery"
        site.mkdir(parents=True)
        row = self.add("picked", "箱线图", "blue")
        row["source"] = {"paper_url": "https://example.test/article"}
        row["resources"]["data"].append({"url": "https://example.test/article/figures/1"})
        bindings = {"code": [], "data": []}
        for role, name, content in (("code", "draw.R", "plot(1)"), ("data", "values.csv", "x\n1\n")):
            (project / name).write_text(content)
            digest = sha256(content.encode()).hexdigest()
            row["resources"][role].append({"url": "resources/picked/" + name, "sha256": digest})
            bindings[role].append({"path": name, "sha256": digest})
        (project / "other.csv").write_text("private")
        bindings["data"].append({"path": "other.csv", "sha256": sha256(b"private").hexdigest()})
        manifest = site / "resource-bindings.json"
        manifest.write_text(json.dumps({"figures": {"picked": bindings}}))
        self.save()
        cache = self.profile.parent / "gallery" / self.profile.stem
        cache.parent.mkdir(parents=True)
        self.site.rename(cache)
        (cache / ".revision").write_text("b" * 64)
        (cache / "index.html").write_text('<script id="atlas-data" type="application/json">' +
                                          (cache / "gallery.json").read_text() + '</script>')
        (cache / row["thumbnail"]).touch()
        with (patch.dict(os.environ), patch("gallery_cache.urlopen", side_effect=AssertionError("unexpected download")),
              patch.object(gallery_handoff, "__file__", str(project / "biofigure/scripts/gallery_handoff.py"))):
            os.environ.pop("BIOFIGURE_GALLERY_DIR")
            result = self.m.gallery_cards("", case_id="picked", offline=True)
            fields = gallery_handoff.handoff_fields(result)
            self.assertEqual(fields["gallery_handoff"]["data"], [str((project / "values.csv").resolve())])
            summary = gallery_handoff.stage_reference(fields, self.base / "copy")
            self.assertEqual(summary["example_headers"], {"values.csv": ["x"]})
            (project / "values.csv").write_text("x\n99\n")
            stale = self.m.gallery_cards("", case_id="picked", offline=True)
            self.assertEqual(gallery_handoff.handoff_fields(stale)["gallery_handoff"]["data"], [])
            self.assertTrue(stale["results"][0]["resource_errors"])
            # An online retry may fill only the missing gallery file. Never follow the paper links.
            def refresh(gallery, **kwargs):
                gallery.load()
                return "recent"
            def download(relative, target, expected, **kwargs):
                self.assertEqual(relative, "resources/picked/values.csv")
                target.write_text("x\n1\n")
            with (patch("gallery_cache.OnlineGallery.refresh_if_due", refresh),
                  patch("gallery_cache.OnlineGallery._download", side_effect=download) as fetch):
                retry = self.m.gallery_cards("", case_id="picked", refresh=True)
                fetch.assert_called_once()
                recovered = gallery_handoff.handoff_fields(retry)
                self.assertNotIn("example.test", json.dumps(recovered))
                self.assertEqual(len(recovered["gallery_handoff"]["data"]), 1)
            manifest.write_text(json.dumps({"figures": {"different": bindings}}))
            wrong = self.m.gallery_cards("", case_id="picked", offline=True)
            self.assertEqual(gallery_handoff.handoff_fields(wrong)["gallery_handoff"]["code"], [])

    def test_older_preview_needs_explicit_id_offline_review_and_no_newer_hash(self):
        from hashlib import sha256
        row = self.add("picked", "气泡图", "blue")
        self.save()
        cache = self.profile.parent / "gallery" / self.profile.stem
        cache.parent.mkdir(parents=True)
        self.site.rename(cache)
        image = cache / row["image"]
        fingerprint = sha256(image.read_bytes()).hexdigest()
        os.utime(image, (1000, 1000))
        (cache / ".revision").write_text("c" * 64)
        def save_snapshot():
            data = json.dumps({"figures": [row]})
            (cache / "gallery.json").write_text(data)
            (cache / "index.html").write_text('<script id="atlas-data" type="application/json">' + data + '</script>')
        save_snapshot()
        def reviewed(ident, digest):
            if (ident, digest) == ("picked", fingerprint):
                return {"id": ident, "observation": "an archived plot"}
        with (patch.dict(os.environ), patch("gallery_visual_learning.visual_study", side_effect=reviewed),
              patch("gallery_cache.urlopen", side_effect=AssertionError("unexpected download"))):
            os.environ.pop("BIOFIGURE_GALLERY_DIR")
            self.assertFalse(self.m.gallery_cards("气泡图", offline=True)["results"])
            result = self.m.gallery_cards("", case_id="picked", offline=True)
            self.assertEqual(result["results"][0]["preview_origin"], "reviewed-local-copy")
            row["image_sha256"] = row["thumbnail_sha256"] = "a" * 64
            save_snapshot()
            self.assertFalse(self.m.gallery_cards("", case_id="picked", offline=True)["results"])
            del row["image_sha256"], row["thumbnail_sha256"]
            save_snapshot()
            Image.new("RGB", (30, 24), "red").save(image)
            os.utime(image, (1000, 1000))
            self.assertFalse(self.m.gallery_cards("", case_id="picked", offline=True)["results"])

    def test_existing_personal_images_and_curation_are_respected_without_old_gallery_fallback(self):
        from gallery_personal import import_personal
        from io import BytesIO
        data = BytesIO()
        Image.new("RGB", (32, 24), "orange").save(data, format="PNG")
        personal = import_personal(self.profile, "相关性气泡热图.png", "image/png", data.getvalue())
        personal_id = personal["id"]
        self.add("hidden", "相关性热图", "red")
        self.save()
        curation = self.profile.with_name("personal-gallery.sqlite")
        with closing(sqlite3.connect(curation)) as db, db:
            db.execute("CREATE TABLE cards (id TEXT PRIMARY KEY, hidden INTEGER, edits TEXT)")
            db.execute("INSERT INTO cards VALUES (?,1,NULL)", ("hidden",))
        result = self.m.gallery_cards("相关性热图")
        self.assertEqual([c["gallery_id"] for c in result["results"]], [personal_id])
        self.assertTrue(result["results"][0]["personal"])
        self.assertNotIn("--gallery-dir", result["results"][0]["lookup_command"])
        self.assertEqual(self.m.gallery_cards("相关性热图", directory=self.site)["results"][0]["gallery_id"], "hidden")

    def test_default_lookup_retains_curation_and_explicit_catalog_cannot_name_private_images(self):
        self.add("chosen", "相关性热图", "red")
        injected = self.add("image-" + "a" * 64, "相关性气泡热图", "blue")
        injected["personal"] = True
        self.save()
        with patch("gallery_personal.safe_personal_image", side_effect=AssertionError("private image access")):
            selected = self.m.gallery_cards("相关性热图", directory=self.site)["results"]
        self.assertEqual([c["gallery_id"] for c in selected], ["chosen"])
        default = self.m.gallery_cards("相关性热图")["results"][0]
        self.assertNotIn("--gallery-dir", default["lookup_command"])
        self.profile.parent.mkdir(parents=True, exist_ok=True)
        with closing(sqlite3.connect(self.profile.with_name("personal-gallery.sqlite"))) as db, db:
            db.execute("CREATE TABLE cards (id TEXT PRIMARY KEY, hidden INTEGER, edits TEXT)")
            db.execute("INSERT INTO cards VALUES (?,1,NULL)", ("chosen",))
        with self.assertRaisesRegex(ValueError, "unknown gallery"):
            self.m.gallery_cards("", case_id="chosen")

    def test_cli_markdown_has_numbered_previews_recommendation_and_lookup(self):
        self.add("chosen", "相关性热图", "red")
        self.save()
        result = subprocess.run([str(ROOT / "bin/biofigure"), "find", "--cards", "--query", "相关性热图"],
                                cwd=self.base, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("1. 相关性热图（推荐）", result.stdout)
        self.assertIn("![", result.stdout)
        self.assertIn("chosen", result.stdout)
        self.assertIn("--case-id", result.stdout)
        self.assertIn("选定后", result.stdout)
        self.assertFalse(self.profile.exists())
        bad = subprocess.run([str(ROOT / "bin/biofigure"), "find", "--cards", "--unrendered-only"],
                             cwd=self.base, text=True, capture_output=True)
        self.assertEqual(bad.returncode, 2)

    def test_legacy_import_keeps_gallery_and_pillow_optional(self):
        code = ("import sys; sys.path.insert(0," + repr(str(ROOT / "scripts")) + "); "
                "import find_figure_reference; "
                "assert 'PIL' not in sys.modules; assert 'gallery_reference_cards' not in sys.modules")
        result = subprocess.run([sys.executable, "-B", "-c", code], cwd=self.base,
                                text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
