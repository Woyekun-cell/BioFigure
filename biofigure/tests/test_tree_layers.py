"""Structural checks on the actual CLI and a small, deliberately shuffled, tree."""
import csv
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import tree_layers as tree


class TreeLayers(unittest.TestCase):
    def setUp(self):
        d=tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.d=Path(d.name)
        self.env=dict(os.environ,BIOFIGURE_PERSONAL_DB=str(self.d/'empty.db'),BIOFIGURE_UPDATE_CHECK='off')
        self.tab(tree.TABLES[0], 'Node Parent Sample Taxon Version Age_Ma Expansion Contraction',
            [('x','v','a','Genus alpha','1',0,6,2),('y','v','b','Genus beta','1',0,2,7),
             ('z','r','c','Genus gamma','1',0,2,2),('r','','','','',10,'',''),('v','r','','','',4,2,3)])
        for name,key,values in [(tree.TABLES[1],'Class',tree.CLASSES),(tree.TABLES[2],'Family',tree.FAMILIES)]:
            self.tab(name,'Sample Species '+key+' Count Total',
                [(i,'Genus '+j,k,n,len(values)*(len(values)-1)//2)
                 for i,j in [('c','gamma'),('a','alpha'),('b','beta')] for n,k in enumerate(values)])

    def tab(self,name,header,rows):
        with (self.d/name).open('w',newline='') as f:
            w=csv.writer(f,delimiter='\t')
            w.writerow(header.split())
            w.writerows(rows)

    def plan(self,text,*args):
        p=subprocess.run([sys.executable,str(ROOT/'bin/biofigure'),'agent','plan','--no-search',
                          '--no-preferences','--request',text,*map(str,args)],cwd=self.d,
                         env=self.env,capture_output=True,text=True,timeout=45)
        self.assertEqual(p.returncode,0,p.stderr)
        return json.loads(p.stdout)

    def test_shared_leaf_coordinates_and_signed_anchors(self):
        d=tree.load(self.d)
        self.assertEqual(d['tips'],list('abc'))
        self.assertEqual(d['nodes']['v']['row'],.5)
        self.assertNotIn('gain',d['nodes']['r'])
        style=tree.recipe(d)
        self.assertEqual([d['nodes'][k]['net'] for k in 'xyz'],[4,-5,0])
        self.assertEqual(d['nodes']['z']['fill'],'#F5F8F9')
        for radial in [False,True]:
            g=tree.marks(d,style,radial)
            self.assertAlmostEqual((g['agepos'](4)-g['agepos'](0))/(g['agepos'](10)-g['agepos'](0)),.4)
        with self.assertRaises(ValueError):
            tree.recipe(d,'G07')

    def test_invalid_links_duplicates_totals_and_cycles(self):
        for f,a,b in [(2,'Genus alpha','Other alpha'),(2,'MOR','TAAR'),
                      (1,'Single-copy\t0','Single-copy\t1'),(0,'v\tr\t','v\tv\t'),
                      (0,'\t4\t2\t3','\t12\t2\t3')]:
            path=self.d/tree.TABLES[f]
            raw=path.read_text()
            self.assertIn(a,raw)
            path.write_text(raw.replace(a,b,1))
            with self.assertRaises(ValueError):
                tree.load(self.d)
            path.write_text(raw)

    def test_overlay_is_not_a_page(self):
        q='一张A图里，物种树叠加内节点饼图、柱状图、渐变、泡泡糖图，根没有数值不要画饼。'
        d=self.plan(q,'--input',self.d)
        self.assertEqual(d['layout_mode'],'overlay')
        self.assertEqual(d['overlay']['panels'],1)
        self.assertTrue(d['overlay']['template_compatible'])
        self.assertEqual(set(d['overlay']['requested']),{'tree','pie','gradient','bar','bubble'})
        self.assertNotIn('composition',d)
        self.assertFalse(d['render_authorized'])
        self.assertFalse(self.plan('物种树叠加柱状图和气泡图，去掉饼图','--input',self.d)['overlay']['template_compatible'])
        self.assertNotIn('overlay',self.plan('只画物种树，不要叠加任何图层'))
        self.assertEqual(self.plan('A图叠加物种树和饼图，B图画表达热图，拼版')['layout_mode'],'multipanel')

    def test_compound_defaults_to_a_single_geometry_before_input(self):
        for request in ['我需要一张组合图','物种树组合图','把箱线、散点和小提琴整合成一张A图']:
            p=self.plan(request)
            self.assertEqual(p['layout_mode'],'overlay',request)
            self.assertFalse(p['render_authorized'])
        self.assertNotIn('overlay',self.plan('不要组合图，只画散点图'))
        self.assertNotIn('overlay',self.plan('物种树和拷贝数，只画拷贝数热图'))
        self.assertEqual(self.plan('柱图和饼图分别画，拼成组合图')['layout_mode'],'multipanel')

    def test_cli_renders_two_single_panels_from_shuffled_tables(self):
        result=self.plan('请看目录给我画一张组合图','--input',self.d)
        self.assertEqual(result['layout_mode'],'overlay')
        self.assertFalse(self.plan('物种树上只叠加气泡和饼图','--input',self.d)['overlay']['template_compatible'])
        out=self.d/'output'
        run=subprocess.run([sys.executable,str(ROOT/'bin/biofigure'),'agent','overlay','--input',str(self.d),
            '--output',str(out),'--layout','both'],cwd=self.d,env=self.env,capture_output=True,text=True,timeout=60)
        self.assertEqual(run.returncode,0,run.stderr)
        records=json.loads((out/'mapping.json').read_text())
        self.assertEqual(records['tree']['tips'],list('abc'))
        self.assertEqual(len(records['geometry']),2)
        self.assertFalse(records['accepted_artifact'])
        for page in records['geometry']:
            self.assertGreaterEqual(page['text_check']['min_point_size'],7)
            for fmt in ['.pdf','.png']:
                self.assertTrue((out/(page['path']+fmt)).is_file())

    def test_visual_advice_does_not_rewrite_the_brief(self):
        from PIL import Image
        path=self.d/'tree-bubble-pie.png'
        Image.new('RGB',(180,135),'white').save(path)
        d=self.plan('在系统发育树上叠加气泡和饼图','--reference-image',path)
        self.assertEqual(d['layer_evidence']['images'][0]['candidates'],[])
        self.assertIn('pie',d['overlay']['requested'])
        self.assertFalse(d['render_authorized'])


if __name__=='__main__':
    unittest.main()
