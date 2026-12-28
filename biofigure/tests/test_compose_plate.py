"""Multi-panel routing, physical type checks and row-keyed rendering."""
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import compose_plate as plate


class Compound(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work = Path(tmp.name)
        env = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.work/'local.sqlite'),
                         BIOFIGURE_UPDATE_CHECK='off')
        env.start()
        self.addCleanup(env.stop)

    def test_continuous_plates_share_direction_and_bind_variables(self):
        from scientific_palette import plate_scales
        def codes(layout, text):
            return {k:g['code'] for k,g in plate_scales(layout,text).items()}
        self.assertEqual(codes('aligned','B05 viridis PuOr'),dict(matrix='G11',effect='G11',bubble='G09'))
        self.assertEqual(codes('comparative','拷贝数用 RdPu，表达量用 G10'),
                         dict(copies='G08',expression='G10',gain='G03',loss='G04'))
        for text in ['表达量用 G12','G09 G10','扩张用 G07','不要 G03']:
            with self.assertRaises(ValueError):
                codes('comparative',text)
        for text in ['G05 G11','G09 G10']:
            with self.assertRaises(ValueError):
                codes('aligned',text)

    def test_explicit_layout_controls(self):
        for s in ('物种树、家族扩缩、热图和表达做成一张组合图',
                  '左右各放一个热图','heatmap and volcano on one page',
                  '做一张复杂的比较基因组大图，不要再搞虚线'):
            self.assertTrue(plate.wants_plate(s,True),s)
        for s in ('只画热图，别拼版','热图叠加散点，同一个坐标轴','只需要一张散点图',
                  '用基因组图谱的数据画热图','one scatter plot with a diagonal line',
                  'no multi-panel layout, just a heatmap','A vs B 的单个热图','热图左侧加注释，右侧放图例'):
            self.assertFalse(plate.wants_plate(s,True),s)

    def test_search_separately(self):
        from unittest.mock import patch
        def gallery(query,**kwargs):
            return dict(indexed_records=12,results=[dict(gallery_id=query)])
        with patch('gallery_reference_cards.gallery_cards',side_effect=gallery):
            result = plate.panel_search('把物种树和热图并排',None,None)
            self.assertEqual([r['layer'] for r in result['results']],['物种树','热图'])

    def test_disable_lookup(self):
        with patch('plate_memory.lookup',side_effect=AssertionError):
            self.assertEqual(plate.composition('组成和矩阵拼成组合图',False)['references'],[])

    def test_missing_table_never_renders(self):
        with patch.object(plate.subprocess,'run',side_effect=AssertionError):
            with self.assertRaisesRegex(ValueError,'matrix.tsv'):
                plate.compose(self.work,self.work/'proof')
        self.assertFalse((self.work/'proof').exists())

    def test_rotated_label_overlap_and_bounds(self):
        path = self.work/'labels.tsv'
        for x,y,collision in ((6,6,True),(12,6,False),(12,1,False)):
            path.write_text('panel\ttext\tx\ty\tpt\tjust\tangle\twidth_mm\theight_mm\n'
                            'A\tlabel 1\t6\t5\t8\t0.5\t90\t7\t2\n'
                            f'B\tlabel 2\t{x}\t{y}\t8\t0.5\t90\t7\t2\n')
            qa = plate.measure_labels(path,(20,20),'AB')
            self.assertEqual(qa['min_separating_gap_mm']<0,collision)
            self.assertEqual(qa['min_page_margin_mm']<0,y==1)

    @unittest.skipUnless(shutil.which('Rscript') and shutil.which('pdftoppm'),'needs R and Poppler')
    def test_four_tables_by_key_with_constant_and_interval(self):
        inputs = {'counts':'id\tBlue\tGold\n01\t1\t1\n02\t0\t3\n03\t2\t1\n',
                  'matrix':'id\tM1\tM2\n02\t2\t1\n03\t3\t3\n01\t1\t2\n',
                  'effect':'id\teffect\tlower\tupper\n03\t-2\t-3\t-1\n01\t0\t-1\t1\n02\t4\t3\t5\n',
                  'bubble':'id\tA\tB\n03\t0\t1\n02\t1\t2\n01\t1\t3\n'}
        for name,data in inputs.items():
            (self.work/(name+'.tsv')).write_text(data)
        out = self.work/'output'
        proof = plate.compose(self.work,out,palette_id='B08')
        self.assertFalse(proof['accepted_artifact'])
        self.assertEqual(set(proof['gradient_candidate_ids']),{'matrix','effect','bubble'})
        self.assertTrue(all(len(ids)==1 for ids in proof['gradient_candidate_ids'].values()))
        self.assertIn('B08',json.loads(Path(proof['proof']).read_text())['stack_selection']['palette_id'].upper())
        tab = plate.rows(out/'order.tsv')
        self.assertEqual(tab[-1]['id'],'03')
        self.assertEqual({r['id']:float(r['effect']) for r in tab},{'01':0,'02':4,'03':-2})
        # A repeat alone is not feedback. Only an explicit preference wins, by label.
        import color_history
        candidate, = proof['candidate_ids']
        self.assertEqual(color_history.entries('multipanel')[0]['rating'],'candidate')
        color_history.rate('multipanel','test-task',candidate,'prefer')
        (self.work/'counts.tsv').write_text('id\tGold\tBlue\n03\t1\t2\n02\t3\t0\n01\t1\t1\n')
        repeated = plate.compose(self.work,self.work/'liked')
        self.assertEqual(repeated['candidate_ids'],[candidate])
        color_history.rate('multipanel','test-task',candidate,'avoid')
        excluded = plate.compose(self.work,self.work/'rejected')
        self.assertNotIn(candidate,excluded['candidate_ids'])
        with self.assertRaises(FileExistsError):
            plate.compose(self.work,out)
        for bad in [inputs['effect'].replace('01','04'),inputs['effect'].replace('01','02'),
                    inputs['effect'].replace('4\t3\t5','4\t5\t6')]:
            (self.work/'effect.tsv').write_text(bad)
            with self.assertRaisesRegex(ValueError,'组图绘制失败'):
                plate.compose(self.work,self.work/('bad'+str(len(list(self.work.iterdir())))))

if __name__=='__main__':
    unittest.main()
