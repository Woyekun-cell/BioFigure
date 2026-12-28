"""Small multi-task network. No generated code, statistical results or rendering authority."""
import json
import math
import re
from functools import lru_cache
from pathlib import Path

import analysis_policy as policy
from figure_intent import _features

ROOT = Path(__file__).resolve().parents[1]
MODEL = ROOT / 'atlas' / 'biofigure-model.npz'
VERSION = 'biofigure-mlp-v1'
HEADS = ('chart', *policy.STAGES)


# Pooled structure cues let the chart head learn across topics and languages.
# A tree adjoining a matrix can also be an annotation on a single heatmap.
# None of these features selects a class or changes an action directly.
VISUAL_TERMS = tuple(re.compile(pattern,re.I) for pattern in (
    r'进化树|物种树|系统发育|演化树|分支树|家族树|基因树|受体树|phylogen|\btree\b',
    r'共线|基因结构|基因组轨道|染色体定位|synten|collinear|genome tracks?|chromosome links',
    r'热图|色块矩阵|heat[ -]?map', r'火山|volcano', r'维恩|韦恩|交集|venn|upset',
    r'条形|柱状|柱图|横条|\bbars?\b', r'圈图|环形图|弦图|circos|chord diagram|circular tracks',
    r'箱线|小提琴|箱型|box[ -]?plots?|violin', r'降维|主成分|\b(pca|umap|tsne)\b',
    r'组成|占比|比例|composition|proportions|fractions', r'地图|采样点位|\bmap\b',
    r'网络|network', r'桑基|流向|sankey|alluvial', r'生存|survival|kaplan',
    r'时间轨迹|时间趋势|时序|折线|longitudinal|trajector|time series', r'剂量反应|累积曲线|\broc\b|dose.response',
))
ARRANGEMENT = {
    'positions': r'左[侧上下边半]|右[侧上下边半]|上[面方半排图部]|下[面方半排图部]|底下|旁边|两侧|并[列排]|'
                 r'\b(?:left|right|above|below|top|bottom|underneath|alongside|next to|side by side)\b',
    'assemble': r'拼|整合|合并|组合图|(?<!基因)组图|排版|排成|一页|放.{0,3}一起|[放排合].{0,3}同一|合在|'
                r'\b(assemble|arrange|combine|composite|integrate|layout|plate|page|sheet|together)\b',
    'parts': r'面板|多图|子图|拼|(?<!基因)组图|主图.{0,4}[边侧附]图|[两二三四五六多\d][张幅]图|'
             r'图[一二三四五六\d].{0,24}图[一二三四五六\d]|(?<![a-z])(?-i:[A-F])(?![a-z]).{1,24}(?<![a-z])(?-i:[B-F])(?![a-z])|'
             r'\bpanels?\b|multi[ -]?panel',
    'restrict': r'只[给画想保用做要看有]|单独|不要|不需要|别拼|不拼|不用|先放|单张|一幅|'
                r'\b(only|alone|just|single|no|without)\b',
    'overlay': r'叠[加在]|同一[个张幅]?坐标|同轴|叠点|图里加|加个|标[注出]|图例放|'
               r'\b(overlay|axis|axes|marks|labels)\b',
}


def structure(text):
    count = min(3,sum(bool(pattern.search(text)) for pattern in VISUAL_TERMS))
    result = {f'views>={n}':1.4 for n in range(2,count+1)}
    for name,pattern in ARRANGEMENT.items():
        if not re.search(pattern,text,re.I):
            continue
        result[f'arrangement={name}'] = 1.4
        if name=='positions' and len(set(re.findall(pattern,text,re.I)))>1:
            result['multiple_positions'] = 1.4
    return result


def encode(ctx, chart=False, *, panels=False):
    """Chart training must never see the target family or the source identifier."""
    if chart:
        request = ctx.get('request') or ''
        words = _features(request)
        columns = (ctx.get('data') or {}).get('columns') or []
        x = {'chart': 1.}
        x.update({'text'+w: 1. for w in words})
        x.update({'col'+w: .5 for w in _features(' '.join(columns[:40]))})
        if panels:
            x.update(structure(request))
    else:
        x = policy._encode(ctx)
    for prefix, scale in [('text', 3. if chart else 1.35), ('col', 1.25 if chart else .45)]:
        keys = [k for k in x if k.startswith(prefix)]
        for key in keys:
            x[key] = scale / math.sqrt(len(keys))
    for key, value in ctx.get('signature', {}).items():
        if key.startswith('table_') and math.isfinite(value):
            x[key] = value * (.38 if chart else .12)
    return x


def vector(x, index):
    import numpy as np
    out = np.zeros(len(index), dtype=np.float32)
    for key, val in x.items():
        if key in index:
            out[index[key]] = val
    return out


def forward(x, weights):
    import numpy as np
    w, b, v, a = weights
    hidden = np.maximum(0, x @ w + b)
    return hidden, hidden @ v + a


def softmax(logits):
    import numpy as np
    exp = np.exp(logits - logits.max(axis=-1, keepdims=True))
    return exp / exp.sum(axis=-1, keepdims=True)


@lru_cache(maxsize=2)
def _read(path, mtime, size):
    import numpy as np
    with np.load(path, allow_pickle=False) as f:
        meta = json.loads(f['meta'].item())
        if meta['version'] != VERSION or tuple(meta['heads']) != HEADS:
            raise ValueError('model version')
        params = tuple(f[k] for k in ('w', 'b', 'v', 'a'))
        features = {k:i for i,k in enumerate(meta['features'])}
        labels = meta['labels']
        if len(labels) != len(HEADS) or any(len(row)<2 for row in labels):
            raise ValueError('model classes')
        if any(k not in policy.ADVICE for group in labels[1:] for k in group):
            raise ValueError('unknown action')
        shapes = [(len(features),meta['width']), (meta['width'],),
                  (meta['width'],sum(map(len,labels))), (sum(map(len,labels)),)]
        if any(t.shape != s or not np.isfinite(t).all() for t,s in zip(params,shapes)):
            raise ValueError('model parameters')
    return meta, features, params


def predict(ctx, path=None):
    """Return an advisory shortlist and steps. Never display ungated raw action scores."""
    from zipfile import BadZipFile
    try:
        import numpy as np
        path = Path(path or MODEL)
        stat = path.stat()
        meta, features, params = _read(path, stat.st_mtime_ns, stat.st_size)
        chart, actions = encode(ctx,True,panels=meta.get('cycle')==3), encode(ctx)
        matrix = np.stack([vector(x,features) for x in (chart,actions)])
        _, logits = forward(matrix,params)
        known = sum(k.startswith('text') and k in features for k in chart)
        has_table = bool(ctx.get('signature'))
        result = dict(model=VERSION, step=meta['step'], advisory_only=True, render_authorized=False,
                      table_features=has_table, shortlist=[], actions=[])
        if 'cycle' in meta:
            result.update(cycle=meta['cycle'],width=meta['width'])
        offset = 0
        for j, (head, labels) in enumerate(zip(HEADS,meta['labels'])):
            raw = logits[int(j>0),offset:offset+len(labels)]
            offset += len(labels)
            order = np.argsort(-raw)
            if j == 0:
                if not ctx.get('case_id') and (known or has_table) and ctx.get('stage','plan')=='plan':
                    probs = softmax(raw)
                    result['shortlist'] = [dict(category=labels[i], score=round(float(probs[i]),5))
                                           for i in order[:3]]
                    result['strong_chart'] = bool(known and probs[order[0]] >= .6 and
                                                  probs[order[0]] - probs[order[1]] >= .3)
            else:
                margin = float(raw[order[0]] - raw[order[1]])
                result['actions'].append((head,labels[order[0]],round(margin,4)))
        return result
    except (ImportError, OSError, ValueError, KeyError, TypeError, IndexError, AttributeError, BadZipFile, EOFError):
        return None
