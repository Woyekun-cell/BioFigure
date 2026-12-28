"""Offline proposal of shared-geometry vs separate views, plus requested mark families.

Two shared hidden layers, softmax layout and independent sigmoid marks. Inputs are
hand-engineered linguistic cues, not image features. Labels use a curated subset of
reviewed bilingual gallery cards and generated commands. No automatic drawing.
"""
import argparse
import csv
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import random
import re

MODEL = Path(__file__).resolve().parents[1]/'atlas/layer-intent.npz'
VERSION = 'layer-intent-v1'
SEED = 62093
MODES = ('overlay','multipanel','single')
# Terms are also used by the synthetic instruction generator, with a separate
# sampled subset of expressions; recognition remains limited to this vocabulary.
MARKS = {
    'tree': r'树|谱系图|\b(?:tree[s]?|phylogen\w*|dendrogram\w*)\b',
    'pie': r'饼(?:状|形|式)?(?:图|块|环|轨)?|甜甜圈|\b(?:pies?|donuts?|doughnuts?)\b',
    'bar': r'柱(?:状|形|图|轨|子|条)|(?:径向|叶端|树尖|树端|堆叠|堆积|横向|环形|根)柱|横条|条形|堆叠条|组成条|\bbars?\b',
    'bubble': r'气泡|泡泡(?:糖)?|大小点|丰度点|\bbubbles?\b',
    'heatmap': r'热图|热力图|色块矩阵|\bheat[ -]?maps?\b',
    'gradient': r'渐变|连续色阶|连续色带|\bgradients?\b',
    'lollipop': r'棒棒糖|棒糖图|\blollipops?\b',
    'line': r'折线|连线|曲线|趋势线|拟合线|\b(?:lines?|curves?)\b',
    'point': r'散点|蜂群|观测点|点阵|抖动点|\b(?:jitter(?:ed)?|points?|scatter(?:plot)?s?)\b',
    'box': r'箱线|箱型|箱须|\bbox[ -]?plots?\b',
    'network': r'网络|\bnetworks?\b',
    'violin': r'小提琴|\bviolins?\b',
    'area': r'面积图|面积轨|\barea (?:chart|plot)s?\b',
    'ring': r'外圈|外环|内圈|同心环|环带|\brings?\b',
    'annotation': r'注释|分类带|证据轨|\bannotations?\b',
}
NAMES = tuple(MARKS)
CUES = (
    r'叠加|叠在|覆在|加在|覆盖|嵌入|内嵌|嵌套|挂在|叠绘|overlay|superimpos|embed|overlaid',
    r'沿着?|紧贴|对齐|共用|共享|同一(?:套|个|张)?(?:坐标|轴|框|底图|叶序|行序)|一个坐标|同轴|same (?:ax|plot|coordinate)|common (?:ax|scale)|aligned|shared',
    r'节点|叶序|树尖|树梢|叶端|树端|分叉|分支|枝干|叶片|树外|树上|树的外|\b(?:tips?|leaves|nodes?|leaf|branches)\b',
    r'外圈|外环|轨|挂|贴|沿|叠|主干|作为底|作底|环绕|围绕|tracks?|around|concentric|attach|onto',
    r'一个面板|同一面板|面板内|一张A图|一幅A图|单面板|一个A图|仅一个坐标|single panel|same panel|within one',
    r'面板|分面|分图|子图|联图|分栏|几幅图|拆开|拼版|排版|组版|\bpanels?\b|facets?|separate|layout',
    r'[二两三四五六七八多\d](?:张|幅|个|联|面板|栏|列)|分开|拆成|各自|分别|独立|multi[ -]?panel|\b(?:two|three|four|separate|independent)\b',
    r'左右各|左栏|右栏|上排|下排|左边|右边|上方|下方|并排|上下排|上下各|beside|column|left|right|grid|side by side',
    r'只(?:需|留|保留|要|画|交|看|做)|单独|单图|简化|单一|仅(?:画|显示|保留)|\b(?:only|alone|single|just|own)\b',
    r'去掉|移除|删除|删掉|取消|不要|别加|不想|不用|不需要|\b(?:omit|remove|without|exclude|leave out|no)\b',
    r'组合图|整合图|整合到|复合图|混合图|联合图|integrated|composite|compound',
    r'[＋+]|加上|叠上|加一|附加|配上|接上|再加|plus|with|add ',
)
NO_MARK = (r'不要(?:加|画|叠加)?|不加|不用|不需要|不想用|不带|不画|不保留|别(?:再)?(?:画|加)|去掉|删掉|移除|取消|'
           r'\b(?:without|remove|omit|no|exclude|leave out)\b')
NO_SPLIT = r'(?:不要|不用|别|不)(?:分成|拼|分面|拆|分开|组版|分图|多面板|分栏)|\b(?:no|without) (?:separate )?panels?'
NO_OVERLAY = r'(?:不要|不|别|不用)叠|(?:no|not|without) (?:overlay|superimpos)'
CODE = re.compile(r'(?<![a-z])([a-h])(?:图|面板|分图|[.、：:]|\s+(?:画|放|是|显示|展示|里面|里|中|上|做|代表|为))',re.I)


def _features(text):
    """Keep positive and explicitly denied mentions separate. Never inspect the target ID."""
    import numpy as np
    text = text.lower().strip()
    no_split = bool(re.search(NO_SPLIT,text))
    no_overlay = bool(re.search(NO_OVERLAY,text))
    cleaned = re.sub(NO_SPLIT+'|'+NO_OVERLAY,' ',text)
    positive, denied = set(),set()
    for clause in re.split('[，。；、,.!?？！;]|改用|而是|但要|只保留|仅画|只画',cleaned):
        for name,pattern in MARKS.items():
            for match in re.finditer(pattern,clause):
                neg = (re.search(NO_MARK,clause[:match.start()]) or
                       re.search(r'(?:都|全)?(?:去掉|删掉|移除|不要)(?:了)?\s*$',clause[match.end():]))
                (denied if neg else positive).add(name)
    active = positive-denied
    x = [int(k in active) for k in NAMES] + [.5*int(k in denied) for k in NAMES]
    x.extend(int(bool(re.search(pattern,cleaned))) for pattern in CUES)
    x.extend([int(len(set(CODE.findall(cleaned)))>=2),int(no_split),int(no_overlay),
              int(len(active)==1),int(len(active)>=2),int(len(active)>=3),
              int('tree' in active and len(active)>1)])
    # A small hashed bilingual lexical context gives synonyms room to generalize.
    tokens = re.findall(r'[a-z]+|[\u4e00-\u9fff]',cleaned)
    words = tokens + [u+v for u,v in zip(tokens,tokens[1:])]
    bag = np.zeros(192,dtype='f')
    for token in set(words):
        bag[int.from_bytes(hashlib.blake2s(token.encode(),digest_size=2).digest(),'little')%len(bag)] = .10
    return np.concatenate((np.asarray(x,dtype='f'),bag)),active,denied


def _forward(x,p):
    import numpy as np
    # Accelerate may set spurious FP flags on small float32 matmuls. Check
    # actual outputs on every pass, including inference and checkpoint scoring.
    with np.errstate(invalid='ignore',over='ignore',divide='ignore'):
        h1 = np.maximum(0,x@p[0]+p[1])
        h2 = np.maximum(0,h1@p[2]+p[3])
        z = h2@p[4]+p[5]
    if not np.isfinite(z).all():
        raise ValueError('non-finite layout scores')
    scores = np.exp(z[:,:3]-np.max(z[:,:3],axis=1,keepdims=True))
    return h1,h2,np.concatenate((scores/scores.sum(axis=1,keepdims=True),
                                1/(1+np.exp(-np.clip(z[:,3:],-50,50)))),axis=1)


@lru_cache(maxsize=2)
def _load(path,stamp,size):
    import numpy as np
    with np.load(path,allow_pickle=False) as data:
        meta = json.loads(str(data['meta']))
        if (meta['version']!=VERSION or meta['layers']!=list(NAMES) or meta['modes']!=list(MODES)):
            raise ValueError('incompatible layer model')
        params = [data[f'p{i}'] for i in range(6)]
        expected = [(len(_features('')[0]),96),(96,),(96,48),(48,),(48,3+len(NAMES)),(3+len(NAMES),)]
        if any(a.shape!=s or a.dtype.kind!='f' or not np.isfinite(a).all() for a,s in zip(params,expected)):
            raise ValueError('invalid weights')
    return params,meta


def predict(text, path=None):
    """A proposal only. Keep uncertain cases out of automatic rendering."""
    from zipfile import BadZipFile
    empty = dict(mode='uncertain',layers=[],confidence=0.,advisory_only=True,render_authorized=False)
    if not isinstance(text,str) or not text.strip():
        return empty
    try:
        path = Path(path or MODEL)
        stat = path.stat()
        params,meta = _load(path,stat.st_mtime_ns,stat.st_size)
        x,observed,denied = _features(text)
        scores = _forward(x[None,:],params)[2][0]
    except (OSError,ImportError,KeyError,ValueError,EOFError,BadZipFile):
        return dict(empty,unavailable=True)
    ranks = sorted(range(3),key=lambda i:-scores[i])
    best = ranks[0]
    confidence = float(scores[best])
    layers = [k for k,v in zip(NAMES,scores[3:]) if k in observed and v>=.5]
    mode = MODES[best]
    if not set(layers)-{'gradient','annotation','ring'} or confidence<.60 or confidence-scores[ranks[1]]<.2 or (mode=='overlay' and len(layers)<2):
        mode = 'uncertain'
    return dict(empty,mode=mode,layers=layers,confidence=round(confidence,5) if layers else 0.,
                confidence_kind='uncalibrated_softmax',
                excluded=sorted(denied),model=meta['version'],step=meta['step'])


# Only cards already in the original chart model training partition. Labels are
# curated here using chart names and descriptions; all cards are training only.
GALLERY = {
    '2bfe797a3f4b417abd8a':'overlay tree heatmap bar',
    'c78dd49b68862f8b7dc8':'overlay tree bubble heatmap',
    '6bdab6059c0c6c71cea5':'overlay tree bar',
    'e6f330857a7059380335':'overlay tree annotation',
    'f9780ae82d685f342b90':'overlay tree bar point',
    '29e93e09630e5152e8d9':'overlay tree annotation',
    '59edd9b1c3c082e87eff':'overlay tree annotation',
    '35b582448f238b4a2693':'overlay tree heatmap',
    '981e4ae6005c31936c83':'overlay tree heatmap bar',
    '1a4df3366383757f387d':'overlay tree heatmap',
    '3fea630256d52b74fe5b':'overlay tree annotation',
    '97858aaa993d41567cdb':'overlay tree heatmap',
    '132769ac532287792dd3':'overlay tree heatmap',
    '81589454cda9ec9e33f5':'overlay violin box point',
    '494558b26a214519839a':'overlay violin box point',
    'eb00d2d91a02b38b56e5':'overlay box point',
    '09b369912a5d276fc3d5':'overlay point pie',
    '275b53661e947caeaff1':'multipanel violin',
    'ca8be491599e0ca8dce6':'multipanel bubble',
    '52648a7f149f858bb4c1':'multipanel box point',
    '343fe4a47b389723d55b':'multipanel bar',
    '2fa9bd68ea533b755d5a':'multipanel box gradient',
    '2b0e186257bddd9c3237':'single violin',
    '86f454f3af1ce9c26d33':'single heatmap',
    '38173c42a52d98c08586':'single bubble',
    '887796056f259ee4b26e':'single box',
    '4a321060c820b5e398dc':'single violin',
    'd57c04951fa38400c553':'single bar',
    'a22e2fa0f1e2d86da432':'single point',
    'fddd99f057cad929d9c7':'single bar',
}


def _gallery(path):
    from gallery_visual_learning import visual_study
    seen = {}
    for row in json.loads(path.read_bytes())['figures']:
        key = row['id']
        if key not in GALLERY:
            continue
        image = (path.parent/row['image']).resolve(strict=True)
        if not image.is_relative_to(path.resolve().parent):
            raise ValueError('invalid source path')
        checksum = hashlib.sha256(image.read_bytes()).hexdigest()
        if not visual_study(key,checksum):
            raise ValueError('unreviewed gallery image: '+key)
        seen[key]=checksum
        mode,*marks = GALLERY[key].split()
        for language in ('zh','en'):
            yield row['chart'][language],mode,marks,key
    if len(seen)!=len(GALLERY):
        raise ValueError('missing reviewed cards: '+','.join(sorted(set(GALLERY)-seen.keys())))


def _generated():
    rng = random.Random(SEED)
    phrases = [('物种树 系统发育树 基因树 进化树 树 系统树 聚类树','phylogeny tree dendrogram'),
               ('饼图 饼状图 饼形图 小饼图','pie pies'),
               ('柱状图 条形图 柱图 横条 径向柱 柱子','bar bars'),
               ('气泡图 气泡 泡泡糖图 泡泡图','bubble bubbles'),
               ('热图 热力图 色块矩阵','heatmap heatmaps'),
               ('渐变 渐变色 连续色阶','gradient gradients'),
               ('棒棒糖图 棒糖图','lollipop lollipops'),
               ('折线图 拟合线 曲线','line curve'),
               ('散点图 观测点 蜂群','scatter points'),
               ('箱线图 箱型图','boxplot boxplots'),
               ('网络图 网络','network networks'),
               ('小提琴图 小提琴','violin violins'),
               ('面积图 面积轨','area_plot area_chart'),
               ('外圈 环带 同心环','ring rings'),
               ('注释 注释轨 分类带','annotation annotations')]
    variants = dict(zip(NAMES,phrases))
    for language in (0,1):
        def word(key):
            return rng.choice(variants[key][language].split()).replace('_',' ')
        mix = (
          ['把{}和{}叠加在同一个坐标系','用{}做底图，再加上{}','将{}和{}做成单面板组合图',
           '在{}上嵌入{}','不要拆图，{}＋{}','{}和{}共用一套坐标','{}叠上{}','{}沿着同一行顺序接上{}'],
          ['Overlay {} with {}','Draw {} and {} on the same axes','Attach {} to {}','Single panel containing {} plus {}',
           'Superimpose {} onto {}','No panels, {} with {}','{} with aligned {} tracks','Combine {} and {} into one integrated view'])[language]
        split = (
          ['将{}与{}拼版','左右各一张，分别是{}和{}','分图一画{}，分图二画{}','{}和{}，分开画','{}，{}各自一个面板',
           'A图画{}，B图画{}','上排是{}，下排是{}','把{}和{}做成两联图','{}、{}不叠加，独立成图'],
          ['Panel A: {}, panel B: {}','Separate panels for {} and {}','{} and {} in a two-column layout',
           'Place {} and {} side by side','{} beside {}','{} and {}, no overlay','{} and {} as separate plots'])[language]
        one = (['只画{}，不要{}','去掉{}，保留{}','只保留{}','{}','一张{}，不需要{}','用{}，不用{}'],
               ['Only {}, remove {}','Omit {}, keep {}','{} alone','{}','Show {}, without {}','Just {}, no {}'])[language]
        for _ in range(1100):
            # Paired counterfactuals use the same nouns for different arrangements.
            k = rng.choice((2,2,3,4,5))
            marks = rng.sample(NAMES,k)
            tree = rng.random()<.37
            if tree:
                marks = ['tree', *rng.sample(['pie','bar','heatmap','bubble','gradient','annotation','lollipop','ring'],k-1)]
            names = list(map(word,marks))
            tail = ('、' if not language else ', ').join(names[1:])
            for mode,templates in [('overlay',mix),('multipanel',split)]:
                template = rng.choice(templates)
                yield template.format(names[0],tail),mode,marks,'generated'
            if tree and len(names)>=3:
                # Shared marks within A do not cancel an explicitly separate B.
                sep = '、' if not language else ', '
                template = (['A 图里{}叠加{}，B 图单独画{}','A里面{}加{}，B放{}','分图甲的{}上挂{}，分图乙是{}'],
                            ['Panel A contains {} with {} tracks, panel B shows {}',
                             'Overlay {} and {} in A. In a separate panel draw {}.'])[language]
                yield rng.choice(template).format(names[0],sep.join(names[1:-1]),names[-1]),'multipanel',marks,'generated'
            if tree:
                template = rng.choice((['{}节点标{}','{}叶端依次挂{}','{}结合{}，沿叶序','{}＋{}','{}和{}，共享树尖顺序'],
                                       ['{} with {} at the tips','On {} annotate nodes with {}','{} with {} tracks'])[language])
                yield template.format(names[0],tail),'overlay',marks,'generated'
            t = rng.randrange(len(one))
            yield one[t].format(names[0],names[1]),'single',[marks[1 if t==1 else 0]],'generated'

# Authored validation phrases used only for checkpoint selection. Challenge
# prompts are supplied separately and never read by fit().
VALIDATION = [
 ('把物种树和热图联动在一个面板内','overlay','tree heatmap'),
 ('把箱线图作为第二层叠在小提琴图里','overlay','box violin'),
 ('饼图放系统树内部的节点，柱图贴近标签','overlay','tree pie bar'),
 ('不要分栏，树配上热图、注释和气泡图','overlay','tree heatmap annotation bubble'),
 ('Overlay the scatter and curve in a common coordinate frame','overlay','point line'),
 ('Connect the tree tips to a heatmap track plus bars','overlay','tree heatmap bar'),
 ('Show the tree, node pies and leaf bars in panel A alone','overlay','tree pie bar'),
 ('Make a network with pie nodes on one axis','overlay','network pie'),
 ('两张独立面板展示柱图和气泡图','multipanel','bar bubble'),
 ('A画热图，B是物种树，保持各自的图例','multipanel','tree heatmap'),
 ('热图和网络图左右排版','multipanel','heatmap network'),
 ('甲乙两个子图分别展示箱线图与小提琴','multipanel','box violin'),
 ('Separate the heatmap from the bar track into independent panels','multipanel','heatmap bar'),
 ('Tree and annotation on the left, pies on the right','multipanel','tree annotation pie'),
 ('Two rows of scatter panels','multipanel','point'),
 ('Give each of the pie and bubble charts its own panel','multipanel','pie bubble'),
 ('只要系统树，去掉气泡','single','tree'),
 ('想画个比较清楚的热图','single','heatmap'),
 ('柱状图配一个图例即可','single','bar'),
 ('不用饼图，仅画箱线图','single','box'),
 ('Plot a single bubble chart with a legend','single','bubble'),
 ('Keep only the curve','single','line'),
 ('One standard area chart please','single','area'),
 ('Leave out the heatmap, show just the tree','single','tree'),
]


def _target(mode,marks):
    return [int(name==mode) for name in MODES]+[int(name in marks) for name in NAMES]


def _matrices(rows):
    import numpy as np
    x,y = zip(*[(_features(t)[0],_target(m,l)) for t,m,l,*_ in rows])
    return np.asarray(x,dtype='f'),np.asarray(y,dtype='f')


def _metrics(actual, predicted):
    import numpy as np
    z = np.asarray(actual)
    y = np.asarray(predicted)
    correct = z[:,:3].argmax(1)==y[:,:3].argmax(1)
    abstain = y[:,:3].sum(1)==0
    marks = np.all(z[:,3:]==y[:,3:],axis=1)
    return dict(n=len(z),mode=int(sum(correct & ~abstain)),mark_set=int(sum(marks)),
                joint=int(sum(correct & ~abstain & marks)),abstained=int(sum(abstain)),
                by_mode={tag:dict(n=int(z[:,i].sum()),hit=int(sum(correct & ~abstain & (z[:,i]>0)))) for i,tag in enumerate(MODES)})


def _check_disjoint(x,testing):
    train = {row.tobytes() for row in x}
    if any(row.tobytes() in train for row in testing):
        raise ValueError('shared feature vector across partitions')


def _fit(rows):
    import numpy as np
    tx,ty = _matrices(rows)
    vx,vy = _matrices(VALIDATION)
    _check_disjoint(tx,vx)
    rng = np.random.default_rng(SEED)
    sizes = [tx.shape[1],96,48,ty.shape[1]]
    params = []
    for r,c in zip(sizes,sizes[1:]):
        params.extend([(rng.standard_normal((r,c))*np.sqrt(2/r)).astype('f'),np.zeros(c,'f')])
    mean,square = ([np.zeros_like(p) for p in params] for _ in range(2))
    scores = []
    best,chosen = -1,0
    # The language cue dictionary is fixed. Gradients train the shared
    # representation, the three-way layout head and all 15 binary mark heads.
    for step in range(1,1001):
        sample = rng.integers(len(tx),size=96)
        x,y = tx[sample],ty[sample]
        a,b,p = _forward(x,params)
        delta = (p-y)/len(x)
        delta[:,3:] *= .4
        db = (delta@params[4].T)*(b>0)
        da = (db@params[2].T)*(a>0)
        for w,m,v,g in zip(params,mean,square,[x.T@da,da.sum(0),a.T@db,db.sum(0),b.T@delta,delta.sum(0)]):
            m *= .9
            m += .1*g
            v *= .999
            v += .001*g*g
            w -= .003*(m/(1-.9**step))/(np.sqrt(v/(1-.999**step))+1.e-8)
        if step in (1,25,75,150,250,400,600,800,1000):
            pred = _forward(vx,params)[2]
            pred[:,3:] = pred[:,3:]>=.5
            results = _metrics(vy,pred)
            scores.append(dict(step=step,**results))
            objective = results['mode']+results['joint']
            if objective>best:
                best,chosen = objective,step
                selected = [p.copy() for p in params]
    return selected,chosen,scores


def _rows(gallery):
    items = {}
    for text,mode,labels,origin in [*_gallery(gallery),*_generated()]:
        target = (mode,tuple(sorted(labels)),origin)
        if text in items and target[:2]!=items[text][:2]:
            raise ValueError('conflicting labels for '+text)
        items.setdefault(text,target)
    return [(text,*row) for text,row in items.items()]


def train(gallery,output):
    import numpy as np
    from collections import Counter
    rows = _rows(gallery)
    params,step,history = _fit(rows)
    output.mkdir(parents=True,exist_ok=False)
    path = output/MODEL.name
    meta = dict(version=VERSION,step=step,layers=NAMES,modes=MODES,
                gallery_sha256=hashlib.sha256(gallery.read_bytes()).hexdigest(),seed=SEED)
    np.savez_compressed(path,meta=json.dumps(meta),**{f'p{i}':p for i,p in enumerate(params)})
    report = dict(**meta,parameters=sum(p.size for p in params),hidden=[96,48],optimizer='Adam',
                  batch=96,learning_rate=.003,training_n=len(rows),training_modes=Counter(r[1] for r in rows),
                  gallery_ids=list(GALLERY),gallery_prompts=sum(r[3]!='generated' for r in rows),
                  model_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                  script_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                  validation=history,criterion='first maximum of mode + joint counts on authored validation',
                  scope='Chart text and authored paraphrases, not pixels. No external user validation.')
    (output/'training.json').write_text(json.dumps(report,indent=2)+'\n')
    return dict(selected=step,model=str(path),n=len(rows),validation=next(x for x in history if x['step']==step))


def evaluate(model,gallery,challenge,output):
    """Run the separate, frozen text challenge after model selection."""
    import biofigure_model as old
    from collections import Counter
    with challenge.open(encoding='utf-8') as stream:
        items = [(text,mode,marks.split()) for mode,marks,text in csv.reader(stream,delimiter='\t')]
    if len({t for t,_,_ in items})!=len(items) or any(m not in MODES or set(l)-set(NAMES) for _,m,l in items):
        raise ValueError('invalid labels or duplicate briefs')
    params,meta = _load(model,model.stat().st_mtime_ns,model.stat().st_size)
    if meta['gallery_sha256']!=hashlib.sha256(gallery.read_bytes()).hexdigest():
        raise ValueError('wrong gallery for feature overlap check')
    x,y = _matrices(items)
    _check_disjoint(_matrices(_rows(gallery)+VALIDATION)[0],x)
    details,proposed = [],[]
    old_hits = Counter()
    for text,expected,marks in items:
        previous = old.predict({'request':text})
        if not previous:
            raise ValueError('missing previous chart model')
        options = previous.get('shortlist',[])
        top = options[0]['category'] if options else None
        baseline = 'multipanel' if top=='multi' else 'single' if top else 'uncertain'
        old_hits[expected] += int(expected==baseline)
        current = predict(text,model)
        proposed.append(_target(current['mode'],current['layers']))
        details.append(dict(text=text,expected=expected,expected_layers=marks,previous_top=top,
                            previous_layout=baseline,proposal=current))
    result = dict(scope='Internal authored briefs. No retraining. Thresholded end-to-end proposals, not rendered quality.',
                  sample_sha256=hashlib.sha256(challenge.read_bytes()).hexdigest(),
                  model_sha256=hashlib.sha256(model.read_bytes()).hexdigest(),
                  previous_sha256=hashlib.sha256(old.MODEL.read_bytes()).hexdigest(),
                  baseline='Previous chart network only. multi -> multipanel, other classes -> single. No overlay output or layer head.',
                  previous_matches=sum(old_hits.values()),previous_matches_by_mode=old_hits,
                  current=_metrics(y,proposed),shared_feature_vectors=0,items=details)
    with output.open('x') as f:
        json.dump(result,f,ensure_ascii=False,indent=2)
    return {k:v for k,v in result.items() if k!='items'}


if __name__=='__main__':
    p = argparse.ArgumentParser(description=__doc__)
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument('--train',action='store_true')
    mode.add_argument('--challenge',type=Path)
    mode.add_argument('--request')
    p.add_argument('--gallery',type=Path)
    p.add_argument('--model',type=Path,default=MODEL)
    p.add_argument('--output',type=Path)
    args = p.parse_args()
    if args.train or args.challenge:
        if not args.output or not args.gallery:
            p.error('need --gallery and a new --output')
        result = (train(args.gallery,args.output) if args.train else
                  evaluate(args.model,args.gallery,args.challenge,args.output))
    else:
        result = predict(args.request,args.model)
    print(json.dumps(result,ensure_ascii=False))
