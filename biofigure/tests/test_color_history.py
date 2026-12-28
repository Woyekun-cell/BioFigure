"""Prove isolation, real renders, corrections and feedback-driven reranking."""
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

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import color_history as history
from palette_select import choose


class ColorMemoryTests(unittest.TestCase):
    def setUp(self):
        d=tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.root=Path(d.name)
        self.db=self.root/'profile.sqlite'
        env=patch.dict(os.environ,BIOFIGURE_PERSONAL_DB=str(self.db),BIOFIGURE_COLOR_HISTORY='on',
                       BIOFIGURE_UPDATE_CHECK='off')
        env.start()
        self.addCleanup(env.stop)
        self.opts=dict(kind='categorical',levels=list('ABCDE'),mark='stack',family='composition',diagnose=False)
        self.initial=choose(**self.opts)
        self.image=self.root/'proof.png'
        colors=[v for item in [self.initial,*self.initial['alternatives']] for v in item['mapping'].values()]
        im=Image.new('RGB',(30*len(colors),30))
        for i,c in enumerate(colors):
            im.paste(c,(i*30,0,i*30+30,30))
        im.save(self.image)
        self.keys=history.observe('composition','task-one',self.initial,self.image,comparison=True)

    def test_candidates_are_not_votes_or_collections(self):
        self.assertEqual(3,len(self.keys))
        self.assertFalse(self.db.exists())
        self.assertIsNone(history.train('composition','categorical'))
        self.assertEqual(self.initial,choose(**self.opts))
        self.assertEqual([],history.entries('other'))
        self.assertEqual([],history.entries('composition',self.root/'other.sqlite'))
        for i in range(3):
            history.observe('composition','task-one',self.initial,self.image,comparison=True)
        rows=history.entries('composition')
        self.assertEqual([1,1,1],[r['tasks'] for r in rows])
        self.assertEqual({'candidate'},{r['rating'] for r in rows})
        self.assertNotIn(str(self.image).encode(),history.location().read_bytes())

    def test_feedback_trains_and_can_be_withdrawn(self):
        selected=self.initial['alternatives'][1]
        history.rate('composition','task-one',self.keys[2],'prefer')
        outcome=choose(**self.opts)
        self.assertEqual(outcome['mapping'],selected['mapping'])
        trained=outcome['personal_ranking']
        self.assertEqual(trained['epochs'],8)
        self.assertEqual(trained['feedback_count'],1)
        self.assertLess(trained['training_loss'][-1],trained['training_loss'][0])
        self.assertEqual('biofigure-morandi-8',choose(**self.opts,request='莫兰迪')['palette_id'])
        history.rate('composition','task-one',self.keys[2],'avoid')
        rejected=choose(**self.opts)
        self.assertNotIn(selected['mapping'],[x['mapping'] for x in [rejected,*rejected['alternatives']]])
        self.assertEqual(1,rejected['personal_ranking']['feedback_count'])
        history.rate('composition','task-one',self.keys[2],'neutral')
        self.assertEqual(self.initial,choose(**self.opts))
        with self.assertRaises(ValueError):
            history.rate('other','task-one',self.keys[0],'prefer')

    def test_cli_history_real_preview_and_replan(self):
        def call(*args):
            return json.loads(subprocess.check_output([sys.executable,str(ROOT/'bin/biofigure'),*args],cwd=self.root))
        try:
            import matplotlib
        except ImportError:
            self.skipTest('Matplotlib unavailable')
        out=self.root/'chart.png'
        result=call('palette','--mark','stack','--family','composition','--levels','A','B','C','D','E',
                    '--preview',str(out),'--task','new','--request','柔和低饱和多色相')
        self.assertEqual(result['stack_outline'],'outer')
        self.assertEqual(len(result['candidate_ids']),3)
        reused=call('palette','--candidate',result['candidate_ids'][0],'--family','composition',
                    '--levels','B','A','E','--mark','stack')
        self.assertEqual(reused['mapping'],{k:result['mapping'][k] for k in 'BAE'})
        rated=call('agent','rate','--candidate',result['candidate_ids'][0],'--family','composition',
                   '--rating','prefer','--task','new')
        self.assertFalse(rated['accepted_artifact'])
        next_plan=call('agent','plan','--family','composition','--request','绘制堆叠柱',
                       '--levels','A','B','C','D','E','--no-search')
        self.assertEqual(next_plan['color_candidates'][0]['id'],result['candidate_ids'][0])
        self.assertEqual(next_plan['palette_decision']['personal_ranking']['epochs'],8)
        self.assertFalse(next_plan['render_authorized'])

    def test_revision_retains_explicit_request_even_if_model_abstains(self):
        def review(text):
            return json.loads(subprocess.check_output([sys.executable,str(ROOT/'bin/biofigure'),'agent','review',
                '--artifact',str(self.image),'--family','composition','--issue',text],cwd=self.root))
        color=review('看不清楚，能不能把色彩再改一下')
        self.assertEqual(color['stage'],'revision')
        self.assertIn('标签映射',str(color['policy']['explicit_revision_checks']))
        stats=review('请直接加星号')
        self.assertIn('原始结果表',str(stats['issues']))
        self.assertFalse(stats['render_authorized'])
        self.assertFalse(stats['accepted_artifact'])

    def test_no_data_from_invalid_image_or_disabled_history(self):
        before=history.location().read_bytes()
        with self.assertRaises(OSError):
            history.observe('composition','bad',self.initial,self.root/'none.png')
        with patch.dict(os.environ,BIOFIGURE_COLOR_HISTORY='off'):
            self.assertEqual(history.entries('composition'),[])
            self.assertEqual(history.observe('other','x',self.initial,self.image),[])
        self.assertEqual(history.location().read_bytes(),before)


if __name__=='__main__':
    unittest.main()
