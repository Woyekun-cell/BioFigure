"""Regression checks for the optional local reference-pixel model."""
from pathlib import Path
import importlib.util
import json
import tempfile
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))


@unittest.skipUnless(all(importlib.util.find_spec(name) for name in ('numpy','PIL')),
                     'needs optional local NumPy and Pillow')
class LayerVisionTests(unittest.TestCase):
    def setUp(self):
        import layer_vision
        self.v = layer_vision
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.tmp=Path(td.name)

    def test_installed_training_record_and_geometry(self):
        v=self.v
        with v.np.load(v.MODEL,allow_pickle=False) as m:
            meta=json.loads(str(m['meta']))
            self.assertEqual(meta['version'],v.VERSION)
            self.assertEqual(meta['labels'],list(v.LABELS))
            self.assertEqual(m['w1'].shape,(meta['layers'][0],meta['layers'][1]))
            self.assertEqual(m['centers'].shape[0],meta['calibration'])
            self.assertGreater(meta['synthetic_validation'][-1]['correct'],
                               meta['synthetic_validation'][0]['correct'])

    def test_image_not_path_and_no_automatic_authorization(self):
        v = self.v
        patch = v._draw(v.random.Random(21),'tree')
        path = self.tmp/'pie.png'
        patch.save(path)
        first=v.predict(path)
        other = self.tmp/'bar.png'
        patch.save(other)
        self.assertEqual(v.predict(other),first)
        self.assertTrue(first['advisory_only'])
        self.assertFalse(first['render_authorized'])
        self.assertEqual(set(first['scores']),set(v.LABELS))
        self.assertTrue(all(0<=val<=1 for val in first['scores'].values()))
        json.dumps(first,allow_nan=False)
        v._draw(v.random.Random(16),'bubble').save(path)
        self.assertNotEqual(v.predict(path)['scores'],first['scores'])

    def test_transparency_and_uniform_canvas_abstain(self):
        v = self.v
        path = self.tmp/'blank.png'
        for color in [(75,120,175,0),(255,255,255,255),(0,0,0,255)]:
            v.Image.new('RGBA',(125,83),color).save(path)
            self.assertFalse(v.predict(path)['candidates'])

    def test_incompatible_model_is_rejected(self):
        v = self.v
        path = self.tmp/'reference.png'
        v.Image.new('RGB',(64,64),'white').save(path)
        model=self.tmp/'invalid.npz'
        v.np.savez(model,meta=json.dumps(dict(version='obsolete')))
        with self.assertRaises(ValueError):
            v.predict(path,model)

    def test_too_small_and_reused_training_folder(self):
        v=self.v
        path=self.tmp/'tiny.png'
        v.Image.new('RGB',(12,32),'white').save(path)
        with self.assertRaises(ValueError):
            v.predict(path)
        with self.assertRaises(FileExistsError):
            v.train(self.tmp,steps=1)

    def test_gallery_hash_and_path_are_mandatory(self):
        v=self.v
        row=dict(split='test',image='missing.webp',sha256='x')
        with self.assertRaises(FileNotFoundError):
            v._gallery([row],self.tmp,{},'test')
        (self.tmp/row['image']).write_bytes(b'fake')
        with self.assertRaisesRegex(ValueError,'Unbound gallery'):
            v._gallery([row],self.tmp,{},'test')


if __name__=='__main__':
    unittest.main()
