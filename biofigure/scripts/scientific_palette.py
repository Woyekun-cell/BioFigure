"""Scientific names are independent of immutable color IDs and old search aliases."""
import json
import re
from pathlib import Path

SCALES = Path(__file__).resolve().parents[1]/'palettes/scientific-scales.json'

# Each name gives the first three swatches, in data order.
_GROUPS = ('白底分组与注释', '组成与群落比较', '深色与暖色分组', '对照、强调与印刷')
_STYLES = (
    ('蓝·浅绿·橙', '白底分组柱图', '蓝绿区分两组，第三组用橙色'),
    ('粉·浅蓝·浅黄', '分组箱线图', '粉、蓝、黄三组，浅色加深描边'),
    ('灰蓝·灰粉·青绿', '多组实验对照', '低饱和蓝粉绿，避免遮挡散点'),
    ('黄绿·青绿·黄', '展示用分组柱图', '亮色分组，浅黄避免用作细线'),
    ('紫·浅橙·浅蓝', '分类注释带、堆叠柱', '紫橙蓝区分三个类别'),
    ('深蓝·橙红·青绿', '对照组与处理组', '前两组深蓝和橙红，区分冷暖'),
    ('深绿·黄绿·棕', '群落组成堆叠柱', '前两组同属绿色，第三组用棕色'),
    ('深青·米黄·灰绿', '多组组成与注释', '青绿为主，米黄分隔相邻类别'),
    ('金黄·棕·黄绿', '暖色分组柱图', '前两组按明暗区分，第三组用黄绿'),
    ('橙红·橙黄·灰紫', '多组比例堆叠图', '前两组同属暖色，第三组用灰紫'),
    ('青·棕橙·暗红', '跨面板分组对照', '青色配两种暖色，保留分组顺序'),
    ('砖红·米棕·深棕', '土壤与环境分组', '红棕色为主，明暗区分组别'),
    ('酒红·黄橙·灰紫', '重点组与参照组', '深红标重点，其他组降低饱和度'),
    ('深棕·浅棕·棕', '暖色分类注释', '同色相分组，检查相邻色块明暗'),
    ('深绿·金黄·深紫', '白底多组色块', '深绿和深紫之间用金黄分隔'),
    ('靛蓝·橙·青绿', '投影展示、组间对照', '蓝橙区分前两组，适合远看'),
    ('亮青·亮粉·蓝紫', '深底分类图', '深底用亮色，避免白底细线'),
    ('红·深灰·浅灰', '单组突出、其余灰色', '红色只标第一类，其余按灰阶区分'),
    ('深灰·浅灰·中灰', '黑白印刷预检', '全灰阶，建议辅以点形或直接标注'),
    ('深蓝·金黄·紫', '多组分类与色觉预检', '蓝黄紫分组，按成图复核易混色'),
)


def styles():
    return {f'B{i+1:02}':dict(label=name,use=use,brief=brief,collection=_GROUPS[i//5],
                                keywords=name.split('·'))
            for i,(name,use,brief) in enumerate(_STYLES)}


def gradients():
    return json.loads(SCALES.read_bytes())


def scale_by_id(value):
    """Look up exact IDs and registered scheme names without matching longer library IDs."""
    if isinstance(value,str) and value:
        key = value.lower()
        return next((g for g in gradients() if key in (
            g['code'].lower(),'bf-'+g['code'].lower(),g.get('scheme','').lower())),None)


def scale_mentions(request):
    """G codes name scales. Experimental group and gene IDs are not palette choices."""
    from palette_select import NEG, HEX
    known = gradients()
    aliases = {key.lower():p for p in known for key in (p['label'],p['code'],'bf-'+p['code'])}
    schemes = {p['scheme'].lower():p for p in known if p.get('scheme')}
    aliases.update(schemes)
    text = re.sub(HEX,lambda m:' '*len(m[0]),request.lower())
    words = '|'.join([r'(?:bf-)?g\d\d',*map(re.escape,schemes)])
    pattern = r'(?<![a-z0-9_#-])(?:'+words+r')(?![a-z0-9_-])|'+'|'.join(re.escape(p['label']) for p in known)
    # Short hue names on their own may describe unrelated categorical colors.
    short = ('黄橙红','粉紫','紫绿黄','黑紫黄','橙紫','棕青绿')
    aliases.update({k:aliases[f'g{i:02d}'] for i,k in enumerate(short,7)})
    pattern += r'|(?:'+'|'.join(short)+r')(?=色?(?:渐变|色阶|连续色))'
    for m in re.finditer(pattern,text):
        before = text[:m.start()]
        if (re.search(r'(样本|样品|编号为|基因|处理组|组别|分组|sample|group|gene)\s*$',before)
                or re.match(r'\s*(?:=|组|基因|样品|样本)',text[m.end():])):
            continue
        if m[0] not in aliases:
            if text.strip()==m[0] or re.search(r'(?:用|选|色板|色阶|渐变|scale)\s*$',before):
                raise ValueError(f"渐变编号范围为 {known[0]['code']} 到 {known[-1]['code']}")
            continue
        yield aliases[m[0]],bool(re.search(NEG+'$',before)),m.span()


def suggested(request):
    """Recommend scales for distinct measurements. Never infer numerical bounds."""
    named = list(scale_mentions(request))
    excluded = {g['code'] for g,neg,_ in named if neg}
    explicit = [g for g,neg,_ in named if not neg]
    if explicit:
        return explicit
    text = re.sub(r'(?:不要|不用|不画|不做|去掉)[^，。；,、]*','',request.lower())
    keys = set()
    signed = r'标准分数|行标准化|z[ -]?score|\b行?z\b|log2?\s*fc|log2?\s*fold|正负变化|上调和下调|下调和上调'
    correlation = r'相关系数|相关矩阵|相关性热图|\bcorrelation\b'
    baseline = r'(?:相对|偏离|较)基线|基线偏差|deviation from baseline'
    if re.search(r'拷贝.*?净变化|净增减|扩缩差值|拷贝数差值|net copy',text):
        keys.add('G06')
    if re.search(r'扩张|扩增数|扩缩|expansion',text) and 'G06' not in keys:
        keys.add('G03')
    if re.search(r'收缩|收减|扩缩|contraction',text) and 'G06' not in keys:
        keys.add('G04')
    for clause in re.split(r'[，。；,、]|以及|同时',text):
        if re.search(signed,clause):
            keys.add('G05')
            continue
        if re.search(correlation,clause):
            keys.add('G11')
            continue
        if re.search(baseline,clause):
            keys.add('G12')
            continue
        if re.search(r'净变化|差值',clause):
            continue
        for pattern,code in ((r'富集强度|富集倍数|enrichment ratio','G07'),
                             (r'细胞密度|cell density','G08'),
                             (r'拟时序|拟时间|pseudotime','G09'),
                             (r'荧光强度|空间信号|fluorescence','G10')):
            if re.search(pattern,clause):
                keys.add(code)
        if re.search(r'表达量|表达热图|表达矩阵|表达气泡|基因表达|丰度|[ct]pm\b|abundance|expression',clause):
            keys.add('G01')
        if re.search(r'拷贝(数|量)|copy numbers?',clause):
            keys.add('G02')
    return [g for g in gradients() if g['code'] in keys-excluded]


def numeric_kind(request, center=None, palette_id=None):
    """Infer a variable's scale from explicit choices or its meaning, never from bounds."""
    if center is not None:
        return 'diverging'
    selected = scale_by_id(palette_id)
    if selected:
        return selected['kind']
    kinds = {g['kind'] for g in suggested(request)}
    if len(kinds)>1:
        raise ValueError('涉及顺序和发散两类色标，请分别指定变量和范围')
    return next(iter(kinds),'sequential')


def scale_guide(text):
    """A multi-panel suggestion is separate from a numeric palette decision."""
    if re.search(r'(?:不要|不用|不加|取消|去掉|无|不需要)\s*(?:任何|所有)?(?:渐变|连续色阶)',text):
        return []
    choices = suggested(text)
    if not choices and re.search(r'渐变|连续色阶|连续色标|gradient',text,re.I):
        if not re.search(r'(不需要|不用|不要|不加|去掉|无|不想用)\s*(?:渐变|连续色)',text):
            exclusions = {g['code'] for g,neg,_ in scale_mentions(text) if neg}
            choices = [g for g in gradients() if g['code'] not in exclusions]
    return choices


def strip_scales(request):
    """Only for the categorical part of a mixed instruction. Retain label positions."""
    for _,_,(i,j) in reversed(list(scale_mentions(request))):
        request = request[:i]+' '*(j-i)+request[j:]
    return request


def panel_guide(request, comparative=False):
    """Keep directions and grouping stable across panels. This does not set limits."""
    scales = scale_guide(request)
    if comparative and not list(scale_mentions(request)) and not re.search(r'不要|不用|不加|禁用|避免|无渐变',request):
        codes = {g['code'] for g in scales} | {'G01','G02','G03','G04'}
        scales = [g for g in gradients() if g['code'] in codes]
    if not scales:
        return {}
    return dict(gradients=scales,advisory_only=True,
                categories='同一标签跨面板锁色，分类堆叠内部平涂，整柱外缘和图例分别描边。',
                scale='同一变量的单位、范围和方向一致。先核对变换，再标出低值、参照值和高值，缺测单列。',
                contrast='按深浅与面积控制主次。小图元加清晰边线，避免多条无含义的装饰渐变。')


def plate_scales(layout, request):
    """Resolve fields before rendering. Each scale has an explicit data role."""
    by_code = {g['code']:g for g in gradients()}
    slots = ({'expression':'G01','copies':'G02','gain':'G03','loss':'G04'} if layout=='comparative'
             else {'matrix':'G05','effect':'G05','bubble':'G01'})
    mentioned = list(scale_mentions(request))
    chosen = {g['code'] for g,neg,_ in mentioned if not neg}
    avoided = {g['code'] for g,neg,_ in mentioned if neg}
    if layout=='aligned':
        signed = {k for k in chosen if by_code[k]['kind']=='diverging'}
        single = chosen - signed
        if len(signed)>1 or len(single)>1:
            raise ValueError('同一张四联图请分别选择一条发散色阶与一条顺序色阶')
        if signed:
            slots.update(matrix=next(iter(signed)),effect=next(iter(signed)))
        if single:
            slots['bubble'] = next(iter(single))
    elif layout=='comparative':
        assigned = {}
        for g,negative,(i,_) in mentioned:
            if negative or g['kind']!='sequential':
                continue
            code = g['code']
            match = re.search(r'(拷贝(?:数|量)?|表达量?|扩张|收缩|copies|expression|gain|loss)\s*(?:用|选|设为|=|：|:)?\s*$', request[:i], re.I)
            if match:
                word = match[1].lower()
                role = {'拷贝':'copies','表达':'expression','扩张':'gain','收缩':'loss'}.get(word[:2],word)
            else:
                role = next((r for r,c in slots.items() if c==code),'expression')
            if role in ('gain','loss') and code!=slots[role]:
                raise ValueError('扩张与收缩沿用 G03 和 G04，保持方向颜色与图例一致')
            if role in assigned and assigned[role]!=code:
                raise ValueError('请分别写明拷贝数和表达量的色阶，例如「拷贝数用 G08，表达量用 G10」')
            assigned[role] = code
        slots.update(assigned)
    if chosen-set(slots.values()) or avoided & set(slots.values()):
        raise ValueError('指定的色阶与本版各面板的计数或方向不符，需按变量另行匹配')
    return {role:by_code[code] for role,code in slots.items()}
