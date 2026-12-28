"""Behavioral checks for gallery design retrieval, independent of any live profile."""
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
from gallery_reference_cards import gallery_cards
from gallery_sources import collect
import gallery_ranking as ranking


def row(key,name,**extra):
    return dict(id=key,chart={'zh':name},intro={'zh':''},category='tree',image=key+'.png',
                thumbnail=key+'.png',**extra)


class Retrieval(unittest.TestCase):
    def test_clause_boundaries_and_topics(self):
        self.assertNotIn('expression', ranking.intent('用颜色表达日期')['topics'])
        self.assertIn('expression', ranking.intent('基因表达热图')['topics'])
        self.assertNotIn('map', ranking.intent('脑区切片地图')['marks'])
        self.assertIn('map', ranking.intent('地理分布地图')['marks'])
        self.assertIn('junction', ranking.intent('剪接覆盖和连接弧线')['details'])
        self.assertIn('grouped bars', ranking.positive_text('without dots, grouped bars'))
        self.assertIn('keep links', ranking.positive_text('without dots, keep links'))
        self.assertNotIn('dots', ranking.positive_text('violins, no inner boxes, dots or links'))

    def test_cached_paths_still_reject_invalid_segments(self):
        from gallery_cache import _relative
        for _ in range(2):
            self.assertEqual(_relative('images/key-1.png'), 'images/key-1.png')
            for name in ('../x', 'a/../x', 'a/.x', 'a//x', 'a/%2ex', 'a\\x', 'a\nx'):
                with self.assertRaises(ValueError, msg=repr(name)):
                    _relative(name)

    def setUp(self):
        t=tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.d=Path(t.name)
        self.profile=self.d/'isolated.sqlite'
        p=patch.dict(os.environ,BIOFIGURE_PERSONAL_DB=str(self.profile))
        p.start()
        self.addCleanup(p.stop)
        self.rows=[row('old','环形系统发育树＋环形热图＋径向柱图'),
                   row('base','环形系统发育树'),row('fan','扇形系统发育树＋丰度点环'),
                   row('wrong','环形聚类热图与树'),row('bare','柱状图'),
                   row('bars','横向分组堆叠柱状图'),row('new','分组柱状图与误差线'),
                   row('off','三组比较气泡图'),row('pie','系统发育树与饼图')]
        for i,r in enumerate(self.rows):
            Image.new('RGB',(22,18),(15*i,22,30)).save(self.d/r['image'])
        self.save()

    def save(self):
        (self.d/'gallery.json').write_text(json.dumps(dict(figures=self.rows)))

    def query(self,q,**kw):
        return gallery_cards(q,directory=self.d,offline=True,**kw)

    def test_order_independent_and_respects_requested_complexity(self):
        self.assertEqual(self.query("环形系统发育树")['results'][0]['gallery_id'],'base')
        q='找环形物种树，要复杂的组合图'
        def ids():
            return [v['gallery_id'] for v in self.query(q)['results']]
        first=ids()
        self.assertEqual(first[0],'old')
        self.rows.reverse()
        os.utime(self.d/'old.png',(1,1))
        self.save()
        self.assertEqual(first,ids())
        self.assertEqual(self.query("只要简单的环形进化树")['results'][0]['gallery_id'],'base')
        self.assertEqual(self.query('简单柱图')['results'][0]['gallery_id'],'bare')
        self.assertEqual(self.query('横向堆积柱图，分组')['results'][0]['gallery_id'],'bars')
        self.assertEqual(self.query('Grouped bars with error bars')['results'][0]['gallery_id'],'new')

    def test_technical_layer_exclusions_and_partial_match(self):
        self.assertEqual(self.query('物种树上要有泡泡糖图')['results'][0]['gallery_id'],'fan')
        self.assertEqual(self.query('radial phylogeny with heatmaps and bars')['results'][0]['gallery_id'],'old')
        result=self.query('系统发育树，不要饼图和柱图')['results']
        self.assertTrue(result)
        self.assertFalse({'pie','old','wrong','off'} & {r['gallery_id'] for r in result})
        result=self.query('物种树叠加饼图、热图和柱图')['results']
        self.assertEqual(result[0]['gallery_id'],'old')
        self.assertEqual(result[0]['missing'],['pie'])
        self.assertIn('未确认饼图',result[0]['selection_note'])

    def test_listing_does_not_depend_on_download_or_top_three(self):
        (self.d/'old.png').unlink()
        result=self.query('',inventory=True)
        self.assertEqual(len(result['results']),len(self.rows))
        result=self.query('环形物种树，叠加热图与柱图')
        self.assertEqual(result['unavailable_matches'][0]['gallery_id'],'old')
        self.assertFalse(result['results'])
        self.assertFalse(self.query('',inventory=True,reusable=True)['results'])
        self.assertFalse(self.profile.exists())

    def test_same_identity_and_hidden_alias_cannot_reappear_as_local(self):
        complete=[row('main','物种树',_aliases=['main','released'],_completed=True),
                  row('local','只有本机',_aliases=['local','other'],_completed=True)]
        public=[row('released','环形物种树')]
        with patch('gallery_completed.completed_rows',return_value=complete):
            found,_,_,info=collect(public,self.profile,False,True,None)
            self.assertEqual([r['id'] for r in found],['released','local'])
            self.assertEqual(info['linked_completed'],1)
            picked=collect(public,self.profile,False,True,'main')[0]
            self.assertEqual(picked[0]['id'],'main')
            with patch('gallery_web.read_curation',return_value=dict(hidden=['released'],edits={})):
                visible=collect(public,self.profile,False,True,None)[0]
                self.assertEqual([r['id'] for r in visible],['local'])

    def test_learning_features_are_independent_of_ids_and_recency(self):
        q=ranking.intent('简单柱状图')
        a=ranking.describe(dict(self.rows[4],date='2025-01-01',featured=True))
        b=ranking.describe(dict(self.rows[4],id='another',date='2027-01-01'))
        self.assertEqual(ranking.features(q,a,{}),ranking.features(q,b,{}))
        report=json.loads(ranking.WEIGHTS.read_bytes())
        self.assertGreater(report['pairs'],100)
        self.assertLess(report['history'][-1]['pair_loss'],report['history'][0]['pair_loss'])

    def test_specific_scientific_designs(self):
        for q,a,b in [
            ('用两个三角分别对比两组相关矩阵，上半边处理下半边对照','双分组上下三角相关矩阵','上三角相关矩阵'),
            ('Single ROC for one classifier, no cohort split','受试者工作特征曲线','双组ROC曲线'),
            ('NMDS and marginal boxplots','NMDS与边缘箱线图','分面小提琴叠加箱线图')]:
            self.rows=[row('old',a),row('new',b)]
            self.save()
            self.assertEqual(self.query(q)['results'][0]['gallery_id'],'old',q)


if __name__=='__main__': unittest.main()
