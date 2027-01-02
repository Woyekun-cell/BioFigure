"""Regression checks for the subordinate BioFigure mechanism workflow."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import mechanism as m
import mechanism_library as lib
from route_figure import route


class MechanismTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.work=Path(tmp.name)
        self.run_dir=self.work/'v01'
        self.scene=json.loads((lib.REF/'example.json').read_bytes())
        self.db=self.work/'profile.sqlite'

    def cli(self,*args,code=0):
        env=dict(os.environ,BIOFIGURE_PERSONAL_DB=str(self.db),BIOFIGURE_UPDATE_CHECK='off',
                 PYTHONDONTWRITEBYTECODE='1',BIOFIGURE_COLOR_HISTORY='on')
        out=subprocess.run([sys.executable,str(ROOT/'bin/biofigure'),*map(str,args)],cwd=self.work,
                           env=env,capture_output=True,text=True,timeout=30)
        self.assertEqual(out.returncode,code,out.stderr+out.stdout[:400])
        self.assertNotIn('Traceback',out.stderr)
        return json.loads(out.stdout) if out.stdout else out.stderr

    def test_agent_and_request_routes(self):
        note=self.cli('agent','plan','--request','用ImageGen画一张跨膜转运机制图，再转可编辑 PPTX')
        self.assertEqual((note['mode'],note['layout']),('both','traffic'))
        self.assertFalse(note['render_authorized'])
        self.assertTrue((ROOT/note['skill']).is_file())
        self.assertTrue(all('/licenses/by/4.0/' in r['license'] for r in note['references']))
        self.assertIn(m.SKILL, route(dict(primary_domain=m.FAMILY,primary_role='mechanism',
                                           backend='R',operation='review'))['modules'])
        self.assertFalse(m.route('只要热图，不要机制图'))
        self.assertFalse(m.route('按组统计细胞比例，画堆叠柱状图'))
        self.assertFalse(m.route('对照着机制图的配色画图','BENCH-protein-1'))

    def test_blind_plan_skips_reference_access(self):
        q='先不要看人家的机制图，用 ImageGen 画完之后对比，也看看提示词。'
        self.assertTrue(m.route(q))
        with patch.object(lib,'library',side_effect=AssertionError('read reference library')):
            p=m.plan(q)
        self.assertTrue(p['blind'])
        self.assertEqual(p['mode'],'imagegen')
        self.assertFalse(p['pinned'])
        for k in ['references','images','studies']:
            self.assertEqual(p[k],[])
        self.assertNotIn('color_candidates',self.cli('agent','plan','--request',q))
        self.assertEqual(m.plan('盲画机制图，先只要提示词')['mode'],'prompt')
        self.assertFalse(m.plan('参考原图重画机制图',no_search=True)['blind'])
        for kw in [{'case':'GA-001'}, {'images':[self.work/'missing.jpg']}, {'source':self.work/'a.pdf'}]:
            with self.assertRaisesRegex(ValueError,'盲画'):
                m.plan('盲画机制图',**kw)

    def test_abstract_only_is_not_a_graphical_abstract_reference(self):
        for q in ('根据这篇论文画一张机制图','仅根据文字摘要，用 ImageGen 画机制图','直接通过论文的摘要生成机制图','只读摘要，用 ImageGen 画一张图','从摘要生成图形摘要',
                  'Draw a mechanism diagram from the abstract only','只用这段摘要来生图'):
            with self.subTest(q=q):
                self.assertTrue(m.route(q))
                p=m.plan(q)
                self.assertTrue(p['blind'] and p['abstract_only'])
                self.assertEqual(p['images']+p['studies']+p['references'],[])
                self.assertIn('abstract only',p['steps'][0])
                self.assertNotIn('按正文确定',' '.join(p['needs_review']))
        for q in ('根据论文全文生成机制图','参考作者的图形摘要生成机制图','不要只读摘要，参考全文画机制图','Use a graphical abstract as reference'):
            self.assertFalse(m.plan(q)['abstract_only'])
        p=self.cli('agent','plan','--request','只看论文摘要画机制图，不看原图')
        self.assertNotIn('color_candidates',p)
        self.assertNotIn('保留指定图',p['art_direction'])

    def test_abstract_claim_sources_are_bounded(self):
        c=dict(claim='Local evidence',source='S1,S3',anchors=['tc','ts'])
        s=dict(self.scene,abstract_sentences=3,claims={'site':c})
        m.validate(s)
        for source in ('S0','S4','Fig. 2','S2,正文','P1'):
            with self.assertRaises(ValueError):
                m.validate(dict(s,claims={'site':dict(c,source=source)}))
        with self.assertRaises(ValueError):
            m.validate(dict(self.scene,abstract_sentences=3))

    def test_action_and_time_have_distinct_instructions(self):
        s=self.scene
        def edge(a,b,k,**fields):
            return dict(start=a,end=b,kind=k,source='PRIVATE',evidence='direct',**fields)
        s['relations']=[edge('k-protein','tc','modify',mark='P on S14'),
                        edge('tc','ts','transport',via='the pore'),
                        edge('ts','xs','deposit',mark='H3K27me3 on histone tails'),
                        dict(edge('control','stimulus','order'),evidence='descriptive')]
        s['layout']='sequence'
        m.validate(s)
        p=m.prompt(s)
        for cue in ['P on S14','H3K27me3 on histone tails','uninterrupted','the pore','no arrowhead','deposition']:
            self.assertIn(cue,p)
        self.assertNotIn('PRIVATE',p)
        for e in [s['relations'][0],s['relations'][2]]:
            for update in [dict(mark=''),dict(evidence='association')]:
                with self.assertRaises(ValueError):
                    m.validate(dict(s,relations=[dict(e,**update)]))

    def test_fixed_anatomy_counts_checked_per_view(self):
        s=self.scene
        for key in ('tc','ts'):
            s['entities'][key].update(unit='visible lobes',count=2)
        for value in (0,-1,True,2.5,'2'):
            with self.assertRaises(ValueError):
                m.validate(dict(s,entities={**s['entities'],'ts':dict(s['entities']['ts'],count=value)}))
        m.build(s,self.run_dir)
        self.assertIn('exactly 2 visible lobes',m.prompt(s))
        img=self.run_dir/'figure.png'
        Image.new('RGB',(120,120),'white').save(img)
        form=m.inspection(self.run_dir,img)
        self.assertEqual(form['counts'],{'tc':None,'ts':None})
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),
                    connectors=[m.mark(s['relations'][0])],checks=dict.fromkeys(m.CHECKS,True),
                    readback={k:dict(ok=True,seen='examined') for k in form['readback']})
        for observed in ({},{'tc':2,'ts':3},{'tc':2.0,'ts':2},{'tc':2}):
            form['counts']=observed
            self.assertEqual(m.compare(self.run_dir,img,form)['status'],'revise')
        form['counts']={'tc':2,'ts':2}
        self.assertEqual(m.compare(self.run_dir,img,form)['status'],'matches_recorded_observations')

    def test_claims_need_visible_anchors_and_separate_observations(self):
        c=dict(claim='PRIVATE statement',source='PRIVATE source',anchors=['tc','ts'],
               cue='Keep the teal shapes at aligned landmarks.')
        s=dict(self.scene,claims={'position':c})
        for update in [dict(anchors=['missing']),dict(anchors=[]),dict(source=''),dict(cue=' ')]:
            with self.assertRaises(ValueError):
                m.build(dict(s,claims={'position':dict(c,**update)}),self.run_dir)
        m.build(s,self.run_dir)
        self.assertIn('PRIVATE statement',(self.run_dir/'evidence.txt').read_text())
        self.assertNotIn('PRIVATE',m.prompt(s))
        self.assertIn(c['cue'],m.prompt(s))
        img=self.run_dir/'figure.png'
        Image.new('RGB',(180,120),'white').save(img)
        form=m.inspection(self.run_dir,img)
        self.assertEqual(form['claims']['position'],dict(verdict=None,seen=''))
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),
                    connectors=[m.mark(s['relations'][0])],checks=dict.fromkeys(m.CHECKS,True),
                    readback={k:dict(ok=True,seen='examined') for k in form['readback']})
        for v,seen in [('clear',''),('partial','right label ambiguous'),('wrong','swapped'),('missing','left absent'),('nonsense','text')]:
            form['claims']['position']=dict(verdict=v,seen=seen)
            self.assertEqual(m.compare(self.run_dir,img,form)['status'],'revise')
        form['claims']['position']=dict(verdict='clear',seen='same teal shape on both membranes')
        self.assertEqual(m.compare(self.run_dir,img,form)['claim_counts'],{'clear':1})
        self.assertEqual(m.compare(self.run_dir,img,form)['status'],'matches_recorded_observations')
        del form['claims']
        self.assertEqual(m.compare(self.run_dir,img,form)['status'],'revise')

    def test_non_rendering_and_editable(self):
        for q,mode in [
                ('机制图，先给我 ImageGen 提示词，不要真的生图','prompt'),
                ('A mechanism diagram prompt only','prompt'),
                ('不要用 ImageGen，直接做可编辑机制图','editable'),
                ('不用ImageGen直接可编辑','editable'),
                ('新画图形摘要，只要 SVG','editable'),
                ('机制图先生成底图再重建成可编辑 SVG','both'),
                ('用 BioFigure 把这段结果画成机制图，预测关系用虚线，先生成再做可编辑稿','both'),
                ('先画一张机制图再给我做个可编辑的 PPTX','both'),
                ('先生成可编辑 SVG 再导出为 PPTX','editable'),
                ('不用 ImageGen，先画机制图再转成 SVG','editable'),
                ('Generate a mechanism diagram, then convert to editable PPTX','both'),
                ('ImageGen 新画机制图，无需可编辑版','imagegen'),
                ('暂时只用 Image Generator 复刻这张机制图，可编辑以后说','imagegen'),
                ('先用 ImageGen 画机制图，等我确认后再做可编辑版本','imagegen'),
                ('用 ImageGen 复刻机制图的光影，不用 SVG','imagegen'),
                ('仅用 ImageGen 生成机制图的提示词','prompt'),
                ('按实验分组画机制图','imagegen')]:
            with self.subTest(q=q):
                self.assertEqual(m.mode_for(q),mode)
                if mode in ('editable','prompt'):
                    self.assertFalse(any('host image_gen' in s for s in m.plan(q)['steps']))

    def test_specified_reference_has_priority(self):
        note=self.cli('agent','plan','--request','按GA-079复刻成可编辑稿，保留问号，不用 ImageGen')
        self.assertTrue(note['pinned'])
        self.assertEqual(note['mode'],'editable')
        self.assertEqual([r['id'] for r in note['references']],['GA-079'])
        self.assertEqual(note['studies'],[])
        with self.assertRaises(ValueError):
            m.plan('用GA-051重画机制图')
        with self.assertRaises(ValueError):
            m.plan('用GA-002重画机制图',case='GA-071')
        self.assertFalse(m.plan('不查库，画一张双状态机制图')['references'])

    def test_reading_cautions_for_qualified_claims(self):
        cases=[
            ('A 不激活 B，尚不能证明二者有直接关系','否定'),
            ('只在处理组检测，基线未测','未测'),
            ('刺激后先后出现 A 和 B','先后'),
            ('A 与 B 二者相关但方向不明','方向不明'),
            ('Only A was measured. B was not tested.','未测')]
        for text,cue in cases:
            with self.subTest(text=text):
                self.assertIn(cue,' '.join(m.plan('用 ImageGen 绘制机制图。'+text)['needs_review']))
        self.assertIn('高光',m.plan('重画这张机制图，保留高光层次')['art_direction'])
        self.assertNotIn('高光',m.plan('机制图，纯平面，不加高光')['art_direction'])
        self.assertNotIn('高光',m.plan('机制图不要高光')['art_direction'])
        with self.assertRaises(ValueError):
            conflict=dict(self.scene['relations'][1],kind='activate',evidence='direct',start='xs',end='ts')
            m.validate(dict(self.scene,relations=self.scene['relations']+[conflict]))
        # Two explicitly supported directions remain possible.
        m.validate(dict(self.scene,relations=[conflict,dict(conflict,start='ts',end='xs')]))

    def test_non_catalog_image_is_not_replaced(self):
        f=self.work/'ref.png'
        Image.new('RGBA',(130,92),(44,56,67,0)).save(f)
        note=m.plan('这一张上皮机制图做成可编辑 SVG',images=[f])
        self.assertEqual(note['images'][0]['pixels'],[130,92])
        self.assertEqual(note['images'][0]['bounds'],[])
        self.assertEqual(note['references']+note['studies'],[])

    def test_diagram_style_and_reference_scope(self):
        for text in ('用 ImageGen 画科研机制图','把上一张机制图改成 BioRender 风格，不要太多光影',
                     'Bio Render 风格画嗅觉上皮示意图','Use BioRender style for this mechanism illustration'):
            with self.subTest(text=text):
                self.assertTrue(m.route(text))
                note=m.plan(text)
                self.assertEqual(note['mode'],'imagegen')
                self.assertIn('BioRender',note['art_direction'])
                self.assertNotIn('接触阴影',note['art_direction'])
        self.assertFalse(m.route('用 BioRender 的配色画热图'))
        self.assertIn('原图',m.plan('按这张图修正膜上的箭头')['art_direction'])
        self.assertNotIn('BioRender',m.plan('机制图不要 BioRender，改为水彩')['art_direction'])
        self.assertIn('高光',m.plan('请画有高光和立体感的机制图')['art_direction'])

    def test_default_scene_uses_matte_style_and_removes_old_lighting(self):
        default={k:v for k,v in self.scene.items() if k not in ('style','lighting')}
        m.validate(default)
        p=m.prompt(default)
        self.assertIn('BioRender-style 2D',p)
        self.assertIn('matte fills',p)
        self.assertIn('never arrowheads',p)
        self.assertIn('dashed single arrow',p)
        self.assertEqual(m.prompt(dict(default,style='BioRender',lighting='Old photorealistic lighting.')),p)
        self.assertEqual(m.prompt(self.scene),p)
        custom=m.prompt(dict(default,style='Watercolor study.',lighting='Explicit light.'))
        self.assertNotIn('BioRender',custom)
        self.assertIn('Explicit light.',custom)

    def test_surface_direction_respects_local_changes(self):
        for request in ('刚才那张机制图只改箭头','这张图去掉高光，其余保留','上一张 BioRender 机制图，只改箭头'):
            direction=m.plan(request,no_search=True)['art_direction']
            self.assertIn('保留其余',direction)
            self.assertNotIn('保留体积和高光',direction)
        self.assertIn('线稿',m.plan('BioRender 机制图，纯线稿')['art_direction'])
        self.assertIn('水彩',m.plan('这张图改成水彩，不要高光')['art_direction'])
        self.assertNotIn('高光层次',m.plan('画机制图，去掉高光')['art_direction'])
        self.assertIn('BioRender',m.plan('不查库，画机制图')['art_direction'])

    def test_surface_cues_only_style_named_instances(self):
        a,b=list(self.scene['entities'])[:2]
        baseline=m.prompt(self.scene)
        self.assertIn('occlusion',baseline)
        for surface,cue in [('membrane','pore'),('cell','pale wash'),('condensate','density'),
                            ('filament','underpass'),('protein','recess')]:
            self.scene['entities'][a]['surface']=surface
            self.scene['entities'][b]['surface']=surface
            m.validate(self.scene)
            self.assertEqual(m.prompt(self.scene).count(cue),2)
            custom=m.prompt(dict(self.scene,style='Line art only.'))
            self.assertNotIn(cue,custom)
            self.assertNotIn('strong color',custom)
            self.assertNotIn('and colors',custom)
        for invalid in ('',[],None,'shiny'):
            self.scene['entities'][a]['surface']=invalid
            with self.assertRaisesRegex(ValueError,'surface'):
                m.validate(self.scene)

    def test_surface_readback_checks_each_instance_independently(self):
        for key in ('ts','xs'):
            self.scene['entities'][key]['surface']='protein'
        for version in ('old','custom','current','claims'):
            run=self.work/version
            s=dict(self.scene,mode='imagegen')
            if version=='custom':
                s['style']='Ink lines'
            if version=='claims':
                s['claims']={'where':dict(claim='Compare locations',source='S1',anchors=['ts','xs'])}
            manifest=m.build(s,run)
            if version=='old':
                manifest.pop('check_surfaces',None)
                (run/'manifest.json').write_text(m.pretty(manifest))
            f=run/'figure.png'
            Image.new('RGB',(96,128),'teal').save(f)
            form=m.inspection(run,f)
            form.update(labels=s['labels'],issues=[],checks=dict.fromkeys(m.CHECKS,True),
                        locations=dict.fromkeys(s['entities'],True),
                        connectors=[dict(start='k-protein',end='ts',tip='arrow',stroke='dashed')],
                        readback={k:dict(ok=True,seen='Manually inspected.') for k in ('meaning','appearance')})
            if version in ('old','custom'):
                self.assertNotIn('surfaces',form)
                self.assertEqual(m.compare(run,f,form)['status'],'matches_recorded_observations')
                continue
            if version=='claims':
                form['claims']['where'].update(verdict='clear',seen='Distinct labels')
            self.assertEqual(set(form['surfaces']),{'ts','xs'})
            self.assertEqual(form['surfaces']['ts'],dict(ok=None,seen=''))
            good={k:dict(ok=True,seen='Visible lobe on '+k) for k in ('ts','xs')}
            for bad in (None,{},[1],dict(good,extra={}),dict(good,xs={}),dict(good,xs=dict(ok=1,seen='yes')),
                        dict(good,ts=dict(ok=True,seen='  ')),dict(good,xs=dict(ok=False,seen='shine'))):
                review=m.compare(run,f,dict(form,surfaces=bad))
                self.assertEqual(review['readback'],dict(appearance=False,meaning=True))
                self.assertEqual(review['status'],'revise')
                if version=='claims':
                    self.assertEqual(review['claim_counts'],{'clear':1})
            self.assertEqual(m.compare(run,f,dict(form,surfaces=good))['status'],'matches_recorded_observations')

    def test_detailed_mechanisms_keep_local_modelling(self):
        s=dict(self.scene,mode='imagegen')
        s['entities']['control']['surface']='cell'
        s['entities']['tc']['surface']='membrane'
        p=m.prompt(s)
        for phrase in ('adjacent tones','internal landmarks','lipid heads','foreground','occlusion','vector'):
            self.assertIn(phrase,p)
        self.assertNotIn('broad soft highlights',p)
        self.assertNotIn('Leave open faces even',p)
        self.assertNotIn('Shrink side details first',p)
        self.assertNotIn('adjacent tones',m.prompt(dict(s,style='Flat line art')))
        plan=m.plan('上一张 WNK1 机制图质感不如第一张，保留结构，BioRender 风格重画',no_search=True)
        self.assertIn('层次',plan['art_direction'])
        self.assertIn('基准',' '.join(plan['needs_review']))
        self.assertNotIn('高光层次',m.plan('BioRender 机制图，纯线稿')['art_direction'])

    def test_vector_appearance_is_separate_from_file_format(self):
        for phrase in ('矢量图的形式','矢量插图风格','矢量感','vector-style'):
            q='用 ImageGen 画细胞机制图，'+phrase+'，稍微加一点立体感，不要明显光效'
            a=m.plan(q,no_search=True)
            self.assertEqual(a['mode'],'imagegen')
            self.assertIn('相邻色阶',a['art_direction'])
            self.assertNotIn('保留体积和高光',a['art_direction'])
        self.assertEqual(m.mode_for('用 ImageGen 画机制图，同时交付矢量图格式'),'both')
        self.assertEqual(m.mode_for('矢量图风格，输出可编辑 SVG 机制图'),'editable')
        self.assertEqual(m.mode_for('转可编辑矢量图'),'editable')
        self.assertNotIn('高光层次',m.art_direction('一点点立体感，去掉明显光效',False))
        s=dict(self.scene)
        s['entities']['control']['surface']='cell'
        s['entities']['stimulus']['surface']='cell'
        self.assertIn('same organelle landmarks',m.prompt(s))
        self.assertNotIn('same organelle landmarks',m.prompt(dict(s,style='Line art only')))

    def test_revision_checks_the_chosen_image_and_visual_losses(self):
        src=self.work/'private-A.png'
        Image.new('RGB',(130,98),'mintcream').save(src)
        spec=dict(preserve={'landmarks':'Preserve local folds.'},improve={'flow':'Separate the arrow tips.'})
        s=dict(self.scene,mode='imagegen',revision=spec)
        for invalid in (None,{},dict(spec,preserve={}),dict(spec,improve=[]),dict(spec,improve={'flow':''}),
                        dict(spec,improve={'landmarks':'Retain folds.'})):
            with self.assertRaises(ValueError):
                m.validate(dict(s,revision=invalid))
        with self.assertRaises(ValueError):
            m.build(s,self.run_dir)
        with self.assertRaises(ValueError):
            m.build(self.scene,self.run_dir,baseline=src)
        input_file=self.work/'revision.json'
        input_file.write_text(m.pretty(s))
        manifest=self.cli('mechanism','build',input_file,'--output',self.run_dir,'--baseline',src)
        self.assertEqual(manifest['baseline_sha256'],m.digest(src))
        prompt=(self.run_dir/'prompt.txt').read_text()
        self.assertIn('Preserve local folds.',prompt)
        self.assertIn('Separate the arrow tips.',prompt)
        self.assertNotIn('private-A',prompt)
        self.assertNotIn(m.digest(src),prompt)
        f=self.run_dir/'figure.png'
        Image.new('RGB',(130,98),'azure').save(f)
        form=m.inspection(self.run_dir,f)
        self.assertEqual(form['baseline_sha256'],m.digest(src))
        self.assertEqual(form['comparison']['landmarks'],dict(ok=None,seen=''))
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),
                    checks=dict.fromkeys(m.CHECKS,True),
                    readback={k:dict(ok=True,seen='checked') for k in form['readback']},
                    connectors=[dict(start='k-protein',end='ts',tip='arrow',stroke='dashed')])
        notes={'landmarks':dict(ok=True,seen='Same folds in A and the revision.'),
               'flow':dict(ok=True,seen='Now two distinct tips.')}
        form['comparison']=notes
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')
        for change in (dict(comparison={}),dict(comparison=dict(notes,extra={})),
                       dict(comparison=dict(notes,landmarks=dict(ok=True,seen=' '))),
                       dict(comparison=dict(notes,flow=dict(ok=False,seen='tips overlap'))),
                       dict(baseline_sha256='0'*64),dict(comparison=None)):
            result=m.compare(self.run_dir,f,{**form,**change})
            self.assertEqual(result['status'],'revise')
            self.assertEqual(result['readback'],dict(meaning=True,appearance=False))
        form['image']=m.inspection(self.run_dir,src)['image']
        self.assertEqual(m.compare(self.run_dir,src,form)['status'],'revise')

    def test_reexport_is_only_a_hint_and_respects_search_optout(self):
        f=self.work/'ref.png'
        img=Image.new('L',(51,51),255)
        img.paste(60,(9,6,24,33))
        img.save(f)
        bits=lib.fingerprint(img)
        self.assertIsNone(lib.near_duplicate(bits,{'a':bits,'b':bits}))
        self.assertIsNone(lib.near_duplicate(bits,{'a':bits}))
        with patch.object(lib,'originals',return_value={'GA-001':bits,'GA-002':0}) as index:
            note=m.plan('按这张图做可编辑的机制图',images=[f])
            self.assertIsNone(note['images'][0]['exact_id'])
            self.assertEqual(note['images'][0]['tentative_match']['id'],'GA-001')
            self.assertEqual(note['references']+note['studies'],[])
            for query,kwargs in [('不查库画机制图',{}),('机制图',dict(no_search=True)),
                                 ('用 GA-002 做机制图',{})]:
                out=m.plan(query,images=[f],**kwargs)
                self.assertNotIn('tentative_match',out['images'][0])
            index.assert_called_once()

    def test_exact_editable_source_by_hash(self):
        svg=self.work/'renamed.svg'
        svg.write_text('<svg xmlns="http://www.w3.org/2000/svg"/>')
        vector={'cases':{'GA-001':{'svg':svg.name,'sha256':lib.digest(svg)}}}
        (self.work/'graphical-abstract-vectors.json').write_text(json.dumps(vector))
        with patch.object(lib,'ART',self.work):
            note=m.plan('复刻为可编辑稿',images=[svg])
        self.assertEqual(note['images'][0]['exact_id'],'GA-001')
        self.assertEqual(note['references'][0]['files']['svg'],str(svg.resolve()))

    def test_sources_and_language_model(self):
        cases=lib.library()
        model=json.loads(lib.MODEL.read_bytes())
        self.assertEqual(len(cases),model['annotated_cases'])
        self.assertEqual(set(r['layout'] for r in cases.values()),set(lib.LAYOUTS))
        self.assertEqual(model['leave_doi_out']['queries'],len(cases)*2)
        self.assertEqual(len({v['doi'] for v in cases.values()}),model['papers'])
        for f in (lib.GA,lib.REF/'lessons.tsv',lib.REF/'compositions.json'):
            self.assertEqual(lib.digest(f),model['training_files'][f.name])
        papers=json.loads((lib.REF/'studies.json').read_bytes())['cases']
        self.assertTrue(all(r['doi'].startswith('10.') and r['layout'] in lib.LAYOUTS for r in papers))
        self.assertEqual(len(papers),len(set(r['figure_sha256'] for r in papers)))
        self.assertFalse({p['doi'] for p in papers}&{r['doi'] for r in cases.values()})

    def test_scientific_painting_and_ungrounded_connections(self):
        s=dict(self.scene,mode='imagegen',focus='Read the two T locations first.',style='Anatomical atlas.',
               lighting='Reflected light within the tissue. Soft contact shadows.')
        p=m.prompt(s)
        self.assertLess(p.index(s['focus']),p.index(s['style']))
        self.assertIn(s['lighting'],p)
        self.assertNotIn('decorative frames, shadows',p)
        self.assertNotIn('[ts] to [xs]',p)
        self.assertNotIn('k-protein',p)
        self.assertIn('dashed single arrow',p)
        self.assertIn('NO line or arrow',p)
        for key in ('focus','lighting'):
            with self.assertRaises(ValueError):
                m.build({**s,key:[]},self.run_dir)
        flat=m.prompt({k:v for k,v in dict(s,style='Flat ink only').items() if k!='lighting'})
        self.assertNotIn('contact shadows',flat)

    def test_readback_separates_appearance_from_mechanism(self):
        s=dict(self.scene,mode='imagegen',focus='Read the two T locations first.')
        m.build(s,self.run_dir)
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,128),'teal').save(f)
        form=m.inspection(self.run_dir,f)
        form.update(labels=['K','X','T','Lumen','Control','Stimulus'],issues=[],
                    checks=dict.fromkeys(m.CHECKS,True),locations=dict.fromkeys(s['entities'],True),
                    connectors=[dict(start='k-protein',end='ts',tip='arrow',stroke='dashed')])
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'revise')
        form['readback']={'meaning':dict(ok=True,seen='Two positions. No T to X arrow.'),
                          'appearance':dict(ok=False,seen='Flat fill erased the membrane rim.')}
        result=m.compare(self.run_dir,f,form)
        self.assertEqual(result['status'],'revise')
        self.assertEqual(result['readback'],dict(meaning=True,appearance=False))
        form['readback']['appearance']=dict(ok=True,seen='')
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'revise')
        form['readback']['appearance']['seen']='Distinct edge lights and clean text.'
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')
        (self.run_dir/'observations.json').write_text(m.pretty(form))
        self.assertEqual(m.status(self.run_dir)['runs'][0]['readback'],dict(meaning=True,appearance=True))

    def test_old_readback_is_preserved_without_art_verdict(self):
        m.build(self.scene,self.run_dir)
        path=self.run_dir/'manifest.json'
        manifest=json.loads(path.read_bytes())
        del manifest['review_version']
        path.write_text(m.pretty(manifest))
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,128),'teal').save(f)
        form=m.inspection(self.run_dir,f)
        self.assertNotIn('readback',form)
        form.update(labels=['K','X','T','Lumen','Control','Stimulus'],issues=[],
                    checks=dict.fromkeys(m.CHECKS,True),locations=dict.fromkeys(self.scene['entities'],True),
                    connectors=[dict(start='k-protein',end='ts',tip='arrow',stroke='dashed')])
        result=m.compare(self.run_dir,f,form)
        self.assertEqual(result['status'],'matches_recorded_observations')
        self.assertEqual(result['readback'],{})

    def test_direction_level_and_local_evidence(self):
        self.scene['message']='local path SECRET'
        self.scene['relations'][0]['source']='private evidence SECRET'
        m.build(self.scene,self.run_dir)
        prompt=(self.run_dir/'prompt.txt').read_text()
        self.assertNotIn('SECRET',prompt)
        self.assertIn('SECRET',(self.run_dir/'evidence.txt').read_text())
        self.assertIn('dashed single arrow',prompt)
        self.assertIn('NO line or arrow',prompt)
        with self.assertRaises(FileExistsError):
            m.build(self.scene,self.run_dir)
        m.build(dict(self.scene,mode='editable'),self.work/'v02')
        self.assertFalse((self.work/'v02/prompt.txt').exists())

    def test_reused_svg_is_not_opened_as_a_raster(self):
        source=self.work/'figure.svg'
        source.write_text('<svg xmlns="http://www.w3.org/2000/svg"/>')
        res=m.plan('把这个机制图转可编辑，两个读出只有表达相关，其他是预测',source=source)
        self.assertTrue(res['images'][0]['needs_rendered_preview'])
        self.assertEqual(res['references']+res['studies'],[])
        self.assertGreaterEqual(len(res['needs_review']),3)

    def test_edges_checked_before_writing(self):
        for changes in [dict(kind='activate',evidence='association'),dict(kind='transport'),
                        dict(start='missing'),dict(end='unknown'),dict(source=' '),
                        dict(kind='inhibit',evidence='unresolved'),dict(kind='bind',evidence='association')]:
            with self.subTest(changes=changes):
                s=dict(self.scene,relations=[{**self.scene['relations'][0],**changes}])
                with self.assertRaises(ValueError):
                    m.build(s,self.run_dir)
                self.assertFalse(self.run_dir.exists())
        self.scene['entities']['ts']['parts']=['tc-a']
        with self.assertRaises(ValueError):
            m.validate(self.scene)

    def test_cell_fate_and_paracrine_signalling_are_not_transport(self):
        q='只看摘要，用 ImageGen 画一张科研机制图。肿瘤细胞转分化后通过多细胞旁分泌反馈促进肿瘤进展'
        self.assertEqual(m.plan(q)['layout'],'circuit')
        self.assertEqual(m.plan(q,layout='focus')['layout'],'focus')
        self.assertEqual(m.plan('只看摘要画机制图，分泌囊泡跨膜转运')['layout'],'traffic')

    def test_requirements_and_unsigned_regulation_need_visible_verbs(self):
        for kind,verb in [('required_for','required for'),('regulate','controls entry'),('fate','changes fate')]:
            e=dict(start='k-protein',end='ts',kind=kind,evidence='direct',source='local only')
            s=dict(self.scene,relations=[e],layout='branches')
            with self.assertRaises(ValueError):
                m.validate(s)
            e['label']=verb
            with self.assertRaises(ValueError):
                m.validate(s)
            s['labels']=[*s['labels'],verb]
            m.validate(s)
            p=m.prompt(s)
            self.assertIn('on this connector',p)
            self.assertIn('central fork',p)
            self.assertNotIn('local only',p)
            self.assertEqual(m.mark(e)['label'],verb)
            e['evidence']='association'
            with self.assertRaises(ValueError):
                m.validate(s)

    def test_claim_link_coverage_and_reversed_or_missing_targets(self):
        s=self.scene
        c=dict(source='S1',claim='A regulator has two targets',anchors=['k-protein','ts','tc'],
               links=[['k-protein','recruit','ts'],['k-protein','recruit','tc']])
        s['claims']={'both':c}
        with self.assertRaisesRegex(ValueError,'both'):
            m.build(s,self.run_dir)
        self.assertFalse(self.run_dir.exists())
        s['relations'].append(dict(s['relations'][0],end='tc'))
        m.validate(s)
        for bad in [[['tc','recruit','k-protein']],[['k-protein','activate','tc']],
                    [['ts','coobserve','xs']],[],['tc'],[['k-protein','tc']]]:
            with self.assertRaises(ValueError):
                m.validate(dict(s,claims={'both':dict(c,links=bad)}))

    def test_missing_relation_label_blocks_clear_even_if_text_appears_elsewhere(self):
        e=dict(start='k-protein',end='ts',kind='required_for',label='required for',
               evidence='direct',source='S1')
        c=dict(source='S1',claim='X is necessary',anchors=['k-protein','ts'],
               links=[['k-protein','required_for','ts']])
        s=dict(self.scene,labels=[*self.scene['labels'],e['label']],relations=[e],claims={'need':c})
        m.build(s,self.run_dir)
        img=self.run_dir/'figure.png'
        Image.new('RGB',(64,64),'white').save(img)
        form=m.inspection(self.run_dir,img)
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),
                    checks=dict.fromkeys(m.CHECKS,True),claims={'need':dict(verdict='clear',seen='test')},
                    readback={k:dict(ok=True,seen='test') for k in form['readback']})
        for edges in [[],[dict(start='k-protein',end='ts',tip='arrow',stroke='solid')],
                      [dict(m.mark(e),label='promotes')],[dict(m.mark(e),end='tc')]]:
            form['connectors']=edges
            out=m.compare(self.run_dir,img,form)
            self.assertEqual(out['status'],'revise')
            self.assertEqual(out['claim_counts'],{'unchecked':1})
        form['connectors']=[m.mark(e)]
        self.assertEqual(m.compare(self.run_dir,img,form)['status'],'matches_recorded_observations')

    def molecular_case(self):
        s=self.scene
        s['labels']+=['P','S14','S22','Ac','K3']
        def mod(a,b,tag):
            return dict(start=a,end=b,kind='modify',evidence='direct',source='S2',mark=tag)
        s['relations']=[mod('k-protein','tc','P'),mod('tc','ts','P@S14'),mod('tc','xs','P@S22')]
        s['entities']['tc']['marks']=['P']
        s['entities']['ts']['marks']=['P@S14','Ac@K3']
        s['entities']['control']['marks']=[]
        s['claims']={
            'relay':dict(source='S2',claim='relay',anchors=['k-protein','tc'],links=[['k-protein','modify','tc']]),
            'sites':dict(source='S2',claim='targets',anchors=['ts','xs','tc'],
                         links=[['tc','modify','ts'],['tc','modify','xs']]),
            'baseline':dict(source='S1',claim='unmarked',anchors=['control'])}
        return s

    def test_molecular_plan_and_intermediate_in_prompt(self):
        p=m.plan('只读摘要，画复杂分子调控机制图，两个靶点的修饰位点')
        self.assertTrue(p['blind'] and not p['references'] and not p['studies'])
        self.assertIn('marks',' '.join(p['needs_review']))
        phased=m.plan('只看摘要，受体调控机制图，先激活后抑制')
        for phrase in ('start_at','时间曲线'):
            self.assertIn(phrase,' '.join(phased['needs_review']))
        s=self.molecular_case()
        m.validate(s)
        text=m.prompt(s)
        for phrase in ('intermediate','S14','S22','K3','one path per','unmarked'):
            self.assertIn(phrase,text)
        self.assertNotIn('@S14',text)
        self.assertNotIn('k-protein',text)

    def test_sites_and_unmarked_states_are_validated(self):
        s=self.molecular_case()
        for bad in ([],['P@S14','P@S14'],['P@K404'],['P@S14@K3'],['@S14'],['P@S14','Ac@S14'],None):
            s['entities']['ts']['marks']=bad
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                m.validate(s)
        s['entities']['ts']['marks']=['P@S14']
        s['relations'][2]['mark']='P@typo'
        with self.assertRaises(ValueError):
            m.validate(s)

    def test_required_marks_and_duplicate_paths(self):
        s=self.molecular_case()
        m.build(s,self.run_dir)
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,96),'white').save(f)
        form=m.inspection(self.run_dir,f)
        self.assertEqual(form['marks'],dict.fromkeys(('control','tc','ts','xs')))
        edges=[m.mark(e) for e in s['relations']]
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),connectors=edges,
                    claims={k:dict(verdict='clear',seen='checked') for k in s['claims']},
                    checks=dict.fromkeys(m.CHECKS,True),readback={k:dict(ok=True,seen='checked') for k in form['readback']})
        good=dict(control=[],tc=['P'],ts=['Ac@K3','P@S14'],xs=['P@S22'])
        for wrong in [None,{},form['marks'],dict(good,tc=[]),dict(good,ts=['P@S22','Ac@K3'],xs=['P@S14']),
                      dict(good,control=['P']),dict(good,ts=['P@S14']),dict(good,xs=['P@S22','P@S22'])]:
            with self.subTest(wrong=wrong):
                review=m.compare(self.run_dir,f,dict(form,marks=wrong))
                self.assertEqual(review['status'],'revise')
                self.assertGreater(review['claim_counts']['unchecked'],0)
        form.update(marks=good)
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')
        dup=m.compare(self.run_dir,f,dict(form,connectors=edges+[edges[0]]))
        self.assertEqual(dup['claim_counts'],{'clear':2,'unchecked':1})
        self.assertEqual(dup['status'],'revise')

    def test_v2_free_text_and_v3_deposition(self):
        s=self.scene
        s['relations']=[dict(start='k-protein',end='ts',kind='deposit',source='S1',evidence='direct',mark='P on S14')]
        m.build(s,self.run_dir)
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,96),'white').save(f)
        self.assertEqual(m.inspection(self.run_dir,f)['marks'],{'ts':None})
        path=self.run_dir/'manifest.json'
        path.write_text(m.pretty(dict(json.loads(path.read_bytes()),review_version=2)))
        legacy=m.inspection(self.run_dir,f)
        self.assertNotIn('marks',legacy)
        self.assertIn('readback',legacy)

    def test_receptor_path_has_a_checked_side_even_with_correct_ids(self):
        e=dict(start='tc',end='k-protein',kind='activate',evidence='direct',source='S1',
               start_at='cytoplasmic tail',end_at='lower lobe')
        s=dict(self.scene,relations=[e],claims={'step':dict(source='S1',claim='passes inward',
               anchors=['tc','k-protein'],links=[['tc','activate','k-protein']])})
        for bad in [dict(e,start_at=''),dict(e,kind='bind'),dict(e,end_at=None)]:
            with self.assertRaises(ValueError):
                m.validate(dict(s,relations=[bad]))
        m.build(s,self.run_dir)
        self.assertIn('cytoplasmic tail',m.prompt(s))
        self.assertIn('lower lobe',m.prompt(s))
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,96),'white').save(f)
        form=m.inspection(self.run_dir,f)
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),
                    claims={'step':dict(verdict='clear',seen='checked')},checks=dict.fromkeys(m.CHECKS,True),
                    readback={k:dict(ok=True,seen='checked') for k in form['readback']})
        bare=dict(start='tc',end='k-protein',tip='arrow',stroke='solid')
        for wrong in (bare,dict(bare,start_at='outer lobe',end_at='lower lobe')):
            review=m.compare(self.run_dir,f,dict(form,connectors=[wrong]))
            self.assertEqual(review['claim_counts'],{'unchecked':1})
        form['connectors']=[dict(bare,start_at='cytoplasmic tail',end_at='lower lobe')]
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')

    def test_joint_effect_phrase_and_page_margins(self):
        s=self.molecular_case()
        effect='Both enzymes reposition the side chain'
        s['labels'].append(effect)
        s['entities']['joint']=dict(label=effect,what='joint effect phrase',where='under complex',source='S2')
        s['claims']['sites']['anchors'].append('joint')
        m.build(s,self.run_dir)
        self.assertIn('white margin',m.prompt(s))
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,96),'white').save(f)
        form=m.inspection(self.run_dir,f)
        form.update(labels=s['labels'][:-1],issues=[],locations=dict.fromkeys(s['entities'],True),
                    connectors=[m.mark(e) for e in s['relations']],checks=dict.fromkeys(m.CHECKS,True),
                    marks=dict(control=[],tc=['P'],ts=['P@S14','Ac@K3'],xs=['P@S22']),
                    claims={k:dict(verdict='clear',seen='checked') for k in s['claims']},
                    readback={k:dict(ok=True,seen='checked') for k in form['readback']})
        review=m.compare(self.run_dir,f,form)
        self.assertEqual(review['claim_counts'],{'unchecked':1,'clear':2})
        form['labels']=s['labels']
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')

    def staged_case(self):
        s=dict(self.scene,layout='sequence',relations=[],claims={})
        for key,kind,items,cue in [
                ('time','sequence',['tc','ts'],'Same landmark: narrow first, open later.'),
                ('joint','together',['k-protein','ts'],'Both act at the right membrane.'),
                ('touch','contact',['ts','stimulus'],'Show the rim touching the second membrane.')]:
            s['claims'][key]=dict(claim='LOCAL SCIENCE',source='S1',anchors=items,
                                  cue=cue,**{kind:items})
        return s

    def test_dynamic_planning_preserves_condition_and_manual_layout(self):
        a=m.plan('只看摘要，画动态调控机制图，多分子共同作用，先后募集并形成接触位点')
        self.assertEqual(a['layout'],'sequence')
        self.assertTrue(a['blind'] and not a['references'] and not a['studies'])
        for term in ['sequence','together','contact']:
            self.assertIn(term,' '.join(a['needs_review']))
        q='只看摘要，画机制图，对比低占位和饱和时的运动'
        self.assertEqual(m.plan(q)['layout'],'paired')
        self.assertEqual(m.plan(q,layout='focus')['layout'],'focus')

    def test_signed_edge_words_belong_to_one_connector(self):
        scene=dict(self.scene,mode='imagegen',labels=self.scene['labels']+['enhances','dampens'])
        promote=dict(start='k-protein',end='ts',kind='activate',label='enhances',source='S1',evidence='direct')
        reduce=dict(start='xs',end='ts',kind='inhibit',label='dampens',source='S2',evidence='inferred')
        scene.update(relations=[promote,reduce],claims={'diet':dict(claim='Specific enhancer',source='S1',
                     anchors=['k-protein','ts'],links=[['k-protein','activate','ts']])})
        m.build(scene,self.run_dir)
        self.assertIn('Put "enhances" on this connector',m.prompt(scene))
        self.assertIn('Put "dampens" on this connector',m.prompt(scene))
        self.assertIn('activate (enhances)',m.caption(scene))
        self.assertNotIn('label',m.mark({k:v for k,v in promote.items() if k!='label'}))
        with self.assertRaises(ValueError):
            m.validate(dict(scene,labels=self.scene['labels']))
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,128),'teal').save(f)
        form=m.inspection(self.run_dir,f)
        form.update(labels=scene['labels'],issues=[],locations=dict.fromkeys(scene['entities'],True),
                    checks=dict.fromkeys(m.CHECKS,True),
                    readback={k:dict(ok=True,seen='test') for k in form['readback']},
                    connectors=[dict(start='k-protein',end='ts',tip='arrow',stroke='solid',label='enhances'),
                                dict(start='xs',end='ts',tip='bar',stroke='dashed',label='dampens')])
        form['claims']['diet'].update(verdict='clear',seen='on arrow')
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')
        form['connectors'][0]['label']='dampens'
        self.assertEqual(m.compare(self.run_dir,f,form)['claim_counts'],{'unchecked':1})
        del form['connectors'][0]['label']
        self.assertEqual(m.compare(self.run_dir,f,form)['claim_counts'],{'unchecked':1})

    def test_visual_contrasts_need_ordered_states_and_unordered_partners(self):
        checks=' '.join(m.plan('只看摘要，画凝聚体解聚和两种分子邻近的机制图')['needs_review'])
        for term in ('closer','denser','more_connected','surface'):
            self.assertIn(term,checks)
        views={'denser':['control','stimulus'],'more_connected':['tc','ts'],
               'closer':['tc','control','ts','stimulus']}
        claims={k:dict(claim='Private fact',source='S1',anchors=v,**{k:v}) for k,v in views.items()}
        scene=dict(self.scene,mode='imagegen',relations=[],claims=claims)
        m.build(scene,self.run_dir)
        p=m.prompt(scene)
        for term in ('Local density','Network continuity','small visible gap','No connectors'):
            self.assertIn(term,p)
        self.assertNotIn('Private fact',p)
        self.assertNotIn('k-protein',p)
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,128),'teal').save(f)
        form=m.inspection(self.run_dir,f)
        form.update(labels=scene['labels'],issues=[],locations=dict.fromkeys(scene['entities'],True),
                    checks=dict.fromkeys(m.CHECKS,True),
                    readback={k:dict(ok=True,seen='test') for k in form['readback']})
        for k,ids in views.items():
            self.assertIsNone(form['claims'][k][k])
            form['claims'][k].update(verdict='clear',seen='checked',**{k:ids})
        form['claims']['closer']['closer']=['control','tc','stimulus','ts']
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')
        for k,ids in views.items():
            for invalid in (None,list(reversed(ids)),ids[:-1],ids+['ts'],[{}]*len(ids)):
                rows=dict(form['claims'])
                rows[k]=dict(rows[k],**{k:invalid})
                result=m.compare(self.run_dir,f,dict(form,claims=rows))
                self.assertEqual(result['claim_counts'],{'clear':2,'unchecked':1})
            for bad in (ids[:-1],ids+[ids[0]],['control','tc','stimulus']):
                with self.assertRaises(ValueError):
                    m.validate(dict(scene,claims={k:dict(claims[k],anchors=list(scene['entities']),**{k:bad})}))
            with self.assertRaises(ValueError):
                m.validate(dict(scene,claims={**claims,'reverse':dict(claims[k],**{k:ids[::-1]})}))
        for kind in ('contact','bind'):
            bad=dict(scene,claims=claims.copy())
            if kind=='contact':
                bad['claims']['touch']=dict(claim='touch',source='S2',anchors=['tc','control'],contact=['control','tc'])
            else:
                bad['relations']=[dict(start='stimulus',end='ts',kind='bind',source='S2',evidence='direct')]
            with self.assertRaises(ValueError):
                m.validate(bad)

    def test_stage_constraints_do_not_invent_edges(self):
        s=self.staged_case()
        m.validate(s)
        p=m.prompt(s)
        for term in ('same magnification','Reading order','Shared action','contact boundary','No connectors'):
            self.assertIn(term,p)
        self.assertNotIn('LOCAL SCIENCE',p)
        self.assertNotIn('k-protein',p)
        self.assertEqual(p.count('Same landmark:'),1)
        for kind in ('sequence','together','contact'):
            for ids in ([],['tc'],['tc','tc'],['tc','stimulus'],['tc',{}],None):
                entry=dict(s['claims']['time'])
                del entry['sequence']
                entry[kind]=ids
                with self.subTest(kind=kind,ids=ids),self.assertRaises(ValueError):
                    m.validate(dict(s,claims={'case':entry}))
        touch=dict(s['claims']['touch'],anchors=['tc','ts','stimulus'],contact=['tc','ts','stimulus'])
        with self.assertRaises(ValueError):
            m.validate(dict(s,claims={'touch':touch}))
        backwards=dict(start='ts',end='tc',kind='order',source='S1',evidence='descriptive')
        with self.assertRaises(ValueError):
            m.validate(dict(s,relations=[backwards]))
        separate=dict(start='stimulus',end='ts',kind='coobserve',source='S1',evidence='descriptive')
        with self.assertRaises(ValueError):
            m.validate(dict(s,relations=[separate]))
        self.assertNotIn('the intermediate',m.prompt(s))

    def test_stage_transcription_distinguishes_order_partners_and_contact(self):
        s=self.staged_case()
        m.build(s,self.run_dir)
        f=self.run_dir/'figure.png'
        Image.new('RGB',(90,90),'white').save(f)
        form=m.inspection(self.run_dir,f)
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),
                    checks=dict.fromkeys(m.CHECKS,True),
                    readback={k:dict(ok=True,seen='test') for k in form['readback']})
        for key,prop,actual in [('time','sequence',['tc','ts']),('joint','together',['ts','k-protein']),
                                ('touch','contact',['stimulus','ts'])]:
            self.assertIsNone(form['claims'][key][prop])
            form['claims'][key].update(verdict='clear',seen='test',**{prop:actual})
        self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')
        for key,prop,wrong in [('time','sequence',['ts','tc']),('joint','together',['ts']),
                               ('joint','together',['ts','ts','k-protein']),('touch','contact',[]),
                               ('touch','contact',None),('touch','contact',['ts',{}])]:
            c=dict(form['claims'])
            c[key]=dict(c[key],**{prop:wrong})
            out=m.compare(self.run_dir,f,dict(form,claims=c))
            self.assertEqual(out['status'],'revise')
            self.assertEqual(out['claim_counts'],{'unchecked':1,'clear':2})
        form['locations']['ts']=False
        self.assertEqual(m.compare(self.run_dir,f,form)['claim_counts'],{'unchecked':3})

    def test_length_labels_need_compatible_glyphs(self):
        s=self.staged_case()
        for key,label in [('tc','2–3 nt RNA'),('ts','IC8 (8 nt)'),('stimulus','12 bp')]:
            s['labels'].append(label)
            s['entities'][key]['label']=label
        m.build(s,self.run_dir)
        self.assertIn('continuous strands',m.prompt(s))
        f=self.run_dir/'figure.png'
        Image.new('RGB',(64,64),'white').save(f)
        form=m.inspection(self.run_dir,f)
        self.assertEqual(form['lengths'],dict.fromkeys(('tc','ts','stimulus')))
        form.update(labels=s['labels'],issues=[],locations=dict.fromkeys(s['entities'],True),
                    checks=dict.fromkeys(m.CHECKS,True),readback={k:dict(ok=True,seen='test') for k in form['readback']})
        for key,prop in [('time','sequence'),('joint','together'),('touch','contact')]:
            form['claims'][key].update(verdict='clear',seen='test',**{prop:s['claims'][key][prop]})
        for observed in ({},dict(tc=4,ts=11,stimulus=12),dict(tc=3,ts=8,stimulus=False),
                         dict(tc=None,ts=8,stimulus=12),dict(tc='3',ts=8,stimulus=12)):
            review=m.compare(self.run_dir,f,dict(form,lengths=observed))
            self.assertEqual(review['status'],'revise')
            self.assertTrue(review['claim_counts']['unchecked'])
        for n in [2,3,'continuous']:
            form['lengths']=dict(tc=n,ts=8,stimulus='continuous')
            self.assertEqual(m.compare(self.run_dir,f,form)['status'],'matches_recorded_observations')
        s['entities']['ts'].update(count=11,unit='nucleotides')
        with self.assertRaises(ValueError):
            m.validate(s)
        s['entities']['ts'].update(count=8)
        m.validate(s)
        m.build(s,self.work/'explicit')
        given=m.inspection(self.work/'explicit',f)
        form.update(manifest=given['manifest'],counts={'ts':8})
        form['lengths']['ts']='continuous'
        self.assertEqual(m.compare(self.work/'explicit',f,form)['status'],'revise')
        form['lengths']['ts']=8
        self.assertEqual(m.compare(self.work/'explicit',f,form)['status'],'matches_recorded_observations')

    def test_previous_stage_record_does_not_require_new_counts(self):
        s=self.staged_case()
        s['labels'].append('8 nt')
        s['entities']['tc']['label']='8 nt'
        m.build(s,self.run_dir)
        path=self.run_dir/'manifest.json'
        manifest=json.loads(path.read_bytes())
        manifest.pop('check_lengths',None)
        path.write_text(m.pretty(manifest))
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,96),'white').save(f)
        self.assertNotIn('lengths',m.inspection(self.run_dir,f))

    def test_visual_semantics(self):
        for kind,level,tip,stroke in [
            ('inhibit','direct','bar','solid'),('inhibit','hypothesis','bar','dashed'),
            ('activate','inferred','arrow','dashed'),('associate','association','line','neutral'),
            ('support','direct','arrow','solid'),('secrete','inferred','arrow','dashed'),
            ('bind','direct','line','solid'),('locate','descriptive','leader','neutral'),
            ('order','descriptive','sequence','neutral')]:
            actual=m.mark(dict(start='A',end='B',kind=kind,evidence=level))
            self.assertEqual(actual,dict(start='A',end='B',tip=tip,stroke=stroke))

    def test_round_trip_rejects_extra_and_reversed_edges_and_old_images(self):
        self.cli('mechanism','build',lib.REF/'example.json','--output',self.run_dir)
        f=self.run_dir/'figure.png'
        Image.new('RGB',(96,128),'teal').save(f)
        self.cli('mechanism','inspect',self.run_dir)
        form=self.run_dir/'observations.json'
        obj=json.loads(form.read_bytes())
        self.assertIsNone(obj['issues'])
        self.assertTrue(self.db.with_name('profile.sqlite.colors.sqlite').is_file())
        self.cli('mechanism','inspect',self.run_dir,code=2)
        self.assertEqual(m.status(self.work)['runs'][0]['status'],'pending_inspection')
        obj['readback']={'meaning':dict(ok=True,seen='K to T only.'), 'appearance':dict(ok=True,seen='Test fixture.')}
        obj.update(labels=list('TKX')+['Control','Stimulus','Lumen'],issues=[],
                   checks=dict.fromkeys(m.CHECKS,True),locations=dict.fromkeys(self.scene['entities'],True))
        edge=dict(start='k-protein',end='ts',tip='arrow',stroke='dashed')
        for wrong in [[],[dict(edge,stroke='solid')],[dict(edge,start='ts',end='k-protein')],
                      [dict(edge,tip='bar')],[edge,edge],[edge,dict(edge,start='ts',end='xs')]]:
            self.assertEqual(m.compare(self.run_dir,f,dict(obj,connectors=wrong))['status'],'revise')
        obj['connectors']=[edge]
        self.assertEqual(m.compare(self.run_dir,f,dict(obj,labels=['T']))['status'],'revise')
        form.write_text(m.pretty(obj))
        self.assertEqual(self.cli('mechanism','review',self.run_dir)['status'],'matches_recorded_observations')
        self.assertFalse(m.status(self.work)['accepted'])
        Image.new('RGB',(96,128),'orange').save(f)
        self.cli('mechanism','review',self.run_dir,code=2)
        self.assertEqual(m.status(self.work)['runs'][0]['status'],'check_files')

    def test_drift_and_bad_scene(self):
        m.build(self.scene,self.run_dir)
        (self.run_dir/'prompt.txt').write_text('modified')
        with self.assertRaises(ValueError):
            m.read_run(self.run_dir)
        item=self.cli('mechanism','status',self.work,code=1)['runs'][0]
        self.assertEqual(item['status'],'check_files')
        bad=self.work/'bad.json'
        bad.write_text('{}')
        self.cli('mechanism','build',bad,'--output',self.work/'bad',code=2)

    def test_missing_or_changed_native_text(self):
        folder=self.run_dir
        m.build(dict(self.scene,mode='editable'),folder)
        svg=folder/'figure.svg'
        svg.write_text('<svg xmlns="http://www.w3.org/2000/svg"><text>T</text></svg>')
        # Isolate text read-back from the external validator.
        completed=subprocess.CompletedProcess([],0,'{"structure":"PASS"}','')
        with patch.object(m.subprocess,'run',return_value=completed):
            row=m.status(folder,True)['runs'][0]
            self.assertEqual(row['status'],'check_files')
            self.assertIn('Lumen',row['detail'])

if __name__=='__main__':
    unittest.main()
