"""Model regressions on development phrases, not the independent challenge set."""
import hashlib
from importlib.util import find_spec
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import layer_intent as layer


@unittest.skipUnless(find_spec('numpy'),'offline layer network requires numpy')
class LayerIntentTests(unittest.TestCase):
    def proposal(self,text,mode,marks):
        d = layer.predict(text)
        self.assertEqual(d['mode'],mode,d)
        self.assertEqual(set(d['layers']),set(marks.split()),d)
        self.assertGreaterEqual(d['confidence'],0.)
        self.assertLessEqual(d['confidence'],1.)
        self.assertTrue(d['advisory_only'])
        self.assertFalse(d['render_authorized'])
        json.dumps(d,allow_nan=False)
        return d

    def test_tree_tracks_and_spoken_aliases(self):
        self.proposal("物种树叠加渐变、饼状图、柱状图、泡泡糖图","overlay","tree pie bar bubble gradient")
        self.proposal("物种树+节点饼图+叶端柱和气泡/热图","overlay","tree pie bar bubble heatmap")
        self.proposal("One panel with the tree, abundance bars and node pies aligned by leaf.",
                      "overlay","tree pie bar")

    def test_panel_letters_override_shared_marks(self):
        self.proposal("A图热图，B图气泡，C图物种树","multipanel","tree heatmap bubble")
        self.proposal("Split tree and heatmap into panels A and B","multipanel","tree heatmap")
        self.proposal("只做 A 图，树上加柱图和气泡。","overlay","tree bar bubble")

    def test_no_invented_or_denied_layers(self):
        d = self.proposal("只画热图，不要柱图和饼图","single","heatmap")
        self.assertEqual(d['excluded'],['bar','pie'])
        self.proposal("单独画一棵进化树不要气泡","single","tree")
        self.proposal("保留树，别加柱子，只贴气泡","overlay","tree bubble")
        self.proposal("热图叠加散点，同一个坐标轴","overlay","heatmap point")

    def test_abstention_and_bad_weights(self):
        self.proposal('','uncertain','')
        self.proposal('请给一套更好读的颜色','uncertain','')
        with tempfile.TemporaryDirectory() as td:
            path=Path(td)/'invalid.npz'
            for suffix in (None,b'not a valid archive'):
                if suffix:
                    path.write_bytes(suffix)
                self.assertTrue(layer.predict('画图',path)['unavailable'])

    def test_cli_from_another_directory(self):
        with tempfile.TemporaryDirectory() as td:
            result=subprocess.run([sys.executable,str(ROOT/'scripts/layer_intent.py'),
                                   '--request','树上加柱图和气泡，放在同一坐标轴里'],
                                  cwd=td,capture_output=True,text=True,check=True,timeout=30)
            self.assertEqual(json.loads(result.stdout)['mode'],'overlay')
            self.assertEqual(list(Path(td).iterdir()),[])

    def test_selected_weights_and_feature_overlap_guard(self):
        st=layer.MODEL.stat()
        params,meta=layer._load(layer.MODEL,st.st_mtime_ns,st.st_size)
        self.assertEqual(meta['version'],layer.VERSION)
        self.assertGreater(meta['step'],0)
        self.assertEqual(len(params),6)
        x=layer._features('单幅热图')[0]
        with self.assertRaisesRegex(ValueError,'overlap|shared'):
            layer._check_disjoint([x],[x.copy()])

    def test_gallery_rejects_mismatched_card(self):
        with tempfile.TemporaryDirectory() as td:
            folder = Path(td)
            image=folder/'wrong.png'
            image.write_bytes(b'not the original image')
            gallery=folder/'gallery.json'
            gallery.write_text(json.dumps(dict(figures=[dict(id=next(iter(layer.GALLERY)),image=image.name)])))
            with self.assertRaisesRegex(ValueError,'unreviewed'):
                list(layer._gallery(gallery))


if __name__=='__main__':
    unittest.main()
