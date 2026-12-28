"""Preference learning, named endpoints and visual proofs from the real palette library."""
from contextlib import closing
from pathlib import Path
import importlib.util
import sys
import tempfile
import unittest

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import palette_select as palette
import personal_style as taste


class BriefTests(unittest.TestCase):
    def test_group_shades_and_background(self):
        result = palette.choose(kind='categorical',levels=['对照','刺激'],
                                request='深色背景，浅色系，对照用天蓝，刺激用珊瑚橙')
        self.assertEqual(result['filters']['tone'],'light')
        self.assertEqual(result['background'],'#18202A')
        self.assertEqual(result['mapping'],{'对照':'#56B4E9','刺激':'#ED875D'})

    @unittest.skipUnless(importlib.util.find_spec("colorspacious"), "optional CVD simulation")
    def test_cvd_request_compares_subsets_not_just_names(self):
        args = dict(kind="categorical", levels=list("ABCDE"), mark="stack", palette_id="npg-inspired-10")
        standard = palette.choose(**args, request="低饱和多色相")
        screened = palette.choose(**args, request="低饱和多色相，色弱友好")
        self.assertTrue(screened["filters"]["cvd_pair_screen"])
        self.assertEqual(standard["palette_id"],screened["palette_id"])
        self.assertGreater(screened["cvd_min"],standard["cvd_min"])

    def test_named_endpoints_drive_asymmetric_direction(self):
        kwargs=dict(kind='diverging',limits=[-2,7],center=0)
        high = palette.choose(**kwargs,request='上调红，下调蓝')
        low = palette.choose(**kwargs,request='上调蓝下调红')
        self.assertEqual(high['stops'],low['stops'][::-1])
        self.assertEqual(low['direction'],-1)
        self.assertEqual(low['stops'][128],'#F9F9F9')
        with self.assertRaises(ValueError):
            palette.choose(**kwargs,request='低值蓝，高值红',direction=-1,palette_id='biofigure-blue-coral')
        green=palette.choose(kind='sequential',limits=[0,1],request='绿色渐变')
        self.assertEqual(green['endpoints'][-1],'#00441B')

    def test_never_train_statistics_or_acceptance(self):
        self.assertFalse(palette.visual_feedback('p < 0.05，图可以'))
        for key in ('categorical_palette','diverging_palette'):
            with self.assertRaises(ValueError):
                taste.validate(key,'made-up')
        with self.assertRaises(ValueError):
            taste.validate('diverging_palette','biofigure-morandi-8')

    def test_learned_positive_negative_and_current_priority(self):
        opts=dict(kind='categorical',levels=list('ABCD'),diagnose=False)
        with tempfile.TemporaryDirectory() as td, closing(taste.connect(Path(td)/'test.db')) as db:
            for i in range(3):
                taste.observe_many(db,'composition',str(i),palette.visual_feedback('莫兰迪'))
            prefs=taste.preferences(db,'composition')
            self.assertEqual(palette.choose(**opts,preferences=prefs)['palette_id'],'biofigure-morandi-8')
            self.assertEqual(palette.choose(**opts,preferences=prefs,request='JAMA')['palette_id'],'jama-inspired-7')
            for i in range(3):
                taste.observe_many(db,'composition',str(i),palette.visual_feedback('不要莫兰迪'))
            prefs=taste.preferences(db,'composition')
            self.assertEqual(prefs['categorical_palette'],'avoid/biofigure-morandi-8')
            self.assertNotEqual(palette.choose(**opts,preferences=prefs)['palette_id'],'biofigure-morandi-8')
            self.assertEqual(palette.choose(**opts,preferences=prefs,request='莫兰迪')['palette_id'],'biofigure-morandi-8')

    @unittest.skipUnless(importlib.util.find_spec('matplotlib'),'optional Matplotlib required')
    def test_swatch_and_data_pixels_and_refuse_overwrite(self):
        from palette_preview import render
        with tempfile.TemporaryDirectory() as td:
            path=Path(td)/'visual.png'
            proof=palette.choose(kind='categorical',levels=['A','B','C','D','E'],request='柔和多色相',mark='stack')
            render(proof,path)
            with Image.open(path) as im:
                counts={c:n for n,c in im.convert('RGB').getcolors(1000000)}
                for option in [proof,*proof['alternatives']]:
                    for value in option['mapping'].values():
                        rgb=tuple(bytes.fromhex(value[1:]))
                        self.assertGreater(counts.get(rgb,0),1000)
            with self.assertRaises(FileExistsError):
                render(proof,path)
            ramp=palette.choose(kind='diverging',limits=[-2,5],center=0,request='低值蓝，高值红')
            render(ramp,Path(td)/'ramp.png')


if __name__=='__main__':
    unittest.main()
