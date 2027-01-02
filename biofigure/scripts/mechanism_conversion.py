"""One BioFigure branch for source-preserving conversion. No drawing backend of its own."""
from __future__ import annotations

from collections import Counter
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
from xml.etree import ElementTree as ET
from zipfile import ZipFile

from mechanism_library import digest, inspect_image

PROJECT=Path(__file__).resolve().parents[2]
BRANCH='skills/biofigure-mechanism/references/editable.md'
# Local upstream checkout yrui-cmd/cell_su7 6397b07. Never run arbitrary scripts
# discovered among project work files. Hash includes imported Python helpers.
SU7_SHA='58a68b46af3f4898f48263fe4393e5ac54d0c0ef1b576363fbd2e84f721a3f13'


def branch(text,mode,images):
    target='pptx' if re.search(r'pptx?|powerpoint',text,re.I) else 'svg'
    result=dict(branch=BRANCH,input='reviewed_figure.png' if mode=='both' else 'original',
                target=target,engine='cell_su7',review='Scientific Illustrator',
                redraw_allowed=False,upload_authorized=False)
    if mode=='editable' and len(images)==1:
        result['source_sha256']=images[0]['sha256']
    if mode=='editable' and (len(images)>1 or re.search('draw[.]?io|\\.ai\\b',text,re.I)):
        result['target']='inspect_requested_sources_and_format'
    return result


def add_command(commands):
    p=commands.add_parser('convert',help='Preserve selected artwork as editable SVG or PPTX using cell_su7')
    p.add_argument('source',type=Path,help='Original raster or explicitly selected native SVG')
    p.add_argument('--output',type=Path,required=True,help='Dedicated directory, normally RUN/conversion')
    p.add_argument('--target',choices=['svg','pptx'],default='svg')
    text=p.add_mutually_exclusive_group()
    text.add_argument('--text-manifest',type=Path,help='Original cell_su7 text inventory')
    text.add_argument('--text-free',action='store_true',help='Original is confirmed to contain no text')
    p.add_argument('--prepared',type=Path,help='Verified text-free image in the original coordinate frame')
    p.add_argument('--treatment',choices=['skip','processed'],help='Explicit choice, processed requires the actual returned image')
    p.add_argument('--received-job',type=Path,help='Existing cell_su7 receiver directory, never re-upload')
    p.add_argument('--group-map',type=Path,help='Ordered groups of adjacent source ids. No new shapes.')
    p.add_argument('--authorize-upload',action='store_true',help='Only after explicit per-image user permission')
    p.add_argument('--approved-credits',type=int,help='Approved recognition cost, not an estimate or balance')
    p.add_argument('--cell-su7-scripts',type=Path,help='Explicitly trusted upstream scripts directory')


def runtime(explicit):
    if explicit:
        scripts=explicit.resolve()
    else:
        candidates=(PROJECT/'work').glob('*/cell_su7/plugins/cell_su7/skills/cell_su7/scripts')
        for scripts in candidates:
            h=hashlib.sha256()
            for path in sorted(scripts.glob('*.py')):
                h.update(path.name.encode()+b'\0'+hashlib.sha256(path.read_bytes()).digest())
            if h.hexdigest()==SU7_SHA:
                break
        else:
            raise ValueError('找不到已核验的 cell_su7。请指定可信的 --cell-su7-scripts，禁止替代绘图。')
    for name in ('merge_live_text','validate_vector_svg','run_cell_su7','vectorize_xiaomiao'):
        if not (scripts/(name+'.py')).is_file():
            raise ValueError('cell_su7 缺少 '+name)
    py=PROJECT/'.biofigure-cell-venv'/('Scripts/python.exe' if os.name=='nt' else 'bin/python3')
    return scripts,str(py) if py.is_file() else sys.executable


def invoke(scripts,py,name,*args):
    proc=subprocess.run([py,str(scripts/(name+'.py')),*map(str,args)],capture_output=True,text=True)
    if proc.returncode:
        # The remote adapter may include confidential service responses.
        if name=='vectorize_xiaomiao':
            raise ValueError('识别未返回有效回执。先查原单，禁止自动重传。')
        raise ValueError(name+' 执行失败。'+(proc.stderr or proc.stdout).strip()[-420:])
    if name=='validate_vector_svg':
        return json.loads(proc.stdout)
    return json.loads(proc.stdout.strip().splitlines()[-1])


def load(path):
    obj=json.loads(path.read_text(encoding='utf-8-sig'))
    if not isinstance(obj,dict):
        raise ValueError('无效记录 '+path.name)
    return obj


def bind(path,record):
    if path.exists():
        if load(path)!=record:
            raise ValueError('原图、目标、文字或识别输入变化，原任务保留，请另存版本。')
    else:
        with path.open('x',encoding='utf-8') as f:
            json.dump(record,f,ensure_ascii=False,indent=2)


def organize(svg,groups):
    """Only wrap existing contiguous siblings. Never synthesize or reposition a path."""
    tree=ET.parse(svg)
    root=tree.getroot()
    nodes={n.get('id'):n for n in root.iter() if n.get('id')}
    if len(nodes)!=sum(bool(n.get('id')) for n in root.iter()):
        raise ValueError('原稿 ID 重复，无法无损分组')
    parents={n:p for p in root.iter() for n in p}
    for name,ids in groups.items():
        if (not name.strip() or name in nodes or not isinstance(ids,list) or not ids
            or not all(isinstance(i,str) and nodes.get(i) in parents for i in ids)):
            raise ValueError('分组须使用新的组名与原稿已有 ID。'+name)
        selected=[nodes[i] for i in ids]
        parent=parents[selected[0]]
        index=list(parent).index(selected[0])
        if (parent.tag.split('}')[-1] not in ('svg','g') or
            list(parent)[index:index+len(selected)]!=selected):
            raise ValueError('分组会改变遮挡或层级，保留原顺序。'+name)
        node=ET.Element('{http://www.w3.org/2000/svg}g',id=name)
        nodes[name]=node
        parents[node]=parent
        for n in selected:
            parent.remove(n)
            node.append(n)
            parents[n]=node
        parent.insert(index,node)
    ET.register_namespace('','http://www.w3.org/2000/svg')
    tree.write(svg,encoding='utf-8',xml_declaration=True)


def native_ppt(py,svg,generated,deck,view):
    from check_editable_groups import slide_tree
    helper=Path(__file__).with_name('restore_cell_groups.py')
    r=subprocess.run([py,'-I',str(helper),str(svg),str(generated),str(deck)],capture_output=True,text=True)
    if r.returncode:
        raise ValueError('保留原生导出，分组未完成。'+r.stderr.strip()[-260:])
    slide=slide_tree(deck,1)
    with ZipFile(deck) as archive:
        size=ET.fromstring(archive.read('ppt/presentation.xml')).find('{*}sldSz')
    if not math.isclose(int(size.get('cx'))/int(size.get('cy')),view[2]/view[3],rel_tol=.001):
        raise ValueError('PPTX 画幅比例不符')
    if slide is None or slide.find('.//{*}pic') is not None or slide.find('.//{*}sp') is None:
        raise ValueError('PPTX 无原生对象或含位图')
    expected=Counter(''.join(n.itertext()).strip() for n in ET.parse(svg).iterfind('.//{*}text'))
    actual=Counter(''.join(t.text or '' for t in n.iterfind('.//{*}t')).strip()
                   for n in slide.iterfind('.//{*}sp/{*}txBody'))
    # PowerPoint freeforms also own an empty txBody.
    actual.pop('',None)
    expected.pop('',None)
    if expected!=actual:
        raise ValueError('SVG 与 PPTX 可编辑文字内容或出现次数不符')


def validate_text(manifest,size):
    w,h=size
    canvas=manifest.get('source_canvas')
    labels=manifest.get('text_elements')
    if (manifest.get('schema_version')!='1.0' or not isinstance(canvas,dict)
        or [canvas.get('width'),canvas.get('height')]!=size or not isinstance(labels,list) or not labels):
        raise ValueError('文字清单需要原图 source_canvas 和 text_elements')
    ids=set()
    for row in labels:
        if not isinstance(row,dict):
            raise ValueError('需要逐项核对文字清单')
        key=row.get('id')
        box=row.get('source_bbox')
        if (not isinstance(key,str) or not key.strip() or key in ids or not isinstance(row.get('content'),str)
            or not row['content'].strip() or row.get('coordinate_space')!='pixels'
            or not isinstance(box,list) or len(box)!=4):
            raise ValueError('核对原图文字 ID、原文、像素坐标和 source_bbox')
        ids.add(key)
        x,y,s=(row.get(k) for k in ('x','y','font_size'))
        a,b,c,d=box
        if (not all(type(n) in (int,float) and math.isfinite(n) for n in (x,y,s,*box))
            or not (0<=x<=w and 0<=y<=h and s>0 and 0<=a<a+c<=w and 0<=b<b+d<=h)):
            raise ValueError('字标位置或尺寸无效 '+key)


def validate_inventory(manifest,expected):
    """Match observed source labels without joining text across unrelated objects."""
    blocks={}
    for row in manifest['text_elements']:
        blocks.setdefault(row.get('source_label',row['id']),[]).append(row['content'])
    actual=[re.sub(r'(?<!-)\n',' ','\n'.join(lines)).replace('\n','').strip() for lines in blocks.values()]
    # The PNG observation sheet can list each distinct label just once.
    # Preserve every occurrence in the native manifest and during PPT checks.
    if set(actual)!=set(expected) or Counter(expected)-Counter(actual):
        raise ValueError('文字清单与已核对原图的标签不符')


def received(job,source_sha,text_sha):
    state=load(job/'receive-state.json')
    raw=job/'received-vector.svg'
    if (state.get('remote_status')!='completed' or not state.get('image_id')
        or state.get('input_sha256')!=source_sha or not raw.is_file()
        or state.get('svg_sha256')!=digest(raw) or (job/'stop.request').exists()):
        raise ValueError('原单未完成、已停止或识别输入与 SVG 回执不符，禁止自动重传')
    if text_sha and digest(job/'text-manifest.json')!=text_sha:
        raise ValueError('原单文字清单不符')
    return raw,state


def recognize(out,scripts,py,image,credits):
    # An interrupted foreground call may already have been charged.
    try:
        with (out/'submission.json').open('x') as f:
            json.dump(dict(input_sha256=digest(image),approved_credits=credits),f)
    except FileExistsError:
        raise ValueError('已有提交记录。查原单或指定 --received-job，禁止再次提交。') from None
    raw=out/'received-vector.svg'
    result=invoke(scripts,py,'vectorize_xiaomiao','--input-image',image,'--output-svg',raw,
                  '--estimated-credits',credits,*(['--approve-high-cost'] if credits>1 else []))
    if not result.get('ok') or not result.get('image_id') or Path(result['output_svg']).resolve()!=raw:
        raise ValueError('cell_su7 返回的识别回执不完整')
    return raw,result


def conversion_status(out,source=None):
    record=load(out/'source.json')
    if source and digest(source)!=record['source_sha256']:
        raise ValueError('原图已变动')
    result=dict(**record,accepted=False,recognition_verified=False,reference_fidelity='pending')
    if (out/'recognition.json').is_file():
        receipt=load(out/'recognition.json')
        prepared=load(out/'prepared.json')
        if (not receipt.get('image_id') or receipt['input_sha256']!=prepared['input_sha256']
            or (prepared['text_sha256'] and prepared['text_sha256']!=digest(out/'text-manifest.json'))
            or prepared['source_sha256']!=record['source_sha256']
            or receipt['svg_sha256']!=digest(out/'received-vector.svg')):
            raise ValueError('识别输入或返回图变动')
        result.update(receipt,recognition_verified=True)
    if (out/'result.json').is_file():
        evidence=load(out/'result.json')
        expected={'figure.svg','figure.pptx'} if record['target']=='pptx' else {'figure.svg'}
        if set(evidence['files'])!=expected:
            raise ValueError('转换记录与目标文件不符')
        for name,sha in evidence['files'].items():
            if name not in ('figure.svg','figure.pptx') or digest(out/name)!=sha:
                raise ValueError('转换文件已变动。保留原始识别结果，重新核对修改。')
        if record['kind']=='raster' and not result['recognition_verified']:
            raise ValueError('缺少原始识别记录')
        if load(out/'master.json')!=dict(raw=result.get('svg_sha256',record['source_sha256']),
                                         master=evidence['files']['figure.svg']):
            raise ValueError('Master SVG 与原始路径的绑定不符')
        return dict(result,status='needs_review',files=evidence['files'])
    if result['recognition_verified']:
        return dict(result,status='received')
    if (out/'submission.json').exists():
        return dict(result,status='check_existing_job')
    if (out/'prepared.json').exists():
        return dict(result,status='awaiting_authorization')
    return dict(result,status='needs_text_inventory' if record['kind']=='raster' else 'native_source')


def convert(args,expected_labels=None):
    src,out=args.source.resolve(),args.output.resolve()
    native=src.suffix.lower()=='.svg'
    if not src.is_file() or src.parent==out:
        raise ValueError('指定原图并使用独立转换目录')
    record=dict(source_sha256=digest(src),target=args.target,kind='svg' if native else 'raster')
    if args.group_map:
        record['group_map_sha256']=digest(args.group_map)
    if not native:
        record['pixels']=inspect_image(src)['pixels']
    if out.exists() and not (out/'source.json').exists() and any(out.iterdir()):
        raise ValueError('请选择新的转换目录，禁止替换已有文件')
    out.mkdir(parents=True,exist_ok=True)
    bind(out/'source.json',record)
    status=conversion_status(out,src)
    if status['status']=='needs_review':
        return status
    if args.received_job and (args.authorize_upload or args.approved_credits):
        raise ValueError('已有接收任务不得同时新提交')
    labels=args.text_manifest
    raw=src
    if native:
        if any((labels,args.text_free,args.prepared,args.authorize_upload,args.approved_credits,args.received_job,args.treatment)):
            raise ValueError('选定的原生 SVG 直接使用本地后端，无需识别或替换图形')
    elif status['recognition_verified']:
        raw=out/'received-vector.svg'
        labels=out/'text-manifest.json' if load(out/'prepared.json')['text_sha256'] else None
    else:
        if not (labels or args.text_free):
            return status
        if labels:
            manifest=load(labels)
            validate_text(manifest,record['pixels'])
            if manifest.get('source_sha256',record['source_sha256'])!=record['source_sha256']:
                raise ValueError('文字清单未绑定当前原图')
            if expected_labels is not None:
                validate_inventory(manifest,expected_labels)
        elif expected_labels:
            raise ValueError('原图有可见文字，不能走无字图分支')
        image=args.prepared or (src if args.text_free and args.treatment!='processed' else None)
        if not image:
            return dict(status,status='needs_verified_clean_image')
        image=image.resolve()
        check=inspect_image(image)
        if (check['pixels']!=record['pixels'] or
            ((labels or args.treatment=='processed') and check['sha256']==record['source_sha256'])):
            raise ValueError('核对去字图或处理结果，禁止用带字原图替代或改变画布')
        if args.text_free and args.treatment=='skip' and check['sha256']!=record['source_sha256']:
            raise ValueError('无字图应直接使用选定的原图')
        if not args.treatment:
            return dict(status,status='needs_treatment_choice')
        prepared=dict(source_sha256=record['source_sha256'],input_sha256=check['sha256'],
                      text_sha256=digest(labels) if labels else None,treatment=args.treatment)
        bind(out/'prepared.json',prepared)
        if labels:
            saved=out/'text-manifest.json'
            if not saved.exists():
                with saved.open('xb') as f:
                    f.write(labels.read_bytes())
            if digest(saved)!=prepared['text_sha256']:
                raise ValueError('文字清单有变化')
            labels=saved
        if not args.received_job and not (args.authorize_upload and (args.approved_credits or 0)>0):
            return conversion_status(out,src)
        scripts,py=runtime(args.cell_su7_scripts)
        if args.received_job:
            raw,receipt=received(args.received_job.resolve(),prepared['input_sha256'],prepared['text_sha256'])
            saved=out/'received-vector.svg'
            if not saved.exists():
                with saved.open('xb') as f:
                    f.write(raw.read_bytes())
            if digest(saved)!=receipt['svg_sha256']:
                raise ValueError('本地已有不同的识别结果，禁止覆盖')
            raw=saved
        else:
            if (out/'received-vector.svg').exists() or (out/'receive-state.json').exists():
                raise ValueError('已存在接收记录，禁止重传')
            raw,receipt=recognize(out,scripts,py,image,args.approved_credits)
        bind(out/'recognition.json',dict(image_id=receipt['image_id'],credits_left=receipt.get('credits_left'),
             input_sha256=prepared['input_sha256'],svg_sha256=digest(raw)))

    scripts,py=runtime(args.cell_su7_scripts)
    svg=out/'figure.svg'
    if labels and digest(labels)!=load(out/'prepared.json')['text_sha256']:
        raise ValueError('原文字清单已变化')
    if not (out/'master.json').is_file():
        if svg.exists():
            raise ValueError('发现未绑定的 SVG，禁止沿用或覆盖')
        if labels:
            manifest=load(labels)
            # cell_su7 inserts each text at its paint index. Identical default
            # indexes would reverse individually measured lines of one label.
            if all('paint_order' not in item for item in manifest['text_elements']):
                start=len(ET.parse(raw).getroot())
                for index,item in enumerate(manifest['text_elements'],start):
                    item['paint_order']=index
                labels=out/'text-order.json'
                bind(labels,manifest)
            invoke(scripts,py,'merge_live_text','--input-svg',raw,'--text-manifest',labels,'--output-svg',svg)
            line_groups={}
            for item in manifest['text_elements']:
                if item.get('source_label') and item['source_label']!=item['id']:
                    line_groups.setdefault(item['source_label'],[]).append(item['id'])
            if line_groups:
                organize(svg,line_groups)
        else:
            with svg.open('xb') as f:
                f.write(raw.read_bytes())
        if args.group_map:
            organize(svg,load(args.group_map))
        bind(out/'master.json',dict(raw=digest(raw),master=digest(svg)))
    if load(out/'master.json')!=dict(raw=digest(raw),master=digest(svg)):
        raise ValueError('原始路径或合字稿发生变化')
    audit=invoke(scripts,py,'validate_vector_svg','--svg',svg)
    if audit.get('status')!='PASS' or audit.get('sha256')!=digest(svg):
        raise ValueError('cell_su7 校验不符')
    if not native:
        _,_,w,h=audit['view_box']
        a,b=record['pixels']
        if not math.isclose(w/h,a/b,rel_tol=.001):
            raise ValueError('返回稿画幅比例不符')
    files={'figure.svg':digest(svg)}
    if args.target=='pptx':
        deck=out/'figure.pptx'
        if deck.exists():
            raise ValueError('已有 PPTX，请先核对原件')
        result=invoke(scripts,py,'run_cell_su7','--input-svg',svg,'--application','ppt','--output-root',out)
        generated=Path(result['pptx']).resolve()
        if not result.get('ok') or not generated.is_relative_to(out) or not generated.is_file():
            raise ValueError('原生 PPTX 未就位')
        native_ppt(py,svg,generated,deck,audit['view_box'])
        files[deck.name]=digest(deck)
    bind(out/'result.json',dict(files=files))
    return conversion_status(out,src)
