"""Local, synthetic table-to-gallery selection regressions."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from contextlib import closing
from unittest.mock import patch

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts'))
from gallery_choice import advise
from gallery_reference_cards import gallery_cards
from personal_style import connect
from profile_figure_data import profile


class ChoiceTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.db = self.root/'local.sqlite'
        env = patch.dict(os.environ, BIOFIGURE_PERSONAL_DB=str(self.db),
                         BIOFIGURE_GALLERY_DIR=str(self.root), BIOFIGURE_UPDATE_CHECK='0')
        env.start()
        self.addCleanup(env.stop)
        self.table = self.root/'input.csv'

    def choose(self, request, rows):
        self.table.write_text(rows,encoding='utf-8')
        return advise(request, profile(self.table))

    def gallery(self, titles):
        rows = []
        for i, title in enumerate(titles):
            name = str(i)+'.png'
            Image.new('RGB',(30,25),(i*30,10,10)).save(self.root/name)
            rows.append(dict(id=str(i),chart={'zh':title},title=title,category='difference',
                             image=name,thumbnail=name,resources={}))
        (self.root/'gallery.json').write_text(json.dumps(dict(figures=rows)))

    def star(self, *ids):
        with closing(connect(self.db)) as db, db:
            db.executemany("INSERT INTO figures(id,title,image,starred) VALUES(?,'test','',1)",[(i,) for i in ids])

    def test_same_columns_different_questions(self):
        rows = 'source,target,weight\nA,B,2\nB,A,3'
        a = self.choose('细胞通讯，想看谁发给谁',rows)
        b = self.choose('逐对看细胞通讯强度，不要网络',rows)
        self.assertIn('网络',a['query'])
        self.assertIn('气泡',b['query'])
        self.assertEqual(a['fields'],b['fields'])

    def test_no_missing_statistics_or_join_keys(self):
        for request,data in [
            ('画火山图','gene,logFC,SE\na,2,0.01'),
            ('画火山图','gene,logFC,FDR\na,2,1.2'),
            ('画火山图','gene,logFC,FDR\na,2,nan'),
            ('火山图用校正后的显著性','gene,logFC,P\na,2,0.01'),
            ('画分面火山图','gene,logFC,FDR\na,2,.002'),
            ('集合加地图','gene,set\na,b'),
            ('双基因混色UMAP','UMAP1,UMAP2,cell_id,group_id\n1,2,3,4'),
            ('画配对小提琴','group,mean,se\na,1,.2'),
            ('看同一个体随时间变化','time,mean,se\n0,2,.1\n1,3,.2'),
            ('画ROC','predicted,observed\n.7,.6'),
            ('校准曲线','predicted,observed\n7,6'),
            ('HR森林图','HR,lo,hi\n1,-2,3')]:
            with self.subTest(request=request,data=data):
                self.assertEqual(self.choose(request,data)['status'],'needs_context')

    def test_numeric_column_collision(self):
        data = 'gene,log2_FC,log2FC,padj\na,2,-2,.01'
        self.assertEqual(self.choose('火山图',data)['status'],'needs_context')

    def test_summary_does_not_require_individual_p_values(self):
        data = 'study,direction,count\nA,up,5\nA,down,8\nB,up,2'
        self.assertIn('方向',self.choose('上调和下调数量对比',data)['query'])

    def test_star_never_overrides_grouping_exclusion_or_profile_opt_out(self):
        self.gallery(['多组火山图','多分组环形火山图','分面火山图','火山图'])
        self.star('1')
        data = 'gene,cluster,avg_log2FC,p_val_adj\na,A,2,.01\nb,B,-1,.04'
        def ids(q,table=data,preferences=True):
            choice = self.choose(q,table)
            return [c['gallery_id'] for c in gallery_cards(q, selection=choice,preferences=preferences)['results']]
        q='多个簇比较基因变化，按我的审美'
        self.assertEqual(ids(q)[0],'1')
        self.assertEqual(ids(q,preferences=False)[0],'0')
        self.assertNotIn('1',ids(q+'，不要环形'))
        self.assertEqual(ids(q+'，别分面，要环形'),['1'])
        self.assertEqual(ids(q,'gene,logFC,padj\nx,-1,.04'),['3'])

    def test_explicit_star_and_family_boundaries(self):
        self.gallery(['矩形系统树','环形系统发育树','环形系统发育树＋注释','火山图'])
        self.star('1','2')
        self.assertIn('环形',gallery_cards('系统发育树，按我的收藏')['results'][0]['title'])
        self.assertEqual(gallery_cards('矩形系统树，别环形，按我的收藏')['results'][0]['gallery_id'],'0')
        self.assertEqual(gallery_cards('火山图，按我的收藏')['results'][0]['gallery_id'],'3')

    def test_cli_and_agent_stop_or_explain(self):
        self.gallery(['预测概率校准曲线','受试者工作特征曲线'])
        self.table.write_text('predicted,observed\n.7,.6\n.2,.1')
        def run(*args):
            return subprocess.run([sys.executable,ROOT/'bin/biofigure',*args,'--input',self.table],
                                  capture_output=True,text=True,timeout=30)
        good=run('find','--cards','--query','预测风险与实际比例一致吗')
        self.assertEqual(good.returncode,0,good.stderr)
        self.assertIn('predicted',good.stdout)
        self.assertNotIn('受试者工作特征',good.stdout)
        self.assertEqual(run('find','--cards','--query','ROC').returncode,1)
        blocked=json.loads(run('agent','plan','--request','ROC').stdout)
        self.assertFalse(blocked['references'])
        self.assertEqual(blocked['selection']['status'],'needs_context')
        self.assertFalse(blocked['render_authorized'])
        self.assertFalse(self.db.exists())
