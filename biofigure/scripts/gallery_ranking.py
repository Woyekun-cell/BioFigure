"""Rank actual gallery designs. Only explicit graph words can establish geometry.
Metadata about the experiment helps distinguish designs but cannot create marks.
"""
from __future__ import annotations
from functools import lru_cache
from collections import Counter
import json
import math
from pathlib import Path
import re
import unicodedata

from figure_reference_search import (_tags, _tokens, TYPE_ALIASES, DOMAIN_ALIASES,
                                     SPECIES_ALIASES)

WEIGHTS = Path(__file__).resolve().parents[1] / "atlas/gallery-ranking.json"

# Chart names are bilingual. Keep these extensions local to gallery discovery:
# the method index also ingests code and package names, which aren't figure labels.
MARKS = {
    'tree': r'(?:^|[，, ])树(?=做成|画成|排成|要画成|跟|旁边|右边)|(?:环形|矩形|直角|放射状)树|系统进化|物种树|系统树|进化树|演化树|发育树|系统发育|谱系树|phylogen\w*|species trees?|evolutionary trees?|time[- ]?trees?',
    'dendrogram': r'聚类树|树状图|dendrograms?|clustering tree',
    'heatmap': r'相关矩阵|热力图|热矩阵|heat[- ]?maps?',
    'pie': r'饼(?:状|形)?(?:图|状|环|块|节点)|扇形比例|甜甜圈|(?<![a-z])(?:pies?|donuts?|doughnuts?)(?![a-z])',
    'bar': r'柱图|柱轨|条图|柱子|组成条|堆[叠积][条柱]|分组柱|环形柱|横条|条形|棒图|(?<![a-z])bars?(?![a-z])|barplots?',
    'violin':r'\bviolins?\b',
    'bubble': r'dot matrix|泡泡(?:糖)?图|大小点|比例点|丰度点|点环|气泡|bubbles?|size[- ]coded dots?|abundance dots?',
    'dotplot':r'(?<![散断箱节锚位终起])点图|点状图|(?<![a-z])dot[- ]?plots?(?![a-z])',
    'scatter': r'原始点|观测点|抖动点|点云|scatter\w*|raw (?:data )?(?:points|dots)|individual (?:observations|points)|jitter\w*',
    'boxplot':r'箱须|盒须|box[- ]?plots?', 'ridge':r'山峦|山脊|ridgelines?|ridge plots?',
    'sankey':r'桑葚图|流带图|冲积图|alluvial|sankey', 'upset':r'up[- ]?set(?![a-z])|交集矩阵',
    'forest':r'森林图?|forest plot|(?<![a-z])forest(?![a-z])',
    'brain-section':r'脑(?:组织|区)?切片|brain (?:tissue )?(?:sections?|slices?)',
    'map':r'地图|地理分布|地理定位|世界分布|(?<![a-z])(?:world|locator|geographic(?:al)?|regional) maps?',
    'lollipop':r'棒棒糖|棒糖图|lollipops?', 'manhattan':r'曼哈顿|manhattan',
    'circos':r'circos', 'radar':r'雷达图?|蜘蛛网图|radar|spider chart',
    'circlink':r'和弦图|chord diagrams?', 'network':r'关系网|互作网|networks?',
    'calibration':r'校准(?:曲线|图)|概率校准|calibration (?:curve|plot)|reliability diagram',
    'nmds':r'(?<![a-z])nmds(?![a-z])|非度量多维尺度|non[- ]?metric multidimensional scaling',
    'sunburst':r'旭日|sunburst', 'synteny':r'同线性|synten\w*|collinearity',
    'histogram':r'直方图|histograms?', 'density':r'密度图|边[缘际]密度|density',
    'beeswarm':r'蜂群|bee[- ]?swarm', 'ternary':r'三角坐标|三元|ternary',
    'trajectory':r'轨迹|trajector(?:y|ies)|拟时序|pseudotime',
    'curve':r'折线|曲线|line plots?|line charts?|curves?',
    'survival':r'kaplan[-– ]meier|生存曲线', 'roc':r'受试者工作|receiver operating characteristic|(?<![a-z])roc(?![a-z])',
    'oncoprint':r'突变谱|突变景观|瀑布突变|oncoprint',
    'transcript':r'剪接(?:覆盖|连接|弧线|轨道)|sashimi|splice (?:coverage|junctions?)|转录本结构|转录本异构|异构体|剪接图|isoforms?|transcript (?:structure|models?)',
    'gsea':r'富集曲线|gsea|running enrichment',
    'abstract':r'图形摘要|图文摘要|机制模式图|graphical abstract',
}
# Distinguish layouts of the same mark and the scientific purpose.
DETAILS = {
    'circular':r'(?:画成|围成|排成|做成)(?:一圈|圆的|圆圈)|环图|环形|圈图|环状|圆环|圆形|径向|放射[状形]|环绕|外圈|极坐标|圆周|radial|circular|polar|circos|concentric',
    'rectangular':r'矩形|直角|长方形|rectangular',
    'multi-track':r'多(?:层|圈|环|轨|道)|(?:双|[两二三四五六七八九十\d])(?:环|道)|环带|multi[- ]?(?:track|layer|ring)',
    'track':r'轨道|外轨|外圈|外环|多轨|tracks?', 'annotated':r'注释|色带|分组色条|色条|annotat\w*|colou?r strips?',
    'clustered':r'聚类|树状图|hierarchical|cluster(?:ed|ing)|dendrogram',
    'within-group':r'组内|分组内|within[- ]group', 'bidirectional':r'(?:两个|两种|正反|横纵)(?:轴|方向)|横竖方向|行列(?:都|同时|分别)(?:做)?聚类|向上.{0,4}向下|横纵两个方向|双向|行列聚类|行和列|双侧|双边|both axes|two[- ]way|bidirectional|row and column',
    'grouped':r'不同组|分组|按组|组间|(?:两|多)个组|grouped|by group|two[- ]group|双组|两组|多组(?!学)|cohort split|group comparison', 'stacked':r'堆[积叠]|叠堆|stack(?:ed|ing)',
    'faceted':r'分面|小多图|分栏|(?:分|拆)(?:成|开|为)(?:几个|多个)?(?:小图|面板)|每组一(?:个|张)(?:图|面板)|facets?|faceted|small multiples',
    'horizontal':r'横向(?!比较|对照)|水平|横排|横着|横条|横版|horizontal', 'paired':r'配对|成对|重复测量|同一.{0,5}(前后|连)|paired|repeated measures',
    'half':r'半小提琴|半环|半圆|半边|half[- ]|semi[- ]?circular',
    'split-triangle':r'上下三角|上.{0,15}下半边|split[- ]triangle|above.{0,25}below (?:the )?diagonal',
    'errorbar':r'误差[线棒条]|标准误|error[- ]?bars?', 'interval':r'置信区间|可信区间|confidence interval|95% ?ci',
    'broken':r'轴(?:中间|在中间)?(?:断开|截断)|断轴|截断轴|断开坐标|broken|axis break', 'trends':r'行趋势|row[- ](?:trend|profile)',
    'binary':r'(?<![\d./])0\s*[/和与]\s*1(?![\d./])|基因(?:在不在|有没有)|二[值元]矩阵|二值|存在.{0,2}缺失|有无|presence.{0,6}absence|binary',
    'module':r'模块|modules?', 'block':r'为块|分块|分区|分段|split|blocked',
    'marginal':r'边缘|边际|边上|marginal|margin[s ]', 'zoom':r'放大|详图|局部|细节|zoom|detail|inset|close[- ]up',
    'categorical':r'分类(?:着色|上色|颜色)|离散色|categorical (?:colou?r|palett)',
    'gradient':r'梯度|渐变|连续色|连续值|gradient|continuous',
    'outline':r'圈出|圈起来|框出|轮廓|边框|描边|勾边|边界线|outlines?|contours?', 'dashed':r'虚线|dashed|dotted',
    'leader':r'引线|引导线|leader lines?|callouts?', 'number':r'编号|数字标[注签]|(?:带|用)数字|数字圆|numbered|numeric labels',
    'two-column':r'双[栏列]|(?:两|二|2)栏|(?<![\d十])(?:两|二|2)\s*(?:个)?列|(?<!\d)(?:two|2)[- ]columns?\b',
    'time-series':r'时间序列|(?<!拟)时序|time[- ](?:series|course)',
    'time-color':r'分时着色|(?:时间|采样日|日期).{0,6}(?:颜色|染色|着色|上色)|(?:day|time)[- ]colou?rs?',
    'contrast':r'差异|differential|contrast plot',
    'karyotype':r'核型|karyotyp|karyogram',
    'subgroup':r'亚组|sub[- ]?groups?',
    'cox':r'(?<![a-z0-9])cox(?![a-z0-9]|-?[0-9])', 'hazard-ratio':r'风险比|危险比|(?<![a-z])hr(?![a-z])|hazard[- ]ratios?',
    'blend':r'两种颜色混合|两个基因|混色|双色|双变量|双基因|二[维元]色|blend|bivariate|two genes?|dual[- ]gene',
    'fit':r'拟合|回归线|回归|fitted|regression|linear fit', 'mirror':r'镜像|镜面|上下对称|mirror',
    '3d':r'三维|3d', 'links':r'连线|曲线连接|连起来|connecting|connected|linked',
    'aligned':r'same row|对齐|共用|共享|同排|同行|同坐标|同一.{0,5}序|aligned|shared|matched',
    'bipartite':r'二部|二分|两部|bipartite', 'layered':r'分层|层级|层次|hierarch\w*|layered',
    'contour':r'等高线|contour', 'marker':r'标记基因|marker genes?',
    'junction':r'剪接弧|连接弧|弧线连接|junction arcs?|sashimi', 'ribbon':r'置信带|阴影带|误差带|ribbon|(?:confidence|uncertainty|error) bands?', 'nested':r'嵌套|nested',
}
TOPICS = {
    'genome':r'染色体|染色质|基因组|基因座|chromosom\w*|genom\w*|chromatin',
    'abundance':r'丰度|abundance', 'protein':r'蛋白|protein', 'species':r'物种|类群|taxa|species',
    'composition':r'组成|构成|占比|composition|proportions?', 'communication':r'通讯|通信|配体|受体|ligand|receptor|communication',
    'dating':r'化石|校准点|分化时间|时间树|定年|fossil|dated|time tree',
    'clone':r'克隆|clonal|clone',
    'haplotype':r'单倍[型体]|haplotypes?', 'ancestry':r'祖源|祖先成分|admixture|ancestry',
    'time':r'时序|时间|阶段|时程|纵向|time[- ]?(?:series|course)|temporal|longitudinal|stages?',
    'spatial':r'空间|spatial', 'mutation':r'突变|mutations?', 'copynumber':r'拷贝数|copy number|cnv',
    'contact':r'hi[- ]?c\b|接触|互作|contacts?|interaction', 'splice':r'剪接|splicing|splice',
    'gene-set':r'基因集|gene[- ]sets?', 'metabolite':r'代谢物|代谢产物|metabolites?',
    'pathway':r'通路|pathway', 'cooccurrence':r'共现|co[- ]?occurrence',
    'histology':r'切片|组织图|histology', 'gwas':r'gwas|全基因组关联', 'sampling':r'样本|sample',
}
MODIFIERS = {'triangle','upper-triangle','lower-triangle','circular'}
STRONG = {'tree','roc','calibration','nmds','umap','tsne','pcoa','pca','upset','venn','volcano','sankey','chord','manhattan',
          'synteny','survival','forest','oncoprint','transcript','gsea','radar','sunburst','network','map'}
SIMPLE = re.compile(r'简单|简洁|基础|普通|朴素|单层|只要|只画|仅画|单独|只想|conventional|simple|plain|basic|minimal|standalone|only\b',re.I)
RICH = re.compile(r'复杂|组合|丰富|好看|精细|叠加|多[层轨圈]|整合|复合|联合|complex|layered|integrat|composite|overlay',re.I)
# The separator 、 continues a list. A comma or an explicit positive verb ends it.
NEG = re.compile(r'(?:不是|不画|不要|去掉|排除|不含|不需要|不带|不用|不加|不想(?:加|用|要)?|(?<!有)无(?:需)?|(?<![类分别性组])别(?:加|画|带|用|(?=编号|标号|标数字|分面|环形|圆环|配对))|\b(?:without|exclude|avoid|leave out|no|not)\b)\s*([^，,。.；;+！!?]{1,80}?)(?=$|[，,。.；;+！!?]|但是|改为|改成|只要|保留|而要|而是|我要|换成|改用|\bbut\b)',re.I)

def _patterns(d):
    return {k:re.compile(v) for k,v in d.items()}

P_MARKS,P_DETAILS,P_TOPICS=map(_patterns,(MARKS,DETAILS,TOPICS))

def normalize(s):
    return ' '.join(unicodedata.normalize('NFKC',s).lower().split())

def parts(text,patterns):
    return {k for k,pat in patterns.items() if pat.search(text)}

# Bind a number to its unit. Counts of genes, samples and ranks like 第三层
# must not constrain the number of tracks in a figure.
_COUNT_WORDS = ('one','two','three','four','five','six','seven','eight','nine','ten')
_COUNTS = {alias:word for i,word in enumerate(_COUNT_WORDS,1)
           for alias in (str(i),'一二三四五六七八九十'[i-1],word)}
_COUNTS.update({'两':'two','双':'two'})
COUNTS = frozenset(_COUNT_WORDS)
_LAYER_COUNT = re.compile(
    r'(?<![第十百一二三四五六七八九\d.])([一二两双三四五六七八九十]|10|[1-9])\s*'
    r'(?:条|个|道)?(?:注释|数据|同心)?(?:层(?!级)|圈|轨)'
    r'|(?<![a-z\d.])(one|two|three|four|five|six|seven|eight|nine|ten|10|[1-9])'
    r'[- ](?:annotation[- ]|heatmap[- ]|concentric[- ])?(?:rings?|tracks?|layers?)\b')


@lru_cache(maxsize=4096)
def concepts(text):
    s=normalize(text)
    if 'error bar' in s or 'error-bar' in s:
        s0=re.sub(r'error[- ]?bars?', ' ', s)
    else:
        s0=s
    tags=_tags(s0, TYPE_ALIASES) | parts(s0,P_MARKS)
    if 'brain-section' in tags:
        tags.discard('map')
    if 'roc' in tags or 'calibration' in tags:
        tags.discard('curve')
    if ('相关' in s or 'correlation' in s) and ('矩阵' in s or 'matrix' in s):
        tags.add('heatmap')
    if 'circlink' in tags:
        tags.add('chord')
    tags.difference_update({'circlink','circos'})
    if 'curve' in tags and 'survival' in tags:
        tags.discard('curve')
    if 'beeswarm' in tags and ('violin' in tags or 'boxplot' in tags):
        tags.add('scatter')
    if 'sankey' in tags and re.search(r'堆[积叠]|stacked|alluvial composition',s):
        tags.add('bar')
    facets=parts(s,P_DETAILS) | (tags & MODIFIERS)
    if 'cox' in facets and 'forest' in tags:
        facets.add('fit')
    for count in _LAYER_COUNT.finditer(s):
        if count[0]=='一圈' and s[:count.start()].endswith(('围成','排成','画成','做成')):
            continue
        word = _COUNTS[count[1] or count[2]]
        facets.add(word)
        if word != 'one':
            facets.add('multi-track')
    # A difference is inherent to volcano plots. It says nothing about
    # the number of contrasts, and must not force the multi-group variant.
    if 'volcano' in tags:
        facets.discard('contrast')
    if 'split-triangle' in facets:
        facets.update({'upper-triangle','lower-triangle','triangle'})
    if 'umap' in tags and not tags & {'heatmap','dendrogram'}:
        facets.discard('clustered')
    return frozenset(tags-MODIFIERS),frozenset(facets)

def _clauses(query):
    text = normalize(query)
    # A negated decoration can precede the target ("无编号的 UMAP").
    text = re.sub(r'((?:不要|不加|不带|无|不用)(?:编号|虚线|外圈|外环|引线|误差线|注释|连线))'
                  r'(?:的\s*|\s+)(?=umap|pca|热图|散点|柱|小提琴|箱线|树)', r'\1,', text)
    text = re.sub(r'、(?=要|加上|保留|只画|只用|改成)', ',', text)
    # A request to enrich a plain design still specifies the base mark.
    text = re.sub(r'(?:不要|不是|不想要)(?:普通|简单|基础|单纯)(?:的)?([^,。;]{1,12})(?=,(?!只要|改成|换成|改用|只画|而是)[^。;]*(?:加|还要|叠加|聚类|要[^,。;]{1,8}的那种))',
                  r'复杂的\1', text)
    text = re.sub(r'(^|[,。;])([^,。;]{1,18}?)(?:就)?(?:不要了|不用了|不需要了)(?=$|[,。;])',
                  r'\1不要\2', text)
    # Carry English negation over a comma only for a known list item.
    return re.sub(r"(\b(?:without|exclude|avoid|leave out|no|not)\b[^.;!?\n]*)",
                  lambda m: re.sub(r",\s*(?=(?:and |or )?(?:dots?|links?|circle|side|expression|"
                                   r"tracks?|facets?|arrows?|marginal|extra|boxes|row|legend|labels?)\b)",
                                   " ", m[0]),
                  text)


def positive_text(query):
    return NEG.sub(" ",_clauses(query)).strip()

def bilingual(v):
    if isinstance(v,dict):
        return ' '.join(str(x) for x in v.values() if isinstance(x,str))
    if isinstance(v,list):
        return ' '.join(x for x in v if isinstance(x,str) and len(x)<=60 and '/' not in x)
    return str(v or '')

@lru_cache(maxsize=2048)
def _summary(title,intro,keywords):
    name=normalize(title)
    evidence=normalize(' '.join((name,intro,keywords)))
    marks,details=concepts(name)
    if 'triangle' in details and not details & {'upper-triangle','lower-triangle'}:
        # A generically titled triangle needs explicit orientation evidence.
        directions = {k for k,term in [('upper-triangle','上三角'),('lower-triangle','下三角')]
                      if re.search(r'(^|[。；，,; ])'+term+r'(?:显示|展示|表示|呈现)',intro)}
        if len(directions)==1:
            details = details | directions
    topics=parts(evidence,P_TOPICS) | _tags(evidence,DOMAIN_ALIASES)
    if 'bubble' in marks and topics & {'expression','enrichment'}:
        marks=marks | {'dotplot'}
    return dict(marks=marks,details=details,topics=topics,title=_tokens(name),body=_tokens(evidence),
                name=name,intro=normalize(intro))

def describe(row):
    title=bilingual(row.get('chart') or row.get('title'))
    if row.get('category')=='graphical-abstracts' or (row.get('personal') and '图形摘要' in str(row.get('keywords'))):
        title+=' 图形摘要'
    return _summary(title,
                    bilingual(row.get('intro')),bilingual(row.get('keywords'))+' '+bilingual(row.get('tags')))

def intent(text):
    clauses=_clauses(text)
    query=NEG.sub(" ",clauses).strip()
    marks,details=concepts(query)
    if 'heatmap' in marks and re.search(r'相关|correlation',query):
        for key, pattern in [('upper-triangle',r'上半部分|upper half'), ('lower-triangle',r'下半部分|lower half')]:
            if re.search(pattern,query):
                details = details | {key,'triangle'}
    if re.search(r'(?:effect (?:size|estimate)|效应[量值]).{0,50}(?:interval|区间)',query):
        marks = marks | {'forest'}
    if re.search(r'homologous genes|同源基因',query) and re.search(r'linear sequences|线性序列|共线',query):
        marks = marks | {'synteny'}
    if re.search(r'(?:曲线|curve).{0,8}(?:残差|residual)',query) and 'scatter' in marks:
        marks = marks - {'curve'}
    denied=set()
    for clause in NEG.findall(clauses):
        m,d=concepts(clause)
        if re.search(r'\bmaps?\b',clause):
            m = m | {'map'}
        if re.search(r'\bcircle\b',clause):
            d = d | {'circular'}
        # Excluding a track count does not prohibit every annotated plot.
        if d & COUNTS:
            denied.update(d - {'multi-track','track','annotated','circular'})
        else:
            denied.update(m|d)
    simple=bool(SIMPLE.search(query)) or bool(re.search(r'单模型|单一模型|single (?:roc|model)|one classifier',query))
    # In Chinese 表达 can mean "encode", as in colour encoding time.
    topic_text = re.sub(r'表达(?=组成|比例|采样|时间|日期|分组|类别|数值|大小|方向)', ' ', query)
    if 'tree' in marks and 'binary' in details and re.search(r'基因|gene',query):
        marks = marks | {'heatmap'}
    topics=parts(topic_text,P_TOPICS) | _tags(topic_text,DOMAIN_ALIASES)
    tokens=_tokens(query)
    return dict(text=query,marks=marks,details=details,topics=topics,tokens=tokens,
                excluded=denied-(marks|details),simple=simple,rich=not simple and bool(RICH.search(query)),
                species={en for zh,en in SPECIES_ALIASES.items() if zh in query})

def _overlap(q,field,idf,total):
    if not q: return 0.
    return sum(idf.get(k,1) for k in sorted(q & field)) / total

def idf(items):
    return _idf(tuple(frozenset(item['body']) for item in items))


@lru_cache(maxsize=2)
def _idf(items):
    # Reuse only for the same visible card texts, including any edits and duplicates.
    counts=Counter(t for tokens in items for t in tokens)
    return {k:1+math.log((1+len(items))/(1+n)) for k,n in counts.items()}

def features(q,item,freq,total=None):
    if total is None:
        total=sum(freq.get(k,1) for k in sorted(q['tokens']))
    marks,details=item['marks'],item['details']
    mt=q['marks'] & marks
    dt=q['details'] & details
    # Only requested details not already in the title can gain context credit.
    context=sum(bool(P_DETAILS[key].search(item['intro']))
                for key in q['details']-details if key in P_DETAILS)
    extra=marks-q['marks']-{'dotplot'}
    # Count complementary design elements, not the number of chart-name synonyms.
    complexity=min(1.,(len(extra)+.45*len(details-q['details']))/3)
    return {
        'geometry':len(mt)/max(1,len(q['marks'])),
        'detail':len(dt)/max(1,len(q['details'])),
        'context':context/max(1,len(q['details'])),
        'topic':len(q['topics'] & item['topics'])/max(1,len(q['topics'])),
        'title':_overlap(q['tokens'],item['title'],freq,total),
        'body':_overlap(q['tokens'],item['body'],freq,total),
        'rich':complexity*q['rich'], 'simple':(1-complexity)*q['simple'],
        'exclusions':-min(1,len(q['excluded'] & (marks|details))),
    }

def train(site, examples, destination):
    """Fit a shared pairwise logistic ranker. No chart ID, order, date or votes as features."""
    rows=json.loads((Path(site)/'gallery.json').read_bytes())['figures']
    cards={r['id']:describe(r) for r in rows}
    freq=idf(cards.values())
    targets=json.loads(examples.read_bytes())
    diffs=[]
    for sample in targets:
        q=intent(sample['query'])
        assert not set(sample['positive']) & set(sample['negative'])
        for pos in sample['positive']:
            a=features(q,cards[pos],freq)
            for neg in sample['negative']:
                b=features(q,cards[neg],freq)
                diffs.append({k:a[k]-b[k] for k in a})
    weights=dict.fromkeys(diffs[0],0.)
    log=[]
    for epoch in range(401):
        losses=0.; wins=0
        gradient=dict.fromkeys(weights,0.)
        for diff in diffs:
            margin=sum(diff[k]*weights[k] for k in weights)
            losses+=math.log1p(math.exp(-margin))
            wins+=margin>0
            prob=1/(1+math.exp(margin))
            for k in weights:
                gradient[k]+=diff[k]*prob
        if epoch in (0,50,100,200,400):
            log.append(dict(epoch=epoch,pair_loss=round(losses/len(diffs),6),correct=wins))
        if epoch<400:
            for k in weights:
                weights[k]=max(0.,weights[k]*.996 + gradient[k]/len(diffs))
    from hashlib import sha256
    report=dict(schema=1,algorithm="nonnegative pairwise logistic, batch GD, L2 0.004",
        annotation="AI judgements on bilingual chart labels and descriptions. Training diagnostics only.",
        examples_sha256=sha256(examples.read_bytes()).hexdigest(),
        gallery_sha256=sha256((Path(site)/'gallery.json').read_bytes()).hexdigest(),
        queries=len(targets),pairs=len(diffs),history=log,weights={k:round(v,7) for k,v in weights.items()})
    destination.write_text(json.dumps(report,indent=2)+'\n')

LABELS={
    'dotplot':'点图','tree':'系统树','heatmap':'热图','bar':'柱图','pie':'饼图','scatter':'散点','bubble':'气泡',
    'violin':'小提琴','boxplot':'箱线','ridge':'山脊图','dendrogram':'聚类树','network':'网络',
    'circular':'环形','grouped':'分组','stacked':'堆叠','annotated':'注释','faceted':'分面',
    'errorbar':'误差线','horizontal':'横向','paired':'配对','within-group':'组内聚类','clustered':'聚类',
    'multi-track':'多层轨道','track':'轨道','binary':'二值','blend':'混色','gradient':'渐变','marginal':'边际分布',
    'outline':'轮廓','density':'密度','upper-triangle':'上三角','lower-triangle':'下三角','triangle':'三角',
    'zoom':'局部放大','trajectory':'轨迹','upset':'UpSet','forest':'森林图','aligned':'对齐','fit':'拟合',
    'module':'模块','links':'连线','interval':'区间','half':'半幅','bidirectional':'双向','block':'分块',
    'time-series':'时序','karyotype':'核型','two-column':'双列','time-color':'按时间着色','contrast':'差异','subgroup':'亚组','hazard-ratio':'风险比',
    'brain-section':'脑切片','categorical':'分类着色','junction':'剪接弧线','transcript':'转录本结构',
    'expression':'表达','correlation':'相关','enrichment':'富集','protein':'蛋白','species':'物种',
    'genome':'基因组','composition':'组成','haplotype':'单倍型','communication':'细胞通讯','time':'时间',
    'sankey':'桑基图','chord':'弦图','rectangular':'矩形','synteny':'共线性','manhattan':'曼哈顿图',
    'split-triangle':'上下三角对照','broken':'断轴','dashed':'虚线','leader':'引线','number':'数字标注',
    **dict(zip(_COUNT_WORDS,(n+'层' for n in '一两三四五六七八九十'))),
    'pathway':'通路','gene-set':'基因集','metabolite':'代谢物','curve':'曲线','calibration':'校准曲线',
    'abstract':'图形摘要','map':'地图','abundance':'丰度','survival':'生存','volcano':'火山图','beeswarm':'蜂群图',
}

def labels(keys):
    return '、'.join(LABELS.get(k,k.upper()) for k in sorted(keys))

def _load():
    try:
        return json.loads(WEIGHTS.read_bytes())['weights']
    except FileNotFoundError:
        return dict(geometry=4.,detail=3.,topic=2.,body=1.,title=2.,simple=2.,rich=1.)

class SearchIndex:
    """Precompute the query-independent part of a particular visible catalogue."""
    def __init__(self, cards, rows):
        self.cards=cards
        self.items={c['method_id']:describe(rows[c['method_id']]) for c in cards}
        self.freq=idf(self.items.values())
        self.weights=_load()
        self.all=set(self.items)
        self.by_id={c['method_id']:c for c in cards}
        self.marks, self.details, self.topics = {}, {}, {}
        for ident,item in self.items.items():
            for name, index in (('marks',self.marks), ('details',self.details), ('topics',self.topics)):
                for key in item[name]:
                    index.setdefault(key,set()).add(ident)

    @staticmethod
    def _any(index,keys):
        return set().union(*(index[k] for k in keys if k in index))

    def candidates(self,q,sample_matrix,matrix_input):
        # Apply mandatory geometry and subject gates before computing scores.
        marks,details,topics=q['marks'],q['details'],q['topics']
        counts=details & COUNTS
        any_of=self._any
        ids=any_of(self.marks,marks & STRONG or marks) if marks else self.all.copy()
        for tag in details & {'upper-triangle','lower-triangle','circular'}:
            ids.intersection_update(self.details.get(tag,()))
        if counts:
            ids -= any_of(self.details,COUNTS-counts) - any_of(self.details,counts)
        if q['excluded']:
            ids -= any_of(self.marks,q['excluded']) | any_of(self.details,q['excluded'])
        if q['species']:
            ids={i for i in ids if q['species'] & self.items[i]['body']}
        if not marks:
            # A lone generic Chinese bigram in prose is not a candidate.
            matches=any_of(self.details,details) | any_of(self.topics,topics)
            tokens=q['tokens']
            for i in ids-matches:
                item=self.items[i]
                if any(len(t)>=3 or t in item['title'] and len(tokens)<=2 for t in tokens & item['body']):
                    matches.add(i)
            ids &= matches
        complete=ids.copy()
        for mark in marks:
            complete.intersection_update(self.marks.get(mark,()))
        if q['simple'] or (marks=={'bar','sankey'} and 'stacked' in details):
            ids=complete.copy()
        layout=set()
        specific=topics & {'expression','correlation','enrichment'}
        if specific and not sample_matrix:
            layout=ids-any_of(self.topics,specific)
            if not matrix_input:
                if marks=={'volcano'} and specific=={'expression'}:
                    ids -= layout & any_of(self.topics,{'enrichment','correlation'})
                else:
                    ids -= layout
        scope=topics & {'genome','communication','haplotype','ancestry','copynumber','clone','cooccurrence','dating','gene-set'}
        if scope:
            relevant=any_of(self.topics,scope)
            if ids & relevant & complete:
                ids &= relevant
        ids = (ids-layout or ids) if layout else ids
        ids = ids & complete or ids
        if 'transcript' in marks and 'junction' in details:
            # A splice junction arc is more specific than a generic track.
            ids = ids.intersection(self.details.get('junction',())) or ids
        if details and not sample_matrix:
            exact=ids.copy()
            for key in details:
                exact.intersection_update(self.details.get(key,()))
            ids=exact or ids
        if counts:
            confirmed=ids.copy()
            for key in counts:
                confirmed.intersection_update(self.details.get(key,()))
            ids=confirmed or ids
        return ids,layout


def rank(cards,rows,query,*,starred,sample_matrix=False,temporal=(),matrix_input=False,index=None,parsed=None):
    q=parsed or intent(query)
    literal=normalize(query)
    index=index or SearchIndex(cards,rows)
    items,freq,weights=index.items,index.freq,index.weights
    wanted=q['marks']
    total=sum(freq.get(k,1) for k in sorted(q['tokens']))
    counts=q['details'] & COUNTS
    ranked=[]
    main={'tree':'tree','bar':'bars','heatmap':'heatmap','boxplot':'distribution','violin':'distribution',
          'ridge':'distribution','scatter':'scatter','umap':'scatter','network':'network','sankey':'flow',
          'upset':'sets','map':'maps','manhattan':'genome','synteny':'genome','volcano':'difference'}
    candidates,layout=index.candidates(q,sample_matrix,matrix_input)
    for ident in candidates:
        c=index.by_id[ident]
        item=items[ident]
        m,dt,topics=item['marks'],item['details'],item['topics']
        layout_only=ident in layout
        row=rows[ident]
        f=features(q,item,freq,total)
        score=sum(f[k]*v for k,v in weights.items())
        matched=(wanted & m)|(q['details'] & dt)
        missing=wanted-m
        extra=(m-wanted-{'dotplot'}) | (dt-q['details'])
        # For open briefs, prefer another useful layer among compatible designs.
        # Geometry and data gates above cannot be overruled by complexity or stars.
        if not q['simple']:
            score+=min(3,len(m-{'dotplot'})+.35*len(dt))*(.40 if q['rich'] else .17)
        else:
            score-=.6*min(4,len(extra))
        if q['details']:
            score+=2.0*f['detail']
        if len(wanted)==1 and main.get(next(iter(wanted)))==row.get('category'):
            score+=.85
        if q['simple'] and wanted and not extra:
            score+=1.
        if q['simple'] and not q['topics']:
            score-=.22*min(4,len(topics))
        score+=.65*(ident in starred)
        resources=row.get('resources') or {}
        paired=bool(resources.get('code') and (resources.get('data') or row.get('data_in_code')))
        score+=.18*paired
        if re.search(r'复现|复用|脚本|代码|reproduc|reuse|code',q['text']):
            score+=.75*paired
        if sample_matrix:
            score+=3*('within-group' in dt)+2*('annotated' in dt)+('clustered' in dt)-2*('module' in dt)
            score+=2*bool(re.search(r'样本.*注释|sample.*annotat|column.*annotat',item['name']))
        if ident in temporal: score+=10
        reasons=[]
        if counts - dt:
            reasons.append('图名未确认'+labels(counts-dt)+'，需核对轨道数')
        if matched:reasons.append('命中'+labels(matched))
        if q['topics'] & topics:reasons.append('涉及'+labels(q['topics'] & topics))
        if missing:reasons.append('仅作分层参考，未确认'+labels(missing))
        if layout_only:reasons.append('仅作布局参考')
        if not missing and not q['simple'] and extra:
            reasons.append('另有'+labels(sorted(extra)[:3]))
        if not matched and not q['topics'] & topics:
            reasons.insert(0,'仅有文字线索，需核实原图')
        if 'metabolite' in q['topics']-topics:
            reasons.append('代谢物映射待核')
        tags=set(m|dt)
        record=dict(c,score=round(score,5),type_tags=sorted(tags),matched=sorted(matched),
                    missing=sorted(missing),layout_only=layout_only,selection_note='，'.join(reasons),
                    source_topics=sorted(topics & q['topics']),paired_listing=paired)
        ranked.append(record)
    ranked.sort(key=lambda c:(len(c['missing']),-c['score'],bool(rows[c['method_id']].get('simulated')),c['method_id']))
    if q['simple'] and ranked:
        complexity={c['method_id']:len(set(c['type_tags'])-wanted-q['details']) for c in ranked}
        smallest=min(complexity.values())
        ranked=[c for c in ranked if complexity[c['method_id']]<=smallest+1]
    # Direct title lookups take precedence among compatible results only.
    # Stable ordering preserves relevance and personal preferences for ties.
    def exact_title(candidate):
        row=rows[candidate['method_id']]
        title=row.get('chart') or row.get('title')
        names=title.values() if isinstance(title,dict) else (title,)
        return any(isinstance(name,str) and normalize(name)==literal for name in names)
    ranked.sort(key=exact_title,reverse=True)
    return ranked

if __name__=='__main__':
    import argparse
    cli=argparse.ArgumentParser(description='Refit the shared gallery ranker on curated same-family comparisons')
    cli.add_argument('site',type=Path)
    cli.add_argument('--pairs',type=Path,default=WEIGHTS.parents[1]/'benchmark/gallery-ranking/pairs.json')
    cli.add_argument('--output',type=Path,default=WEIGHTS)
    args=cli.parse_args()
    train(args.site,args.pairs,args.output)
