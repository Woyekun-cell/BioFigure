"""Evidence-linked layouts. Local exploratory output only, never sign off a plate."""
import csv
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import re
import subprocess


# Search by the evidence requested. The matched cards are references, not a join.
EVIDENCE = (
    (r'物种树|系统发育树|进化树|phylogenetic tree','物种树'),
    (r'基因家族扩缩|家族扩张|扩张与收缩|family expansion','家族扩缩'),
    (r'拷贝数|copy numbers?','拷贝数热图'),
    (r'共线性|synteny','共线性'),
    (r'表达量|表达矩阵|转录组|基因表达|transcriptom|gene expression','表达热图'),
    (r'蛋白组|蛋白质组|蛋白丰度|proteom','蛋白丰度'),
    (r'代谢组|代谢物丰度|metabolom','代谢组'),
    (r'菌群组成|微生物组|微生物丰度|microbiom','群落组成'),
    (r'效应量|置信区间|effect size','森林图'),
)


def evidence_views(text):
    if not re.search(r'[、，,和与及]|以及|同时|\band\b',text,re.I):
        return []
    return [query for pattern,query in EVIDENCE if re.search(pattern,text,re.I)]


def single_scope(text):
    return bool(re.search(r'(?:仅|只)(?:想|需要|要)?(?:修改|调整|改|保留|展示|画|做|看)(?!.*(?:组合图|联图|多面板))|'
                 r'单独画|分别画|分开画|(?:单图|不要组图)|'
                 r'单[个张幅一](?:的)?(?:图表|面板|热图|散点图|火山图|物种树|箱线图|折线图)|'
                 r'(?:不要|不需要|不用|别|不想|不)(?:做|画|用)?(?:拼|合并|整合|多面板|组合|组图|排版)|'
                 r'只(?:想|需要|要)?(?:画|看|保留|做)(?:一张|一幅|一个)?(?:单|热图|物种树|散点|时序|共线性|柱状|火山)|'
                 r'\b(?:no|without)\s+(?:a )?(?:multi[- ]?panel|composite|layout)|'
                 r'\b(?:single|one|just a|only a)\s+(?:panel\b|scatter|heatmap|tree|plot\b)',text,re.I))


def wants_plate(text, chart, *, directory=False):
    from biofigure_model import structure, predict, VISUAL_TERMS
    if single_scope(text):
        return False
    if re.search(r'多面板|组合图|(?<!基因)组图|联图|整版图|[两三四五六八十\d]联|'
                 r'拼成|拼到|拼在|左右各|(?:上下|左右)[两三二\d][列排栏]|复杂.{0,8}大图|'
                 r'各(?:画|用|占)一[幅张个格]|[几两二三四五六八\d][幅张个]图.{0,12}(?:同页|对齐|共用|共享|一页)|'
                 r'\bmulti[- ]?panel\b|\bcomposite (?:plate|figure)\b|'
                 r'\b(?:two|three|four|several|multiple|\d+)\s+(?:charts|plots|panels)\b',text,re.I):
        return True
    cues = structure(text)
    # Split the request into actual positions, not multiple legends or annotations.
    regions = set(re.findall(r'([左右上下])(?:边|侧|列|方|面|半|栏|排|格|图|部)',text))
    labels = re.findall(r'(?:^|[\s，,、。])([a-hA-H])[\s.、)]',text)
    if (len(set(labels))>=2 and re.search(r'图|面板|排版|panels?',text,re.I)
            and not re.search(r'\bvs\.?\s|分组|组别|样本|阶段|组[间内]',text,re.I)):
        return True
    if 'arrangement=overlay' in cues or ('arrangement=restrict' in cues and len(regions)<2):
        return False
    # A directory is checked against the supported packages before any proposal.
    named_view = chart or re.search(r'散点|森林图|气泡图|雷达图|饼图|柱图|折线|scatter|forest plot|bubble plot',text,re.I)
    if not named_view and not re.search(r'标注|注释|图例|相关性?|回归|关联分析|correlation|regression',text,re.I):
        if len(evidence_views(text))>=2 or (directory and not any(p.search(text) for p in VISUAL_TERMS)):
            return True
    multiple = 'views>=2' in cues
    layout = any('arrangement='+k in cues for k in ('parts','assemble','positions'))
    if not multiple and re.search(r'图例|注释|坐标轴|legend|annotation|\bvs\.?\s',text,re.I):
        return False
    if (multiple and layout) or (len(regions)>=2 and re.search('图|分析|结构|分布|表达|对齐|拼',text)):
        return True
    if not (multiple or layout or re.search(r'大图|几张|多图|overview',text,re.I)):
        return False
    if chart and not multiple and not layout:
        return False
    prediction = predict({'request':text})
    return bool(prediction and prediction.get('strong_chart') and
                prediction['shortlist'][0]['category']=='multi')


def composition(text, personal, layout=None):
    candidates = []
    if personal:
        from plate_memory import lookup
        subjects = {'aligned':'堆叠柱状图 聚类热图 森林图 气泡图',
                    'comparative':'物种树 家族扩缩 拷贝数 受体组成 共线性 表达量'}
        hits = lookup((text+' '+subjects.get(layout,'')).strip(),limit=6)
        if hits:
            candidates.append(hits.pop(0))
            covered = candidates[0]['matched']
            # Reward additional, distinct evidence in the second reference.
            def benefit(hit):
                new = [t for t in hit['matched'] if not any(t in c for c in covered)]
                return len(new),hit['score']
            if hits:
                candidates.append(max(hits,key=benefit))
    return dict(references=candidates, checks=[
        '逐面板匹配图卡、输入表和绘图代码。固定原有次序，面板按样本或家族键连接。',
        '同一比较共用行序、尺度和色义。区分来源、单位和统计口径。',
        '保留有含义的色阶，点、箭头和图例各自描边，堆叠只描外缘。虚线要有明确含义。',
        '回读实际 PDF 和 PNG，检查相邻字、圆点、图例与面板间距。'])


# Gallery cards supply geometry only. The archived scripts supply the data design.
SOURCES = {
    'A':('PATTERN-PHYLO-TREE-001','tree'), 'B':(None,'CG22'),
    'C':('2eb71071699bc702458b','composition ribbons'),
    'D':('b7978bec778fb1ee703e','horizontal stack'),
    'E':('35b582448f238b4a2693','clustered circular matrix'),
    'F':('0ff80441b1a16a06ceb9','local synteny'),
    'G':('95bc4a6438bc87705b98','ranked marks only'),
    'H':('e733554efc447e593391','paired matrix layout only')
}


def panel_search(text, layout, directory):
    from gallery_reference_cards import gallery_cards
    from biofigure_model import VISUAL_TERMS
    if layout=='comparative':
        requests = [(p,'',case) for p,(case,role) in SOURCES.items() if p not in ('A','B')]
    else:
        parts = [m.group() for pattern in VISUAL_TERMS if (m:=pattern.search(text))]
        if layout=='aligned':
            parts = ['堆叠柱状图','聚类热图','森林图','气泡图']
        elif len(parts)<2:
            views = evidence_views(text)
            if len(views)>=2:
                parts = views
        if len(parts)<2:
            return None
        requests = [(q,q,None) for q in parts[:6]]
    records = []
    missing = []
    size = 0
    for layer,query,case in requests:
        try:
            result = gallery_cards(query,limit=1,case_id=case,directory=directory,preview_only=True)
            size = max(size,result['indexed_records'])
            if result['results']:
                records.append(dict(result['results'][0],layer=layer))
                continue
        except (FileNotFoundError,ValueError):
            pass
        missing.append(case or query)
    return dict(indexed_records=size,results=records,missing=missing)


COMPARATIVE = ['Fig02/'+f+'.tsv' for f in ('CG22','ReceptorComposition','Alluvial','CopyNumber','CopyChange')]
COMPARATIVE += ['Fig03/'+f for f in ('Fig3a_lollipop.tsv','emale_genes.csv','links.tsv','emale_tirs.csv',
                                    'emale_gc.csv','counts.tsv','emale_ngaros.csv','Fig3c_bubble.tsv')]
ALIGNED = ['counts.tsv','matrix.tsv','effect.tsv','bubble.tsv']
REFERENCE = ['01_Figures/Fig02.pdf','01_Figures/Fig03.pdf'] + [
    '03_Code/'+name+'.R' for name in ('CG22','CG22set/alluvial_medium','CG22set/olfactory22',
                                     'CG22set/copy22','CG22set/copy_change_rows','Fig3a_lollipop','Fig3c_bubble')]


def describe(source):
    root = source.expanduser().resolve(strict=True)
    if (root/'02_Data').is_dir():
        root /= '02_Data'
    comparative = (root/'Fig02').is_dir() or (root/'Fig03').is_dir()
    files = list(COMPARATIVE if comparative else ALIGNED)
    if not comparative and (root/'metadata.tsv').is_file():
        files.append('metadata.tsv')
    missing = [f for f in files if not (root/f).is_file() or not (root/f).stat().st_size]
    if missing:
        raise ValueError('组图所需表格缺失或为空。请核对 Fig02/Fig03 数据包或同键四表目录。缺少 '+', '.join(missing))
    return dict(source=str(root),layout='comparative' if comparative else 'aligned',
                panels='ABCDEFGH' if comparative else 'ABCD',tables=files,verified_values=False)


def plan_tables(source):
    """Check row identity before suggesting that the four layers share an axis."""
    data = describe(source)
    if data['layout']=='aligned':
        ids = None
        for name in ALIGNED:
            with (Path(data['source'])/name).open(encoding='utf-8-sig',newline='') as stream:
                table = csv.DictReader(stream,delimiter='\t',quoting=csv.QUOTE_NONE)
                if (table.fieldnames or []).count('id')!=1:
                    raise ValueError(f'{name} 需要唯一的 id 连接键列')
                keys = set()
                for row in table:
                    key = row.get('id')
                    if not key or not key.strip() or key in keys:
                        raise ValueError(f'{name} 的 id 连接键有空值或重复')
                    keys.add(key)
            if len(keys)<2 or (ids is not None and ids!=keys):
                raise ValueError(f'{name} 的连接键需与其他表完全一致，至少两行。未自动取交集。')
            ids = keys
        data['shared_ids'] = len(ids)
    return data


def digest(file):
    return sha256(file.read_bytes()).hexdigest()


def rows(path):
    with path.open(encoding='utf-8-sig',newline='') as f:
        return list(csv.DictReader(f,delimiter='\t',quoting=csv.QUOTE_NONE))


def photo_inputs(root, photos):
    manifest = root/'Fig02/CG22_photos.tsv'
    table = rows(manifest)
    result = {'Fig02/CG22_photos.tsv':digest(manifest),'outline.tsv':digest(photos/'outline.tsv')}
    if len(table)!=22:
        raise ValueError('照片清单与材料数不符')
    for row in table:
        name = row['File']
        path = (photos/name).resolve(strict=True)
        # The published source manifest shares one montage in the parent directory.
        if (Path(name).name != name and name!='../Wei_Fig2.jpg') or path.parent not in (photos,photos.parent):
            raise ValueError('照片须来自本地指定目录或原始拼图')
        result[name] = digest(path)
        if result[name]!=row['sha256']:
            raise ValueError('照片与清单不符 '+name)
    return dict(sha256=result,reference_only=sum('unverified' in r['License'].lower() for r in table))


def measure_labels(path, size, panels):
    """Separating-axis test on measured, rotated type boxes, in figure millimetres."""
    labels = rows(path)
    if set(l['panel'] for l in labels) != set(panels):
        raise ValueError('面板不齐')
    boxes = []
    page = []
    closest = math.inf
    pair = None
    for label in labels:
        name = label['panel']+' '+label['text']
        x,y,w,h,j,angle = [float(label[k]) for k in ('x','y','width_mm','height_mm','just','angle')]
        if not (all(map(math.isfinite,(x,y,w,h,j,angle))) and min(w,h)>0):
            raise ValueError('无效的文字尺寸 '+name)
        a = math.radians(angle)
        u = (math.cos(a),-math.sin(a))
        v = (-u[1],u[0])
        x += u[0]*w*(.5-j)
        y += u[1]*w*(.5-j)
        dx = (w*abs(u[0])+h*abs(v[0]))/2
        dy = (w*abs(u[1])+h*abs(v[1]))/2
        page.extend([x-dx,y-dy,size[0]-x-dx,size[1]-y-dy])
        for xx,yy,ww,hh,p,q,other,hx,hy in boxes:
            if abs(x-xx) > hx+dx+closest or abs(y-yy) > hy+dy+closest:
                continue
            sep = max(abs((x-xx)*i+(y-yy)*k)
                      -sum(width*abs(axis[0]*i+axis[1]*k)/2
                           for width,axis in ((w,u),(h,v),(ww,p),(hh,q)))
                      for i,k in (u,v,p,q))
            if sep < closest:
                closest,pair = sep,[other,name]
        boxes.append((x,y,w,h,u,v,name,dx,dy))
    return dict(labels=len(labels), min_font_pt=min(float(r['pt']) for r in labels),
                min_page_margin_mm=round(min(page),4), min_separating_gap_mm=round(closest,4), closest=pair)


def compose(source, output, photos=None, task=None, palette_id=None, colors=''):
    import color_history
    from PIL import Image
    from pypdf import PdfReader

    data = describe(source)
    root = Path(data['source'])
    proof = dict(agent='BioFigure',stage='exploratory',render_authorized=False,
                 accepted_artifact=False,publication_ready=False,data=data)
    comp = data['layout']=='comparative'
    name,size = ('Pampus',(360,298)) if comp else ('Aligned',(183,145))
    script = Path(__file__).resolve().with_name(data['layout']+'_plate.R')
    proof['sha256'] = {f:digest(root/f) for f in data['tables']}
    proof['sha256'][script.name] = digest(script)
    if comp:
        proof['reference_layers'] = SOURCES
        if root.name=='02_Data':
            proof['references'] = {f:digest(root.parent/f) for f in REFERENCE if (root.parent/f).is_file()}
        proof['notes'] = [
            '22 份材料的归档探索集。C 相邻色带只表示同一分类，D 为受体候选蛋白数。',
            'E 为原选 283 个家族的 log2(1+拷贝数) 聚类，G 保留原表每方向 10 个家族及边界并列选择。',
            'F 为局部基因模型，彩带叠加在 DNA 比对上，不能与 D 或 G 的计数互换。',
            'H 颜色为文库 CPM 中位数的 log1p 色阶，面积为检出文库数，0 库留白。JO/JT 沿用原代码，未假定文库独立。']
    else:
        proof['sha256']['figure_style.R'] = digest(script.with_name('figure_style.R'))
        proof['notes'] = ['相邻条带连接同类占比，不表示流量。矩阵按行标准化，区间直接取自输入。']
    dest = output.expanduser().resolve()
    cmd = ['Rscript','--vanilla',str(script),str(root),str(dest)]
    if photos:
        if not comp:
            raise ValueError('--photos 只适用于比较基因组照片清单')
        photos = photos.expanduser().resolve(strict=True)
        proof['photos'] = photo_inputs(root,photos)
        cmd.append(str(photos))
    levels = ['Single-copy','Multi-copy','Partial','Species-only','Unassigned']
    if not comp:
        with (root/'counts.tsv').open(encoding='utf-8-sig') as f:
            levels = [v for v in f.readline().rstrip('\r\n').split('\t') if v!='id']
    from palette_select import choose, color, studio_mentions, _library, LIB
    from scientific_palette import SCALES, plate_scales, strip_scales, scale_mentions
    proof['gradients'] = plate_scales(data['layout'],colors)
    proof['sha256'][SCALES.name] = digest(SCALES)
    env = {**os.environ,'BIOFIGURE_PANEL_STOPS':json.dumps(
        {role:g['stops'] for role,g in proof['gradients'].items()})}
    if list(scale_mentions(colors)):
        colors = strip_scales(colors)
        if not list(studio_mentions(colors,_library(LIB.read_bytes()))) and not palette_id:
            from palette_select import visual_feedback
            if not visual_feedback(colors) and '#' not in colors and not re.search('禁用|不要|避免|排除',colors):
                colors = ''
    selection = None
    if palette_id or colors:
        selection = choose(kind='categorical',levels=levels,request=colors,palette_id=palette_id,
                           family='multipanel',mark='stack',background='#FFFFFF')
    else:
        # Only explicit feedback on the same layout and labels overrides the reference.
        prior = [p for p in color_history.entries('multipanel',limit=None,include_avoided=True)
                 if p.get('color_by')==data['layout'] and set(p.get('mapping',{}))==set(levels)]
        selection = next((p for p in prior if p['rating']=='prefer'),None)
        if not selection and any(p['rating']=='avoid' and p['palette_id']=='custom' for p in prior):
            selection = choose(kind='categorical',levels=levels,family='multipanel',mark='stack')
    if selection:
        proof['stack_selection'] = selection
        if comp and not photos:
            cmd.append('')
        cmd.append(','.join(color(selection['mapping'][v]) for v in levels))
    dest.mkdir(parents=True,exist_ok=False)
    run = subprocess.run(cmd,cwd=dest,text=True,capture_output=True,env=env)
    if run.returncode:
        raise ValueError('组图绘制失败 '+(run.stderr or run.stdout)[-1200:])
    if run.stderr.strip():
        proof['renderer_messages'] = run.stderr.strip()
    png,pdf = dest/(name+'.png'),dest/(name+'.pdf')
    with Image.open(png) as image:
        px = image.size
        image.verify()
    doc = PdfReader(str(pdf))
    box = doc.pages[0].mediabox
    mm = [float(v)*25.4/72 for v in (box.width,box.height)]
    if len(doc.pages)!=1 or any(abs(m-s)>.4 or abs(p-s*360/25.4)>5 for m,p,s in zip(mm,px,size)):
        raise ValueError('输出画幅或分辨率异常')
    qa = measure_labels(dest/'labels.tsv',size,data['panels'])
    qa.update(pdf_mm=mm,png_px=px)
    if min(qa['min_separating_gap_mm'],qa['min_page_margin_mm']) < 0:
        raise ValueError('检测到文字相交或越界 '+str(qa))
    proof['metrics'] = qa
    if any(digest(root/f)!=proof['sha256'][f] for f in data['tables']):
        raise ValueError('输入在绘制期间变化，须重新核对')
    data['verified_values'] = True
    colors = rows(dest/'palette.tsv')
    mapping = {r['label']:r['color'] for r in colors[:len(levels)]}
    if list(mapping)!=levels:
        raise ValueError('成图类别标签与输入不符')
    decision = dict(kind='categorical',palette_id=proof.get('stack_selection',{}).get('palette_id','custom'),
                    color_by=data['layout'],mark='stack',stack_outline='outer',mapping=mapping)
    proof['other_layers'] = colors[len(levels):]
    proof['palette_decision'] = decision
    proof['artifacts'] = {f.name:digest(f) for f in dest.iterdir() if f.is_file()}
    task = task or digest(png)
    proof['gradient_candidate_ids'] = {}
    for field,g in proof['gradients'].items():
        layer = dict(kind=g['kind'],palette_id='bf-'+g['code'].lower(),color_by=field,
                     scale_sha256=proof['sha256'][SCALES.name],direction=1,
                     endpoints=[g['stops'][0],g['stops'][-1]],
                     mark={'gain':'fill','loss':'fill','expression':'point','effect':'point',
                           'bubble':'point'}.get(field,'heatmap'))
        proof['gradient_candidate_ids'][field] = color_history.remember('multipanel',task,layer,png)
    proof['candidate_ids'] = color_history.remember('multipanel',task,decision,png)
    path = dest/'proof.json'
    with path.open('x',encoding='utf-8') as out:
        json.dump(proof,out,ensure_ascii=False,allow_nan=False,indent=2)
    return dict(agent='BioFigure',proof=str(path),pdf=str(pdf),png=str(png),metrics=qa,
                stage='exploratory',candidate_ids=proof['candidate_ids'],gradient_candidate_ids=proof['gradient_candidate_ids'],accepted_artifact=False,
                reference_only_photos=proof.get('photos',{}).get('reference_only',0))
