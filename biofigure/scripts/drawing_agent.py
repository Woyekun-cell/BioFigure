#!/usr/bin/env python3
"""BioFigure local drawing assistant. A plan is not a render authorization."""
import argparse
from contextlib import closing
import json
from pathlib import Path
import re
import sqlite3

import yaml

import color_history
import palette_select as palette
import personal_style as taste

ROOT = Path(__file__).resolve().parents[1]


def family_name(value):
    if value and value not in yaml.safe_load((ROOT/'schemas/figure-request.schema.yaml').read_bytes())['figure_family']:
        raise ValueError('请用标准图族名称，例如 time-series、composition、distribution 或 matrix')
    return value


def learn(args):
    family = family_name(args.family)
    task = args.task.strip()
    if not family or not task:
        raise ValueError('返修需要图族和稳定的 --task ID')
    origin = 'task' if args.task_only else 'request'
    settings = palette.visual_feedback(args.request)
    for pair in args.set:
        k,v = pair.split('=',1)
        taste.validate(k,v,family=family,source=origin)
        settings[k] = v
    if not settings:
        raise ValueError('没有识别到明确的视觉偏好。用 --set 键=值 指定，不从数据、统计或自动建议学习')
    with closing(taste.connect(taste.default_path())) as db:
        before = taste.preferences(db,family)
        evidence = taste.observe_many(db,family,task,settings,origin)
        after = taste.preferences(db,family)
        local = [r[0] for r in db.execute("SELECT feature FROM taste_events WHERE family=? AND task=? AND source='task'",
                                         (family,task)) if r[0] in settings]
    return dict(agent='BioFigure',family=family,recorded=settings,task=task,task_only=local,
                votes=evidence,before=before,defaults=after,window=taste.WINDOW,
                request_threshold=taste.REQUESTS,accepted_artifact=False)


def plan(args):
    text = args.request.strip()
    if not text:
        raise ValueError('需要绘图需求')
    note = {'agent':'BioFigure','advisory_only':True,'render_authorized':False}
    needs = []
    family = family_name(args.family)
    from mechanism import plan as mechanism_plan, route as mechanism_request, FAMILY as mechanism_family, art_direction, IMAGE_EXTENSIONS
    image_input=bool(args.reference_image or (args.input and args.input.suffix.lower() in IMAGE_EXTENSIONS))
    if family==mechanism_family or (family is None and mechanism_request(text,args.case_id,has_image=image_input)):
        result=mechanism_plan(text,args.case_id,args.reference_image,args.no_search,source=args.input)
        task=(args.task or '').strip()
        if task:
            result['task_id']=task
            result['style']=dict(explicit={},learned={},task={})
        if not args.no_preferences and not result['blind']:
            result['color_candidates']=color_history.entries(mechanism_family,limit=3)
            # A correction applies to the same task, never a different reference or a requested restyle.
            if task and not result['pinned'] and result['art_direction']==art_direction('',False):
                local=taste.snapshot(mechanism_family,task=task).get('task_settings',{})
                if local.get('mechanism_finish')=='preserve_detail':
                    result['style']['task']['mechanism_finish']='preserve_detail'
                    result['needs_review'].append('同一任务返修时，建议保留用户指定参考的结构层次和质感，按当前要求继续打磨。')
        return result
    from protein_design import route as protein_request, plan as protein_plan
    if family in (None,'multipanel') and protein_request(text,args.input,args.case_id):
        note.update(protein_plan(text,args.case_id,args.input))
        note['style']={'explicit':palette.intent(text)}
        note['needs_review']=note['checks']
        return note
    from scientific_palette import numeric_kind, scale_mentions, strip_scales, panel_guide
    g_codes = [g for g,neg,_ in scale_mentions(text) if not neg]
    multi_scale = len(g_codes)>1 or (g_codes and any(
        not neg for _,neg,_ in palette.studio_mentions(text,palette._library(palette.LIB.read_bytes()))))
    explicit = palette.visual_feedback(strip_scales(text) if multi_scale else text)
    if multi_scale and args.levels:
        args.request = strip_scales(text)
    if args.limits and not args.kind and not args.levels:
        args.kind = numeric_kind(text,args.center,args.palette_id)
    text = re.sub(palette.NEG+r'(?:画|绘制)?(?:火山图|volcano|umap|韦恩图|维恩图|venn|热图|heat\s*map|堆叠图|stacked|箱线图|boxplot|小提琴图|violin|散点图|scatter|折线图|时序图)', '', text, flags=re.I)
    user_chart = re.search(r'火山图|volcano|umap|韦恩|维恩|venn|热图|heat\s*map|堆叠|stacked|箱线|boxplot|小提琴|violin|散点|scatter|折线|曲线|时序|time[- ]series',text,re.I)
    hint = text if user_chart else None
    from compose_plate import wants_plate, composition, plan_tables
    directory = bool(args.input and args.input.is_dir())
    import layer_plan
    evidence=layer_plan.inspect(text,getattr(args,'reference_image',()))
    note['layer_evidence']=evidence
    overlay=layer_plan.choose(text,args.input,family,args.case_id,evidence)
    if overlay:
        note['overlay']=overlay
        family=family or ('tree' if overlay['base']=='tree' else None)
        needs.extend(overlay['review'])
    if not overlay and not family and not args.case_id and (
            evidence.get('separate_panels') or wants_plate(text,user_chart,directory=directory)):
        family='multipanel'
    if directory and not overlay and (family!='multipanel' or args.case_id):
        raise ValueError('已保留指定的单图或参考范围。请用 --input 指定对应的单表 CSV/TSV 文件，未自动合并目录。')
    if not family:
        if args.time or re.search(r'时序|时间序列|time[- ]series',text,re.I):
            family='time-series'
        elif re.search(r'热图|heat\s*map',text,re.I):
            family='matrix'
        elif re.search(r'umap|单细胞',text,re.I):
            family='single-cell'
        elif re.search(r'堆叠|stacked|组成|占比',text,re.I):
            family='composition'
        elif args.group or re.search(r'箱线|boxplot|小提琴|violin',text,re.I):
            family='distribution'
    if directory:
        if any((args.time,args.group,args.value,args.unit,args.sampling,args.color_by)):
            raise ValueError('组图目录按各表字段核对。单表参数请配合实际 CSV/TSV。')
        if overlay and overlay['base']=='tree':
            if 'inputs' not in overlay:
                raise ValueError('单树叠加需 CG22.tsv、Alluvial.tsv、ReceptorComposition.tsv 三张表。其他图层请先用描述规划。')
            note['data']=dict(layout='tree_layers',**overlay['inputs'])
        else:
            note['data'] = plan_tables(args.input)
        needs.append('核对各表的连接键、数量口径、图例单位和授权，文件齐全不代表内容已经核验')
    if family=='multipanel' and not args.case_id:
        note['composition'] = composition(text,not args.no_preferences,note.get('data',{}).get('layout'))
    note['family'] = family
    args.family = family
    if family and not args.no_preferences:
        note['color_candidates'] = color_history.entries(family,kind=args.kind,limit=3)
    defaults = taste.snapshot(family)['defaults'] if not args.no_preferences else {}
    note['style'] = {'explicit':explicit,'learned':{k:v for k,v in defaults.items() if k not in explicit}}
    if not overlay and not args.case_id and not user_chart and family!='multipanel':
        from figure_intent import suggest
        note['chart_hint'] = suggest(text)
    signature = {}
    selection = None
    if args.input and not directory:
        from table_signature import signature as table_features
        signature = table_features(args.input)
        from profile_figure_data import profile
        complete = bool(args.value and args.sampling and (args.group or args.time))
        if not complete and any((args.value,args.time,args.sampling,args.group)):
            needs.append('选图建议需要明确测量列、分组或时间列及采样设计')
        data = profile(args.input, args.group, args.unit, args.missing,
                       value=args.value if complete else None, sampling=args.sampling if complete else None,
                       time=args.time if complete else None, color_by=args.color_by)
        cols = data['columns']
        if not (args.case_id or overlay or family == 'multipanel' or evidence['images']):
            from gallery_choice import advise
            selection = advise(args.request, data, time_column=args.time, groups=args.group)
            if selection:
                note['selection'] = {k:selection[k] for k in ('status','goal','fields','check','reason','query') if k in selection}
                needs.append(selection.get('reason') or selection['check'])
                note.pop('chart_hint',None)
        note['data'] = dict(rows=data['rows'],columns=list(cols),missing={k:v['missing_rows'] for k,v in cols.items() if v['missing_rows']},
                            duplicate_rows=data['duplicate_full_rows'],source=data['source'])
        if args.time and not complete and args.time not in cols:
            raise ValueError('unknown time column')
        if 'chart_decision' in data:
            decision = data['chart_decision']
            note['design'] = decision
            if decision['status']=='needs_context':
                needs.extend(decision['rationale'])
            elif not hint:
                hint = decision['gallery_query']
        names = {re.sub(r'[^a-z0-9]','',k.lower()):k for k in cols}
        if selection and selection['status']=='conditional' and '火山图' in selection['query']:
            note['possible_fields'] = selection['fields']
        elif not selection and re.search(r'volcano|火山',text,re.I):
            effect = next((names[k] for k in ('log2foldchange','log2fc','logfc') if k in names),None)
            significance = next((names[k] for k in ('padj','fdr','adjpval','qvalue','pvalue','pval') if k in names),None)
            if not effect or not significance or any(cols[k]['observed_type']!='numeric' for k in (effect,significance)):
                needs.append('火山图需数值型效应量和显著性列，不能将原始表达矩阵当成差异结果')
            else:
                note['possible_fields'] = [effect, significance]
                needs.append('确认效应量方向、对数底、显著性列含义、阈值与零值处理')
        if not selection and re.search('umap',text,re.I) and any(k not in names or cols[names[k]]['observed_type']!='numeric' for k in ('umap1','umap2')):
            needs.append('需核实两列 UMAP 坐标及细胞 ID，不能将表达量当坐标')
        if args.color_by and args.kind in ('sequential','diverging'):
            if cols[args.color_by]['observed_type']!='numeric':
                raise ValueError('连续色标需要有限数值列')
        if args.color_by and args.kind not in ('sequential','diverging'):
            info = cols[args.color_by]
            if info['observed_type']=='numeric' and not args.kind and not args.levels:
                needs.append('数值型颜色列需要明确类别、连续量或发散量，请指定 --kind')
            else:
                observed = info['levels']
                if args.levels and set(observed)-set(args.levels):
                    raise ValueError('给出的配色标签未覆盖输入类别')
                args.levels = args.levels or observed
    elif args.group or args.unit or args.time or args.value or args.sampling:
        raise ValueError('数据列检查需要 --input CSV/TSV')
    if not args.input:
        needs.append('尚未提供数据，仅供选图与配色参考。正式绘图前核对数据、字段和采样设计')
    from biofigure_model import predict
    context = dict(request=text,group=args.group,time=args.time,unit=args.unit,signature=signature,
                   value=args.value,sampling=args.sampling,case_id=args.case_id)
    neural = predict(dict(note,**context))
    if neural:
        note['model'] = {k:v for k,v in neural.items() if k!='actions'}
        if selection or overlay or args.case_id or (user_chart and family!='multipanel') or note.get('design'):
            note['model']['shortlist'] = []
            note['model']['strong_chart'] = False
        elif neural.get('strong_chart') and (family!='multipanel' or neural['shortlist'][0]['category']=='multi'):
            first, second = neural['shortlist'][:2]
            note['chart_hint'] = dict(first,model=neural['model'],margin=round(first['score']-second['score'],5))
    guide = panel_guide(text,note.get('data',{}).get('layout')=='comparative')
    if guide:
        note['color_guide'] = guide
    if args.levels or args.kind in ('sequential','diverging'):
        if not args.mark:
            args.mark = 'stack' if family=='composition' else 'line' if family=='time-series' else 'heatmap' if family=='matrix' else 'point'
        note['palette_decision'] = palette.from_args(args,defaults)
        from color_consult import reply
        note['palette_reply'] = reply(note['palette_decision'])
        if args.kind in ('sequential','diverging'):
            note.pop('color_guide',None)
    elif args.candidate or any(k.endswith('_palette') for k in explicit) or args.palette_id or args.project_style or args.lock or args.color_by or 'palette_tone' in explicit or 'hue_range' in explicit:
        needs.append('提供实际标签 --levels 或连续量的 --kind 与 --limits 后锁色')
    note['layout_mode']='overlay' if overlay else 'multipanel' if 'composition' in note else 'single'
    if args.case_id or (not args.no_search and not evidence['images']):
        from gallery_reference_cards import gallery_cards
        query = '' if args.case_id else hint or text
        try:
            result = None
            if overlay and overlay['base']=='tree':
                result=layer_plan.references(overlay.get('template_layers') if overlay['template_compatible'] else overlay['requested'],args.gallery_dir)
                overlay['unavailable']=result['missing']
                if result['missing']:
                    needs.append('部分结构参考缺少可核对预览，请回查原图卡。')
            elif 'composition' in note:
                from compose_plate import panel_search
                result = panel_search(text,note.get('data',{}).get('layout'),args.gallery_dir)
                if result:
                    note['composition']['unavailable'] = result['missing']
            blocked = selection and selection['status']=='needs_context'
            if blocked:
                result = dict(indexed_records=None, results=[])
            elif result is None:
                result = gallery_cards(query,case_id=args.case_id,directory=args.gallery_dir,preview_only=True,
                                       selection=selection,preferences=not args.no_preferences)
            keys = ('layer','gallery_id','title','preview','input_compatibility','required_inputs','material_status',
                    'simulated','selection_note','reuse_boundary','handoff_command')
            note['gallery_size'] = result['indexed_records']
            note['references'] = [{k:t[k] for k in keys if k in t} for t in result['results']]
            if not note['references'] and note.get('composition',{}).get('references'):
                needs.append('对应图卡预览不足，按私人原图及其输入表核对，不替换已指定的参考')
            elif not note['references'] and not blocked:
                needs.append('指定图卡本地不可用，仅按原 ID 补件' if args.case_id else '本地未找到匹配参考，可用原始设计路线')
        except (FileNotFoundError,ValueError) as exc:
            needs.append('本地图卡未能读取 '+str(exc))
    if family and not args.no_preferences:
        from feedback_learning import retrieve
        note['lessons'] = retrieve(dict(figure_family=family,gallery_reference_id=args.case_id,
                                        project_root=str(Path.cwd()),task_id=args.task))
    from analysis_policy import STATISTICS
    if STATISTICS.search(text) and not re.search(r'不(?:做|要|加|进行)?(?:统计|检验|显著性)|仅描述',text):
        needs.append('先确认统计来源、实验单位、比较与校正范围，不能按图形推断显著性')
    note['needs_review'] = needs
    note['style_checks'] = style_checks(note.get('palette_decision',{}))
    if any(re.search(r'采样|缺少|不能将|尚未提供',msg) for msg in needs) and note.get('model'):
        note['model']['requires_data_review'] = True
    note['policy'] = policy(dict(note,**context),neural)
    note['next'] = '先核实缺项，再制定绘图请求' if needs else '按选定图型与字段生成 request.yaml，经 biofigure prepare 和 CP2 再正式绘图'
    return note


def policy(context, neural=None):
    try:
        from analysis_policy import recommend
    except ModuleNotFoundError as exc:
        if exc.name!='analysis_policy':
            raise
        return None
    if neural is None:
        from biofigure_model import predict
        neural=predict(context)
    result=recommend(context,neural)
    # Keep direct requests even when the learned route abstains on that action.
    cues=' '.join([str(context.get('request','')),*context.get('review_issues',[])])
    if context.get('stage')=='revision' or re.search(r'返修|重画|改|调整|换|看不清|修改|不满意|统一|fix|change|revise',cues,re.I):
        checks=[]
        if re.search(r'配色|颜色|色彩|色差|色觉|透明度|color|palette',cues,re.I):
            checks.append('核对指定颜色、候选偏好、标签映射、背景和色觉混淆，检查实际图例与图元。')
        if re.search(r'间距|间隔|留白|图例|字距|文字|描边|重叠|遮挡|碰在一起|盖住|字号|标签|legend|spacing|outline',cues,re.I):
            checks.append('按当前导出重测文字和键距、面板与图例的实际净距，逐层核对填色图元及图例描边。')
        if checks:
            result=result or dict(steps=[],advisory_only=True,render_authorized=False)
            result['explicit_revision_checks']=checks
    return result


def style_checks(decision):
    mark = decision.get('mark')
    return dict(stack_outline=decision.get('stack_outline','outer') if mark=='stack' else None,
                outlines='逐层核填色图元与图例。堆叠只描外缘，各分段相接。热图逐格细描边，点、气泡和图例键各自描边。',
                legend_text_to_tick=.88,legend_key_mm=3,legend_gap_target_mm=[2,4],
                panel_gap_target_mm=[3,5],check_visible_ink=True,
                review='终尺寸核对字距、行距、标签和键、图例和面板。按 layout_spacing.check 实测并返修。')


def history(args):
    family=family_name(args.family)
    if args.action=='candidates':
        return dict(family=family, candidates=color_history.entries(family,limit=args.limit,include_avoided=True))
    if args.action=='rate':
        out=color_history.rate(family,args.task,args.candidate,args.rating)
        out['training']={}
        for kind in palette.KINDS:
            fitted=color_history.train(family,kind)
            if fitted:
                out['training'][kind]={k:v for k,v in fitted.items() if k!='weights'}
        return out
    if args.decision:
        decision=json.loads(args.decision.read_bytes())
    else:
        decision=color_history.rendered_recipe(args.artifact,{})
        if not decision:
            raise ValueError('没有可复核的颜色，请提供本图调色记录')
    keys=color_history.observe(family,args.task,decision,args.artifact,comparison=args.comparison)
    return dict(family=family,candidate_ids=keys,accepted_artifact=False)


def draw(args):
    from run_public_example import run_example, CASES
    if args.input and (args.case!='boxplot' or not args.welch or not args.unit or not args.value_unit):
        raise ValueError('外部示例仅支持已明确同意独立组 Welch 检验的箱线图，其他输入走 plan 和正式绘图流程')
    result=run_example(args.case,args.output,input_path=args.input,experimental_unit=args.unit,
                       independence='independent' if args.input else None,value_unit=args.value_unit)
    family=CASES[args.case][1]
    png=next(Path(f['path']) for f in result['artifacts'] if f['path'].endswith('.png'))
    design=yaml.safe_load(Path(result['design_spec']).read_bytes())
    keys=color_history.remember_render(family,args.task or result['input']['sha256'],png,design)
    return dict(agent='BioFigure',case=args.case,status=result['status'],artifacts=result['artifacts'],
                candidate_ids=keys,policy=policy(dict(family=family,stage='rendered',request=args.case,review_issues=[])),
                style_checks=style_checks({}),accepted_artifact=False)


def review(args):
    from layout_spacing import check
    import hashlib
    from PIL import Image
    family=family_name(args.family)
    with Image.open(args.artifact) as picture:
        picture.verify()
    issues=list(args.issue)
    from analysis_policy import STATISTICS
    if STATISTICS.search(' '.join([args.request,*issues])):
        issues.append('先核对统计来源、实验单位、比较方向、校正范围及原始结果表，不能凭成图添加显著性。')
    evidence=yaml.safe_load(args.inspection.read_bytes()) if args.inspection else {}
    spec=yaml.safe_load(args.spec.read_bytes()) if args.spec else {}
    sha=hashlib.sha256(args.artifact.read_bytes()).hexdigest()
    if evidence.get('artifact_sha256') and evidence['artifact_sha256']!=sha:
        raise ValueError('审阅文件不属于当前成图')
    if not evidence.get('artifact_sha256'):
        issues.append('审阅记录尚未绑定本次成图哈希')
    size=dict(zip(('width_mm','height_mm'),args.size)) if args.size else spec.get('output_size',{})
    problems,measurements=check(evidence,spec,size,args.artifact)
    issues.extend(problems)
    return dict(agent='BioFigure',family=family,artifact_sha256=sha,measurements=measurements,issues=issues,
                stage='revision' if issues else 'rendered',accepted_artifact=False,render_authorized=False,
                policy=policy(dict(family=family,stage='revision' if issues else 'rendered',
                                   request=args.request,review_issues=issues)),style_checks=style_checks({}),
                next='按缺项检查和返修后重测' if issues else '逐层复核实际描边、字距、色义与证据，继续独立 CP4')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    cmds=parser.add_subparsers(dest='action',required=True)
    train=cmds.add_parser('train',help='Train a local model and compare validation checkpoints, without replacing installed weights')
    train.add_argument('--gallery',type=Path,required=True)
    train.add_argument('--output',type=Path,required=True)
    train.add_argument('--cycle',type=int,choices=[1,2,3],default=3)
    o=cmds.add_parser('overlay',help='One tree, shared nodes and leaf coordinates, multiple data layers')
    o.add_argument('--input',type=Path,required=True)
    o.add_argument('--output',type=Path,required=True)
    o.add_argument('--layout',choices=('both','radial','rectangular'),default='both')
    o.add_argument('--scale',default='G06')
    o.add_argument('--palette-id',default='B05')
    o.add_argument('--task')
    c=cmds.add_parser('compose',help='Render a local exploratory multi-panel proof from linked tables')
    c.add_argument('--input',type=Path,required=True,help='Aligned table directory or comparative Fig02/Fig03 package')
    c.add_argument('--output',type=Path,required=True)
    c.add_argument('--photos',type=Path,help='Optional local comparative photo directory')
    c.add_argument('--task')
    c.add_argument('--palette-id',help='Categorical palette for the composition stack')
    c.add_argument('--colors',default='',help='Color brief for the composition stack')
    from color_consult import add_parser, consult
    add_parser(cmds)
    p=cmds.add_parser('plan',help='Check fields, sampling design, gallery candidates and colors')
    p.add_argument('--request',required=True)
    p.add_argument('--family')
    p.add_argument('--task')
    p.add_argument('--input',type=Path)
    p.add_argument('--group',action='append',default=[])
    p.add_argument('--unit')
    p.add_argument('--time')
    p.add_argument('--value')
    p.add_argument('--sampling',choices=['independent','repeated','summary'])
    p.add_argument('--missing',action='append',default=[])
    p.add_argument('--gallery-dir',type=Path)
    p.add_argument('--reference-image',type=Path,action='append',default=[],help='Analyze local reference pixels as advisory layer candidates')
    p.add_argument('--case-id')
    p.add_argument('--no-search',action='store_true')
    p.add_argument('--no-preferences',action='store_true')
    palette.add_arguments(p)
    f=cmds.add_parser('feedback',help='Record only explicit visual preferences')
    f.add_argument('--task-only',action='store_true',help='Keep this revision out of cross-task defaults')
    f.add_argument('--task',required=True)
    f.add_argument('--family',required=True)
    f.add_argument('--request',default='')
    f.add_argument('--set',action='append',default=[],metavar='FEATURE=VALUE')
    for name in ('record','candidates','rate'):
        entry=cmds.add_parser(name)
        entry.add_argument('--family',required=True)
        if name=='candidates':
            entry.add_argument('--limit',type=int,default=12)
            continue
        entry.add_argument('--task',required=True)
        if name=='rate':
            entry.add_argument('--candidate',required=True)
            entry.add_argument('--rating',choices=color_history.RATINGS,required=True)
        else:
            entry.add_argument('--decision',type=Path)
            entry.add_argument('--artifact',type=Path,required=True)
            entry.add_argument('--comparison',action='store_true')
    r=cmds.add_parser('review',help='Measure the current PNG and request revision advice, never issue CP4')
    r.add_argument('--family',required=True)
    r.add_argument('--artifact',type=Path,required=True)
    r.add_argument('--inspection',type=Path)
    r.add_argument('--spec',type=Path)
    r.add_argument('--size',nargs=2,type=float,metavar=('WIDTH_MM','HEIGHT_MM'))
    r.add_argument('--issue',action='append',default=[])
    r.add_argument('--request',default='')
    d=cmds.add_parser('draw',help='Run a supported original analysis and render to a fresh directory')
    d.add_argument('--case',required=True,choices=('boxplot','heatmap','dense-heatmap','bubble','volcano','synteny','phylogeny'))
    d.add_argument('--output',required=True,type=Path)
    d.add_argument('--input',type=Path)
    d.add_argument('--unit')
    d.add_argument('--value-unit')
    d.add_argument('--task')
    d.add_argument('--welch',action='store_true',help='Confirmed independent design and Welch comparison')
    args=parser.parse_args()
    try:
        if args.action=='train':
            from train_biofigure import run
            print(json.dumps(run(args.gallery,args.output,args.cycle),ensure_ascii=False,indent=2))
            return
        if args.action=='overlay':
            from tree_layers import run
            print(json.dumps(run(args.input,args.output,args.layout,args.scale,args.task,args.palette_id),ensure_ascii=False,indent=2))
            return
        if args.action=='compose':
            from compose_plate import compose
            print(json.dumps(compose(args.input,args.output,args.photos,args.task,args.palette_id,args.colors),ensure_ascii=False,indent=2))
            return
        if args.action=='colors':
            result=consult(args)
            print(json.dumps(result,ensure_ascii=False,indent=2,allow_nan=False) if args.json else result['reply'])
            return
        result = {'plan':plan,'feedback':learn,'draw':draw,'review':review}.get(args.action,history)(args)
        print(json.dumps(result,ensure_ascii=False,allow_nan=False,indent=2))
    except (ValueError, OSError, ImportError, sqlite3.Error, yaml.YAMLError) as exc:
        parser.error(str(exc))


if __name__=='__main__':
    main()
