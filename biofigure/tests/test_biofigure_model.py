"""End-to-end checks of fitted parameters, group isolation and hard scientific constraints."""
from pathlib import Path
from importlib.util import find_spec
import json
import os
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import analysis_policy as policy
import biofigure_model as net
import palette_select as palettes


@unittest.skipUnless(find_spec('numpy'),'optional local network uses numpy')
class FittedAgent(unittest.TestCase):
    def test_controlled_features_and_provenance(self):
        ctx = dict(request='每个个体的时间响应',data={'columns':['private_header','response']},
                   signature={'table_columns':.3},family='time-series')
        self.assertEqual(net.encode(ctx,True),net.encode(dict(ctx,family='network',case_id='case'),True))
        self.assertNotIn('private_header',str(net.encode(ctx)))
        self.assertIn('table_columns',net.encode(ctx))
        out=net.predict(ctx)
        self.assertTrue(out['table_features'])
        self.assertEqual(len(out['actions']),4)
        self.assertGreater(out['step'],0)
        self.assertFalse(out['render_authorized'])
        self.assertEqual(net.predict(dict(ctx,case_id='chosen'))['shortlist'],[])
        self.assertEqual(net.predict(dict(request='xyz123abc'))['shortlist'],[])
        self.assertIsNone(net.predict(ctx,ROOT/'atlas/missing-model.npz'))

    def test_split_keeps_transitive_components(self):
        from train_biofigure import merge_tables, partition
        groups=[[dict(id=str(i),verified_tables=keys)] for i,keys in enumerate([['a'],['b'],['c','a'],['b','c'],['d'],['e'],[]])]
        groups=merge_tables(groups)
        self.assertEqual(sorted(map(len,groups)),[1,1,1,4])
        sets=[{v for group in split for row in group for v in row['verified_tables']} for split in partition(groups)]
        self.assertEqual(sum(map(len,sets)),len(set.union(*sets)))

    def test_roles_and_gate_precedence(self):
        ctx=dict(request='比较随时间的响应',group=['g'],unit='fish',time='day',value='v',
                 family='time-series',data={'columns':['g','fish','day','v']})
        for sampling,expected in [('repeated','unit_trajectories'),('independent','independent_visits')]:
            state=dict(ctx,sampling=sampling)
            out=policy.recommend(state,net.predict(state))
            self.assertFalse(out['render_authorized'])
            self.assertIn(expected,[s['action'] for s in out['steps']])
            for bad in [dict(unit='absent'),dict(design={'status':'needs_context'}),dict(unit=None)]:
                invalid=dict(state,**bad)
                result=policy.recommend(invalid,net.predict(invalid)) or {}
                self.assertFalse({'prepare','rebuild',expected}&{s['action'] for s in result.get('steps',[])})
        edit=dict(ctx,stage='revision',request='请复核风险比的参照组与校正范围')
        got={s['action'] for s in policy.recommend(edit,net.predict(edit))['steps']}
        self.assertTrue({'audit_statistics','hold'}<=got)
        self.assertFalse(got & {'rebuild','preserve','prepare'})

    def test_cli_real_table_and_locked_colors(self):
        with tempfile.TemporaryDirectory() as td:
            folder=Path(td)
            (folder/'data.csv').write_text('group,id,t,value\nC,x,0,6\nC,x,1,2\nE,y,0,4\nE,y,1,5\n')
            cmd = [sys.executable,str(ROOT/'bin/biofigure'),'agent','plan','--request','时间序列，配色用B06',
                   '--input','data.csv','--unit','id','--time','t','--group','group','--value','value',
                   '--sampling','repeated','--color-by','group','--no-search']
            env=dict(os.environ,BIOFIGURE_PERSONAL_DB=str(folder/'isolated.sqlite'),BIOFIGURE_UPDATE_CHECK='off')
            result=json.loads(subprocess.check_output(cmd,cwd=td,env=env))
            self.assertTrue(result['model']['table_features'])
            self.assertEqual(result['palette_decision']['mapping'],dict(C='#184772',E='#F17C58'))
            self.assertIn('B06 深蓝·橙红·青绿',result['palette_reply'])
            self.assertIn('C #184772',result['palette_reply'])
            self.assertNotIn('深海珊瑚',result['palette_reply'])
            self.assertFalse(result['render_authorized'])
            self.assertFalse((folder/'isolated.sqlite').exists())


class NamedPalettes(unittest.TestCase):
    def test_same_prefix_for_all_address_forms(self):
        for p in palettes._library(palettes.LIB.read_bytes())['palettes']:
            if 'style_code' not in p:
                continue
            for text in (p['style_code'].lower(),p['label'],p['brief'],p['id']):
                with self.subTest(text=text):
                    selected=palettes.choose(request=text,kind='categorical',levels=list('ABCDE'),mark='stack')
                    self.assertEqual(selected['style_code'],p['style_code'])
                    self.assertEqual(list(selected['mapping'].values()),p['colors'][:5])
                    self.assertEqual(selected['stack_outline'],'outer')
            for n in range(1,7):
                selected=palettes.choose(palette_id=p['style_code'],kind='categorical',levels=list('ABCDEF')[:n])
                self.assertEqual(list(selected['mapping'].values()),p['colors'][:n])

    def test_codes_are_not_sample_ids_or_hex(self):
        lib=palettes._library(palettes.LIB.read_bytes())
        self.assertFalse(list(palettes.studio_mentions('样本B06和sample B07，X_B09 #B010AB #123B20',lib)))
        with self.assertRaises(ValueError):
            palettes.choose(request='B06',kind='categorical',levels=list('ABCDEFG'))
        with self.assertRaises(ValueError):
            palettes.choose(request='B07',kind='diverging',limits=[-1,1],center=0)
        gray=palettes.choose(request='黑白打印',kind='categorical',levels=list('ABCDE'))
        self.assertEqual(gray['style_code'],'B19')
        self.assertFalse(gray['alternatives'])

    def test_alternatives_vary_with_the_brief(self):
        slates=set()
        for style in palettes._library(palettes.LIB.read_bytes())['palettes']:
            if not style.get('style_code'):
                continue
            result=palettes.choose(kind='categorical',studio=True,levels=list('ABCDE'),
                                   request=style['brief'],mark='stack')
            ids=tuple(row['palette_id'] for row in result['alternatives'])
            if ids:
                self.assertNotIn(result['palette_id'],ids)
                slates.add(ids)
        self.assertGreaterEqual(len(slates),12)
