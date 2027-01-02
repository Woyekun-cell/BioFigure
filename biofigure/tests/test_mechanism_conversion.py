from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'scripts'))
import mechanism as m
import mechanism_conversion as cv


class ConversionTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.out=self.root/'conversion'
        self.png=self.root/'figure.png'
        self.clean=self.root/'clean.png'
        self.svg=self.root/'figure.svg'
        self.labels=self.root/'text.json'
        self.svg.write_text('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 80"><rect id="box" width="49" height="55" fill="red"/></svg>')
        Image.new('RGB',(96,80),'red').save(self.png)
        Image.new('RGB',(96,80),'coral').save(self.clean)
        self.manifest={'schema_version':'1.0','source_canvas':{'width':96,'height':80},'text_elements':[
            dict(id='gene',content='A\nB',x=4,y=18,coordinate_space='pixels',font_size=12,source_bbox=[4,7,13,28])]}
        self.labels.write_text(json.dumps(self.manifest))

    def cli(self,*args,code=0):
        result=subprocess.run([sys.executable,str(ROOT/'bin/biofigure'),*map(str,args)],cwd=self.root,
            env=dict(os.environ,BIOFIGURE_PERSONAL_DB=str(self.root/'isolated.sqlite'),BIOFIGURE_UPDATE_CHECK='off'),
            text=True,capture_output=True,timeout=30)
        self.assertEqual(code,result.returncode,result.stderr+result.stdout[:400])
        self.assertNotIn('Traceback',result.stderr)
        return json.loads(result.stdout) if not code else result.stderr

    def test_existing_images_do_not_restart_generation(self):
        for q in ['这张图片转可编辑PPT','用 sell苏七 把刚才 ImageGen 生成的机制图转矢量 SVG',
                  'PNG 转 SVG','ImageGen 生成的位图转 PPTX','用cell_su7转PPT','把上一张转可编辑版',
                  '现成机制图转成可编辑PPTX','刚才这张图，SVG版','Convert this diagram to PPTX','这张图做一份可编辑稿',
                  '把刚才ImageGen生成的这张机制图做一份可编辑PPT']:
            with self.subTest(q=q):
                self.assertTrue(m.route(q))
                plan=m.plan(q,images=[self.png],no_search=True)
                self.assertEqual(plan['mode'],'editable')
                self.assertEqual(plan['conversion']['input'],'original')
                self.assertNotIn('host image_gen',' '.join(plan['steps']))
                self.assertNotIn('BioRender',plan['art_direction'])
                self.assertIn('mechanism convert',' '.join(plan['steps']))
        p=self.cli('agent','plan','--request','转可编辑PPT','--input',self.png,'--no-search')
        self.assertEqual(p['conversion']['target'],'pptx')
        self.assertEqual(p['conversion']['source_sha256'],m.digest(self.png))
        self.assertFalse(m.route('把热图转成可编辑PPT'))

    def test_generated_only_after_review(self):
        p=m.plan('按摘要用ImageGen生成机制图，再转可编辑PPT',no_search=True)
        self.assertTrue(p['blind'])
        self.assertEqual(p['mode'],'both')
        self.assertEqual(p['conversion']['input'],'reviewed_figure.png')
        self.assertTrue(p['steps'][-1].startswith('review'))
        self.assertIn('cell_su7',str(p['conversion']))
        for q in ('根据论文摘要画机制图，画完转为可编辑PPT','只看摘要画完再转PPT','ImageGen 画好后直接转为PPT矢量图'):
            self.assertTrue(m.route(q))
            self.assertEqual(m.plan(q,no_search=True)['mode'],'both')
        for q in ('只用ImageGen生成机制图','先生成机制图，等我确认后再转可编辑版','机制图只要提示词','新画机制图，直接做可编辑版',
                  '先通过摘要用 ImageGen 生图，确认后转成可编辑SVG'):
            self.assertNotIn('conversion',m.plan(q,no_search=True))

    def test_original_bound_no_trace_no_charge(self):
        a=('mechanism','convert',self.png,'--output',self.out)
        r=self.cli(*a)
        self.assertEqual(r['status'],'needs_text_inventory')
        self.assertFalse(r['accepted'])
        self.assertEqual(r['source_sha256'],m.digest(self.png))
        self.assertFalse((self.out/'figure.svg').exists())
        self.assertEqual(self.cli(*a,'--text-manifest',self.labels)['status'],'needs_verified_clean_image')
        ready=self.cli(*a,'--text-manifest',self.labels,'--prepared',self.clean,'--treatment','skip')
        self.assertEqual(ready['status'],'awaiting_authorization')
        self.assertNotIn('image_id',ready)
        self.assertIn('原图',self.cli(*a[:-1],self.out,'--target','pptx',code=2))
        self.assertIn('原图',self.cli('mechanism','convert',self.svg,'--output',self.out,code=2))

    def test_text_contract(self):
        for field,value in [('source_bbox',[5,6,93,72]),('source_bbox',None),('x',999),('content',' '),('font_size',0)]:
            bad=json.loads(self.labels.read_text())
            bad['text_elements'][0][field]=value
            with self.assertRaises(ValueError):
                cv.validate_text(bad,[96,80])
        with self.assertRaises(ValueError):
            cv.validate_text(self.manifest,[90,80])
        with self.assertRaises(ValueError):
            cv.validate_text(dict(self.manifest,text_elements=self.manifest['text_elements']*2),[96,80])
        cv.validate_inventory(self.manifest,['A B'])
        repeated=self.manifest['text_elements']+[dict(self.manifest['text_elements'][0],id='gene2')]
        cv.validate_inventory(dict(self.manifest,text_elements=repeated),['A B'])
        for inventory in (['B A'],['A'],['A B','A B']):
            with self.assertRaises(ValueError):
                cv.validate_inventory(self.manifest,inventory)
        mixed=dict(self.manifest,text_elements=[
            dict(self.manifest['text_elements'][0],source_label='term',id='one',content='A-'),
            dict(self.manifest['text_elements'][0],source_label='term',id='two',content='B')])
        cv.validate_inventory(mixed,['A-B'])
        self.labels.write_text(json.dumps(dict(self.manifest,source_sha256='0'*64)))
        self.assertIn('原图',self.cli('mechanism','convert',self.png,'--output',self.out,'--text-manifest',self.labels,code=2))
        self.labels.write_text(json.dumps(self.manifest))
        self.cli('mechanism','convert',self.png,'--output',self.out,'--text-manifest',self.labels,'--prepared',self.png,code=2)
        Image.new('RGB',(120,80),'red').save(self.clean)
        self.cli('mechanism','convert',self.png,'--output',self.out,'--text-manifest',self.labels,'--prepared',self.clean,code=2)

    def test_received_source_and_output_bound(self):
        # Only a fabricated local receiver fixture, never a real recognition event.
        job=self.root/'job'
        job.mkdir()
        raw=job/'received-vector.svg'
        raw.write_bytes(self.svg.read_bytes())
        (job/'text-manifest.json').write_bytes(self.labels.read_bytes())
        receipt=dict(image_id='test-fixture',remote_status='completed',input_sha256=m.digest(self.clean),
                     svg_sha256=m.digest(raw),text_manifest=str(job/'text-manifest.json'))
        state=job/'receive-state.json'
        state.write_text(json.dumps(receipt))
        self.assertEqual(cv.received(job,m.digest(self.clean),m.digest(self.labels))[0],raw)
        for key,value in [('image_id',''),('input_sha256','bad'),('svg_sha256','bad'),('remote_status','waiting')]:
            state.write_text(json.dumps(dict(receipt,**{key:value})))
            with self.assertRaises(ValueError):
                cv.received(job,m.digest(self.clean),m.digest(self.labels))
        state.write_text(json.dumps(receipt))
        (job/'text-manifest.json').write_text('{}')
        with self.assertRaises(ValueError):
            cv.received(job,m.digest(self.clean),m.digest(self.labels))

    def test_unknown_job_never_reuploads(self):
        with patch.object(cv,'invoke',side_effect=ValueError('test interrupted')) as f:
            for _ in range(2):
                with self.assertRaises(ValueError):
                    cv.recognize(self.root,self.root,sys.executable,self.png,1)
            self.assertEqual(f.call_count,1)

    def test_receiver_resume_without_network(self):
        # Local synthetic receiver and source only, no remote request or charge.
        try:
            cv.runtime(None)
        except ValueError:
            self.skipTest('cell_su7 unavailable')
        job=self.root/'offline-fixture'
        job.mkdir()
        text=dict(self.manifest,text_elements=[
            dict(self.manifest['text_elements'][0],source_label='gene',id='gene-line-1',content='A-'),
            dict(self.manifest['text_elements'][0],source_label='gene',id='gene-line-2',y=35,content='B')])
        self.labels.write_text(json.dumps(text))
        (job/'text-manifest.json').write_bytes(self.labels.read_bytes())
        (job/'received-vector.svg').write_bytes(self.svg.read_bytes())
        receipt=dict(image_id='local-fixture',input_sha256=m.digest(self.clean),
                     remote_status='completed',svg_sha256=m.digest(self.svg))
        (job/'receive-state.json').write_text(json.dumps(receipt))
        cmd=('mechanism','convert',self.png,'--output',self.out,'--text-manifest',self.labels,
             '--prepared',self.clean,'--received-job',job,'--treatment','skip')
        self.cli(*cmd,'--authorize-upload','--approved-credits',1,code=2)
        r=self.cli(*cmd)
        self.assertEqual(r['status'],'needs_review')
        self.assertEqual(r,self.cli(*cmd))
        self.assertFalse((self.out/'submission.json').exists())
        self.assertEqual((self.out/'received-vector.svg').read_bytes(),self.svg.read_bytes())
        from xml.etree import ElementTree as ET
        merged=ET.parse(self.out/'figure.svg')
        self.assertIn('A-B',m.svg_texts(merged.getroot()))
        self.assertEqual(merged.find('{*}rect').attrib,ET.parse(self.svg).find('{*}rect').attrib)
        (self.out/'received-vector.svg').write_text('wrong')
        self.cli(*cmd,code=2)

    def test_groups_only_wrap_existing_neighbors(self):
        from xml.etree import ElementTree as ET
        self.svg.write_text('<svg xmlns="http://www.w3.org/2000/svg"><path id="a" d="M0 0H5" fill="red"/>'
                            '<circle id="b" cx="3" r="2"/><text id="c">old</text></svg>')
        before=self.svg.read_bytes()
        for bad in ({'dup':['a','a']},{'a':['b']},{'bad':['a','c']},{'bad':['b','a']},{'bad':['x']}):
            with self.assertRaises(ValueError):
                cv.organize(self.svg,bad)
            self.assertEqual(self.svg.read_bytes(),before)
        cv.organize(self.svg,{'part':['a','b'],'all':['part','c']})
        leaf=lambda node:[(p.tag,p.attrib,p.text) for p in node.iter() if not len(p)]
        self.assertEqual(leaf(ET.fromstring(before)),leaf(ET.parse(self.svg)))

    def test_original_run_cannot_inherit_old_vector_or_unreviewed_draft(self):
        scene=json.loads((ROOT/'skills/biofigure-mechanism/references/example.json').read_bytes())
        run=self.root/'v1'
        m.build(dict(scene,mode='both'),run)
        image=run/'figure.png'
        image.write_bytes(self.png.read_bytes())
        (run/'figure.svg').write_bytes(self.svg.read_bytes())
        row=m.status(run)['runs'][0]
        self.assertEqual(row['conversion']['status'],'no_conversion_record')
        self.cli('mechanism','convert',image,'--output',run/'conversion',code=2)
        self.assertFalse((run/'conversion'/'source.json').exists())

    def test_native_paths_and_multiline_restoration_with_local_fixture(self):
        # An isolated test of the native tools downstream of receipt validation.
        try:
            scripts,py=cv.runtime(None)
        except ValueError:
            self.skipTest('upstream cell_su7 program not present')
        result=subprocess.run([py,'-I','-c','import pptx, fontTools'],capture_output=True)
        if result.returncode:
            self.skipTest('optional native runtime not present')
        restored=self.root/'restored.svg'
        cv.invoke(scripts,py,'merge_live_text','--input-svg',self.svg,'--text-manifest',self.labels,'--output-svg',restored)
        cmd=('mechanism','convert',restored,'--target','pptx','--output',self.out)
        r=self.cli(*cmd)
        self.assertFalse(r['accepted'] or r['recognition_verified'])
        self.assertEqual(r['status'],'needs_review')
        self.assertEqual(r,self.cli(*cmd))
        self.assertFalse((self.out/'submission.json').exists())
        self.assertEqual(restored.read_bytes(),(self.out/'figure.svg').read_bytes())
        objects=self.root/'objects.json'
        objects.write_text('{"gene":["gene-line-1","gene-line-2"]}')
        checks=self.cli('check-objects','--objects',objects,'--svg',self.out/'figure.svg','--pptx',self.out/'figure.pptx')
        self.assertEqual(checks['structure'],'PASS')
        (self.out/'figure.svg').write_bytes(self.svg.read_bytes())
        self.cli(*cmd,code=2)

    def test_source_without_recognition_is_not_a_conversion(self):
        self.cli('mechanism','convert',self.png,'--output',self.out)
        (self.out/'figure.svg').write_bytes(self.svg.read_bytes())
        (self.out/'result.json').write_text(json.dumps({'files':{'figure.svg':m.digest(self.svg)}}))
        with self.assertRaises(ValueError):
            cv.conversion_status(self.out,self.png)

    def test_reviewed_input_cannot_discard_or_swap_labels(self):
        scene=json.loads((ROOT/'skills/biofigure-mechanism/references/example.json').read_bytes())
        run=self.root/'v2'
        m.build(dict(scene,mode='both'),run)
        image=run/'figure.png'
        image.write_bytes(self.png.read_bytes())
        answers=m.inspection(run,image)
        answers.update(labels=list('TKX')+['Control','Stimulus','Lumen'],issues=[],
            checks=dict.fromkeys(m.CHECKS,True),locations=dict.fromkeys(scene['entities'],True),
            connectors=[dict(start='k-protein',end='ts',tip='arrow',stroke='dashed')],
            readback={k:dict(ok=True,seen='Test fixture') for k in ('meaning','appearance')})
        (run/'observations.json').write_text(json.dumps(answers))
        cmd=('mechanism','convert',image,'--output',run/'conversion')
        self.assertEqual(self.cli(*cmd)['status'],'needs_text_inventory')
        self.assertIn('文字',self.cli(*cmd,'--text-free',code=2))
        self.assertIn('文字',self.cli(*cmd,'--text-manifest',self.labels,code=2))

    def test_only_real_native_labels_count(self):
        from xml.etree import ElementTree as ET
        tree=ET.fromstring('<svg><g id="gene"><text id="gene-line-1">A</text><text id="gene-line-2">B</text></g><text>C</text></svg>')
        self.assertIn('A B',m.svg_texts(tree))
        self.assertNotIn('B C',m.svg_texts(tree))


if __name__=='__main__':
    unittest.main()
