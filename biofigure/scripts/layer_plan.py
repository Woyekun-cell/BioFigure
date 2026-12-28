"""Keep the geometry of one scientific panel distinct from page layout."""
import re

TREE_REFS = {
    'tree':'bb43acae0306d108aa0b', 'ring':'2bfe797a3f4b417abd8a',
    'pie':'5d36b2c31c2b2d461838', 'bubble':'c78dd49b68862f8b7dc8',
}
TRACKS = ('tree','pie','gradient','bar','bubble')


def inspect(text, images=()):
    from layer_intent import predict
    # A local exception at the root does not remove pies from all ancestral nodes.
    root_exception=r'(?:根节点|树根|(?<!非)根(?=没|无|不|留空))[^，。；,;]{0,16}?(?:不要|不画|不加|不用|不绘制)(?:画|加)?饼(?:图)?'
    normalized=re.sub(root_exception,' ',text)
    intent=predict(normalized)
    views=[]
    if images:
        from layer_vision import predict as look
        for p in images:
            views.append(dict(source=str(p),**look(p)))
    return dict(intent=intent,images=views,root_pie_excluded=(normalized!=text))


def choose(text, source, family, case, observation):
    """A request to assemble independent axes wins. A shared axis is not an extra panel."""
    from tree_layers import directory,TABLES
    d=observation['intent']
    marks=list(d['layers'])
    denied=set(d.get('excluded',()))
    # Exact mark requests take precedence over a low multilabel score.
    from layer_intent import MARKS
    for mark in MARKS:
        pattern=MARKS[mark] if mark!='gradient' else MARKS[mark]+'|发散色带'
        if mark not in marks and mark not in denied and re.search(pattern,text,re.I):
            if mark=='pie' and observation['root_pie_excluded'] and not re.search(r'(?:内节点|祖先|分支|祖先节点)[^，。；,;]*饼',text):
                continue
            marks.append(mark)
    layouts=re.sub(r'(?:不是|不要|不做|不需要|无需|不用|(?<![分类组性差])别|无|不|no |without )[^，,。；;]{0,24}',' ',text,flags=re.I)
    separate=bool(re.search(r'多面板|[二两三四五六七八\d]联图|左右各|分成.{0,4}图|分开画|拼版|独立坐标|分别画|[左右上下]侧各|'
                            r'\b(?:multi[- ]panel|separate panels|separate plots)\b|'
                            r'(?:面板|分图|图)\s*[Aa].{0,40}(?:面板|分图|图)\s*[Bb]|'
                            r'(?:^|[ ，,])A\s*图?.{1,50}[，,；; ]\s*B\s*图',layouts,re.I))
    observation['separate_panels']=separate
    if case or family=='multipanel' or separate:
        return None
    available=bool(source and source.is_dir() and all((directory(source)/f).is_file() for f in TABLES))
    requested=bool(re.search(r'叠加|叠在|共用.{0,6}轴|叶端|叶序|同一.{0,3}坐标|树上|单面板|overlay|same axis|single panel',layouts,re.I))
    on_tree='tree' in marks
    combo=on_tree and len(set(marks)-{'tree','annotation','ring'})>=1
    direct=bool(source and source.is_dir() and (source/'CG22.tsv').is_file())
    if re.search(r'不要叠加|不叠加|别叠加|只画树|只画(?:物种|系统发育)树|不加任何|no overlay|tree alone',text,re.I):
        return None
    # A single coordinated panel is the user's default for 组合图, even before data arrives.
    compound='组合图' in layouts and not re.search(r'拼成|拼板|拼到|拼在|排成|同页|各画',layouts)
    explicit_one=bool(re.search(r'一[张幅个]\s*A\s*图|同一[张幅个]图|单[个一]面板',layouts,re.I))
    if not (compound or explicit_one or requested) and re.search(r'只画|仅画|单独画|只改|仅修改',layouts):
        return None
    if not (compound or (len(marks)>=2 and explicit_one)
            or (combo and (requested or d['mode']=='overlay'))
            or (on_tree and requested and available)
            or (direct and available and not marks and not re.search('只画|仅画|单图',text))
            or (not on_tree and d['mode']=='overlay' and requested)):
        return None
    base='tree' if on_tree or (available and (direct or compound) and not marks) else 'shared_axes'
    if family and family!='tree' and base=='tree':
        return None
    keys='Node → Parent，Sample → Species' if base=='tree' else '按观测对象和测量尺度核对'
    result=dict(mode='overlay',base=base,panels=1,requested=marks,join=keys,render_authorized=False,
                review=['每个图层明确对应变量，保持共用坐标与单位。','实际检查图例、图元边线和遮挡，模型识别不能代替核对。'])
    suggested=set().union(*(set(v['candidates']) for v in observation['images']))-denied
    result['visual_suggestions']=sorted(suggested-set(marks))
    if not marks:
        result['review'].append('先核对数据和连接键，确定底图与可共用坐标的图层。')
    if base=='tree':
        result['shared_geometry']='同一节点拓扑和枝长，同一叶序的行坐标或极角'
        result['template_layers']=list(TRACKS)
        extra=set(TRACKS)-set(marks)
        restricted=re.search(r'只(?:要|加|叠加|放|保留|显示|含|绘制|画(?!一张|一幅))|仅(?:加|含|叠加|放|保留|显示|画)|\bonly\b',layouts,re.I)
        result['template_compatible']=bool(available and not (denied & set(TRACKS))
            and not set(marks)-set(TRACKS)-{'ring','heatmap','annotation'}
            and not (restricted and extra and combo))
        if source and source.is_dir() and available:
            from tree_layers import load
            tree=load(source)
            result['inputs']=dict(source=tree['source'],sha256=tree['sha256'],screen=tree['screen'],
                                tips=len(tree['tips']),nodes=len(tree['nodes']))
        if not result['template_compatible']:
            result['review'].append('当前专用渲染器需要匹配的拓扑、蛋白分类和受体筛查表。缺层或要求不同时，按实际字段另编映射。')
    return result


def references(layers,directory):
    from gallery_reference_cards import gallery_cards
    rows,missing,size=[],[],0
    for mark,ident in TREE_REFS.items():
        if mark not in ('tree','ring') and mark not in layers:
            continue
        try:
            group=gallery_cards('',limit=1,case_id=ident,directory=directory,preview_only=True)
        except (FileNotFoundError,ValueError):
            group=None
        if group and group['results']:
            size=max(size,group['indexed_records'])
            rows.append(dict(group['results'][0],layer=mark))
        else:
            missing.append(ident)
    return dict(results=rows,missing=missing,indexed_records=size)
