#!/usr/bin/env python3
"""Resolve a color brief to reproducible colors. No network or implicit writes."""
import argparse
import colorsys
import csv
import hashlib
import itertools
import json
import math
import re
from functools import lru_cache
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / 'palettes/palette-library.yaml'
HEX = r'#[0-9a-fA-F]{6}(?![0-9a-fA-F])'
KINDS = ('categorical', 'sequential', 'diverging')
MARKS = ('point', 'line', 'fill', 'stack', 'heatmap')
TONE = {'muted': r'柔和|低饱和|低彩度|灰调|素雅|不[要太]*鲜艳|muted|desaturat|soft\b',
        'light': r'浅色|浅淡|淡雅|粉彩|清新|清爽|浅一点|pastel|light colors?',
        'deep': r'深色系?|浓郁|沉稳|深一点|深一些|deeper|deep tones?',
        'vivid': r'鲜艳|高饱和|明快|鲜亮|vivid|vibrant',
        'balanced': r'适中|中等饱和|balanced'}
RANGE = {'multi': r'多色相|多种颜色|多彩|不同的?颜色|丰富色相|不要单一色系|色相丰富|不同色系|不要同色系|multi[- ]?hue|colorful',
         'cool': r'冷色|偏冷|冷调|cool\b', 'warm': r'暖色|偏暖|暖调|warm\b'}
ALIASES = {'莫兰迪|morandi': 'biofigure-morandi-8', '马卡龙|macaron': 'biofigure-macaron-8',
           r'okabe[- ]ito': 'okabe-ito-8', 'tableau': 'tableau-10',
           '蓝白红|红白蓝|blue.white.red|red.white.blue': 'biofigure-navy-white-red-9',
           '蓝珊瑚': 'biofigure-blue-coral', 'viridis(?!-)': 'viridis-10',
           'cividis': 'cividis-10', 'tol[- ]muted': 'tol-muted-9', 'tol[- ]bright': 'tol-bright-7'}
HUES = {'red':'红', 'orange':'橙', 'yellow':'黄', 'green':'绿', 'teal':'青',
        'blue':'蓝', 'purple':'紫', 'pink':'粉', 'gray':'灰'}
NEG = r"(?:不要用?|禁用?|避开|避免|去掉|排除|不用|不含|别用|不想要|do\s+not\s+use\b|don['’]t\s+use\b|not(?:\s+too)?\b|no\b|avoid\b|without\b|exclude\b)\s*"
CVD = r'色觉|色盲|色弱|color.?blind|\bcvd\b'
TARGET = {'muted': (.64,.062), 'vivid': (.64,.18), 'light': (.77,.087),
          'deep': (.47,.108), 'balanced': (.61,.116)}


def intent(text):
    """Extract only explicit visual requests. Do not turn a negation into a vote."""
    if not isinstance(text, str):
        raise ValueError('request must be text')
    text = re.sub('不[要太]*鲜艳|不要高饱和|不要太艳|not too vivid', '低饱和', text.lower())
    text = re.sub(r'深色背景|浅色背景|深色底|浅色底|深色模式|浅色模式|背景(?:为|用)?[深浅]色', '', text)
    text = re.sub(r'不要(全|都|只)是?[^，。；,]{1,8}色', '多色相', text)
    text = text.replace('不要同色系', '多色相').replace('不要太浅', '深一点')
    result = {}
    for key, patterns in [('palette_tone', TONE), ('hue_range', RANGE),
                          ('stack_outline', {'none':r'无描边|不[要加]*描边|不要边框|no (?:outline|stroke)',
                                             'outer':r'仅描外缘|只描外|outer outline|堆叠(?:柱|图)?(?:要|加|需要)?描边'}),
                          ('legend_position', {'top':'上|顶部|top', 'bottom':'下|底部|bottom',
                                               'right':'右|right', 'left':'左|left'})]:
        found = []
        for name, pattern in patterns.items():
            if key == 'legend_position':
                pattern = r'(?:图例|legend)\s*(?:放在?|置于|在|on the |at the |on |at )?\s*(?:' + pattern + ')'
            if any(not re.search(NEG+'$', text[:m.start()]) for m in re.finditer(pattern, text, re.I)):
                found.append(name)
        if key == 'palette_tone' and set(found) == {'muted','light'}:
            found = ['muted']
        if len(found) > 1:
            raise ValueError(f'请明确 {key} 的取舍或分开比较 {found}')
        if found:
            result[key] = found[0]
    return result


def color(value):
    if not isinstance(value, str) or not re.fullmatch(HEX, value):
        raise ValueError(f'需要 #RRGGBB 色值，收到 {value!r}')
    return value.upper()


@lru_cache(maxsize=2)
def _library(raw):
    from scientific_palette import styles, gradients
    book = yaml.load(raw, Loader=getattr(yaml, 'CSafeLoader', yaml.SafeLoader))
    descriptions = styles()
    for item in book['palettes']:
        if item.get('style_code') in descriptions:
            item['legacy_alias'] = item['label']
            item.update(descriptions[item['style_code']])
    for entry in gradients():
        book['palettes'].append(dict(id='bf-'+entry['code'].lower(),kind=entry['kind'],
            colors=entry['stops'],scale_code=entry['code'],label=entry['label'],use=entry['use']))
    return book


def studio_mentions(text, library):
    identifiers = {name:p['id'] for p in library['palettes'] if 'style_code' in p
                   for name in (p['label'],p.get('legacy_alias')) if name}
    # Do not match sample identifiers or fragments of a hexadecimal color.
    clean = re.sub(HEX, lambda m:' '*len(m[0]), text.lower())
    pattern = r'(?<![a-z0-9_#-])(?:bf-)?b(\d{2})(?![a-z0-9_-])|第\s*(\d{1,2})\s*套|'+'|'.join(map(re.escape,sorted(identifiers,key=len,reverse=True)))
    for match in re.finditer(pattern, clean):
        if (re.search(r'(?:样品|编号为|sample|样本)\s*$',clean[:match.start()]) or
                match[1] and re.match(r'\s*=',clean[match.end():])):
            continue
        num = match[1] or match[2]
        key = 'bf-b%02d'%int(num) if num else identifiers[match[0]]
        if key not in identifiers.values():
            raise ValueError('样册编号范围为 B01 到 B20')
        yield key, bool(re.search(NEG+'$',clean[:match.start()])), match.span()


def _brief(text, library, levels):
    lower = text.lower().replace('grey','gray')
    lower = re.sub(r'不要(全|都|只)是?[^，。；,]{1,8}色', '多色相', lower)
    names = {p['id']:p['id'] for p in library['palettes'] if 'style_code' not in p}
    names.update(ALIASES)
    for name in ('npg', 'aaas', 'lancet', 'nejm', 'jama'):
        names[name] = next(i for i in names if i.startswith(name+'-inspired-'))
    avoid, wanted, excluded = set(), set(), set()
    # Mask the matched names before looking for excluded hues, e.g. 不要蓝·浅绿·橙.
    for key, negative, (i,j) in reversed(list(studio_mentions(lower, library))):
        (excluded if negative else wanted).add(key)
        lower = lower[:i]+' '*(j-i)+lower[j:]
    from scientific_palette import scale_mentions
    for scale,negative,(i,j) in reversed(list(scale_mentions(lower))):
        (excluded if negative else wanted).add('bf-'+scale['code'].lower())
        lower = lower[:i]+' '*(j-i)+lower[j:]
    for pattern, pid in names.items():
        for m in re.finditer(pattern, lower):
            (excluded if re.search(NEG+'$', lower[:m.start()]) else wanted).add(pid)
    if len(wanted) > 1:
        raise ValueError('一次只指定一个色板，比较多个时分别运行 ' + ', '.join(sorted(wanted)))
    for m in re.finditer(NEG+r'((?:(?:[红橙黄绿青蓝紫粉灰]|red|orange|yellow|green|teal|blue|purple|pink|gr[ae]y)(?:色系?)?(?:、|和|或|/|及|[,，]\s*(?:and\s+)?|\s+and\s+|\s+or\s+)?)+)', lower):
        avoid.update(h for h,zh in HUES.items() if zh in m[1] or h in m[1].replace('grey','gray'))
    fixed = {}
    hues = {}
    specific = {'藏蓝':'#24425F','海军蓝':'#24425F','湖蓝':'#3699B5','天蓝':'#56B4E9',
                '深蓝':'#245383','浅蓝':'#8CC7E0','墨绿':'#176654','薄荷绿':'#77C7AB',
                '蓝绿':'#168E8A','青绿':'#009E73','珊瑚红':'#DD6857','珊瑚橙':'#ED875D',
                '砖红':'#B34F40','酒红':'#913450','橘色':'#E58B32','金黄':'#E3AF39',
                '灰蓝':'#668598','淡紫':'#B5A4D4','navy':'#24425F','coral':'#DD6857'}
    for label in levels:
        pattern = r'(?<![a-zA-Z0-9_])'+re.escape(label)+r'\s*(?:用|设为|指定为|改为|是|=|:|：|为|uses?|is|in)?\s*('+HEX+'|'+'|'.join([*specific,*HUES,*HUES.values()])+r')'
        for m in re.finditer(pattern, text.replace('grey','gray'), re.I):
            val = m[1].lower()
            if val.startswith('#') or val in specific:
                chosen = specific[val] if val in specific else color(val)
                if label in fixed and fixed[label] != chosen:
                    raise ValueError(f'{label} 被指定多个颜色')
                fixed[label] = chosen
            else:
                chosen = next(k for k,v in HUES.items() if val in (k,v))
                if label in hues and hues[label] != chosen:
                    raise ValueError(f'{label} 被指定多个色相')
                hues[label] = chosen
    codes = [c.upper() for c in re.findall(HEX, text)]
    if '#' in re.sub(HEX, '', text):
        raise ValueError('颜色请写为完整 #RRGGBB')
    if codes and not fixed and len(codes) == len(levels):
        fixed = dict(zip(levels,codes))
    if set(codes) - set(fixed.values()) or (codes and re.search(NEG+HEX, text, re.I)):
        raise ValueError('请明确 HEX 和标签的对应关系，例如 Control=#336699')
    return wanted.pop() if wanted else None, excluded, avoid, fixed, hues


def visual_feedback(text):
    """Learn only enumerated styles. A named color scheme stays within its semantic kind."""
    settings = intent(text)
    lib = _library(LIB.read_bytes())
    named, excluded, _, _, _ = _brief(re.sub(HEX, '', text),lib,[])
    if named or len(excluded)==1:
        key = named or next(iter(excluded))
        if not key.startswith('cpnet-'):
            kind = next(p['kind'] for p in lib['palettes'] if p['id']==key)
            settings[kind+'_palette'] = key if named else 'avoid/'+key
    return settings


def rgb(c):
    return tuple(int(c[i:i+2],16)/255 for i in (1,3,5))


@lru_cache(maxsize=4096)
def _attributes(c, background, alpha):
    # Composite on the actual sRGB canvas before measuring contrast and OKLab distance.
    b = rgb(background)
    shown = tuple(round((a*alpha+z*(1-alpha))*255)/255 for a,z in zip(rgb(c),b))
    def linear(vals):
        return [x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in vals]
    def lum(v):
        return .2126*v[0]+.7152*v[1]+.0722*v[2]+.05
    r,g,bl = linear(shown)
    ratio = lum((r,g,bl))/lum(linear(b))
    l = (.412221*r+.536333*g+.051446*bl)**(1/3)
    m = (.211903*r+.680700*g+.107397*bl)**(1/3)
    s = (.088302*r+.281719*g+.629979*bl)**(1/3)
    lab = (.210454*l+.793618*m-.004072*s, 1.977998*l-2.428592*m+.450594*s,
           .025904*l+.782772*m-.808676*s)
    h,sat,v = colorsys.rgb_to_hsv(*rgb(c))
    hue = 'gray' if sat < .105 else next(k for k,u in zip(HUES,[16,44,74,155,188,251,295,342,361]) if h*360 < u)
    if hue == 'gray' and sat >= .105:
        hue = 'red'
    return lab, max(ratio,1/ratio), hue, '#%02X%02X%02X'%tuple(round(x*255) for x in shown)


def _scale_intent(request):
    """Match named low/high endpoints separately from the order of the words."""
    text = request.lower()
    choices = '|'.join([*HUES,*HUES.values()])
    ends = {}
    for side, word in (('low',r'低(?:值|表达|端)?|负(?:值|向)?|下调|low(?:er)?\b|negative'),
                       ('high',r'高(?:值|表达|端)?|正(?:值|向)?|上调|high(?:er)?\b|positive')):
        for m in re.finditer(r'(?:'+word+r')\s*(?:用|为|是|显示为|=|:|：|is|in)?\s*('+choices+r')',text):
            h = next(k for k,v in HUES.items() if m[1] in (k,v))
            if side in ends and ends[side]!=h:
                raise ValueError('同一色阶端点收到不同颜色')
            ends[side]=h
    if not ends:
        m = re.search(r'('+choices+r')\s*(?:色系?|调)?\s*(?:渐变|连续色|顺序色|gradient|scale)',text)
        if m and not re.search(NEG+'$',text[:m.start()]):
            ends['high']=next(k for k,v in HUES.items() if m[1] in (k,v))
    return ends


def _hue_goal(request):
    match = re.search(r'(?:主色调?(?:用|为|是)?|以|偏向?|偏好)?([红橙黄绿青蓝紫粉]{1,4})(?:色系|色调|色?为主|色?搭配|配色)',request)
    if not match or re.search(NEG+'$',request[:match.start()]):
        return set()
    return {k for k,v in HUES.items() if v in match[1]}


def _project(path, variable):
    if not path:
        return {}, None
    data = yaml.safe_load(Path(path).read_text(encoding='utf-8'))
    if isinstance(data,dict) and 'palette_decision' in data:
        data = data['palette_decision']
    if not isinstance(data,dict) or not isinstance(data.get('palette',data),dict):
        raise ValueError('项目样式需包含有效配色字段')
    block = data.get('palette',data)
    if block.get('palette_id')=='custom' and block.get('mapping'):
        block = {**block,'palette_id':None}
    mapping = block.get('mapping',block.get('semantic_colors',{}))
    if not isinstance(mapping, dict):
        raise ValueError('项目语义配色应为字典')
    if variable and isinstance(mapping.get(variable),dict):
        mapping = mapping[variable]
    elif any(isinstance(v,dict) for v in mapping.values()):
        raise ValueError('多变量语义色请用 --color-by 选择项目中对应的变量')
    if block.get('color_by') and variable and variable != block['color_by']:
        raise ValueError('项目色标对应不同的变量')
    if not all(isinstance(k,str) and k.strip() for k in mapping):
        raise ValueError('项目标签需为非空字符串，数字标签请在 YAML 中加引号')
    return {k:color(v) for k,v in mapping.items() if 'mapping' in block or isinstance(v,str) and v.startswith('#')}, block.get('palette_id')


def _stops(p):
    if p.get('scale_code'):
        # Use the same piecewise sRGB interpolation for previews and R colorbars.
        n = 257 if p['kind']=='diverging' else 256
        if len(p['colors'])==n:
            return list(p['colors'])
        anchors = [tuple(bytes.fromhex(c[1:])) for c in p['colors']]
        result = []
        for j in range(n):
            pos = (len(anchors)-1)*j/(n-1)
            i = min(int(pos),len(anchors)-2)
            mix = tuple(round(lo+(hi-lo)*(pos-i)) for lo,hi in zip(anchors[i],anchors[i+1]))
            result.append('#%02X%02X%02X'%mix)
        return result
    lut = p.get('lookup_table')
    if not lut:
        return list(p['colors'])
    raw = (ROOT/lut['path']).read_bytes()
    if hashlib.sha256(raw).hexdigest() != lut['sha256']:
        raise ValueError('色表校验失败')
    stops = [color(r['hex']) for r in csv.DictReader(raw.decode().splitlines()) if r['palette_id']==p['id']]
    if len(stops) != lut['rows']:
        raise ValueError('色表长度不匹配')
    return stops


def _pair_screen(colors, background):
    """Simulate a pool only once before comparing all of its combinations."""
    if len(colors)<2 or len(colors)>256:
        return {}
    try:
        from palette_check import evaluate
        matrices = evaluate(list(colors.values()),background=background,pairwise=True)['cvd_pair_distances']
    except ImportError:
        return {}
    return {(a,b):min(view[i][j] for view in matrices.values())
            for i,a in enumerate(colors) for j,b in enumerate(colors) if i!=j}


def _diagnose(item, background, warnings):
    if len(item['mapping']) < 2:
        return
    try:
        from palette_check import evaluate
        report = evaluate(item.pop('shown'), background=background)
    except ImportError:
        warnings.append('未安装 colorspacious，未进行色觉模拟')
        return
    labels = list(item['mapping'])
    distances = {}
    for view, layer in report['views'].items():
        pair = layer['closest_pair']
        distances[view] = {'labels':[labels[i] for i in pair['indices_zero_based']],
                           'distance':round(pair['distance'],2)}
    item['CAM02_UCS'] = distances
    item['cvd_min'] = min(distances[k]['distance'] for k in distances if k.endswith('_100'))


def choose(*, studio=False, skip=(), kind, levels=(), request='', palette_id=None, locked=None, mark='fill',
           background=None, alpha=1., preferences=None, color_by=None,
           project_style=None, limits=None, center=None, direction=None, diagnose=True, family=None):
    if kind not in KINDS or mark not in MARKS:
        raise ValueError('未知色标类型或图元')
    if type(alpha) not in (int,float) or not 0 < alpha <= 1:
        raise ValueError('透明度应在 (0,1]')
    if not isinstance(levels,(tuple,list)) or not all(isinstance(k,str) and k.strip() for k in levels) or len(levels)!=len(set(levels)):
        raise ValueError('类别名必须唯一且非空')
    if not isinstance(request,str) or (locked is not None and not isinstance(locked,dict)):
        raise ValueError('需要文字说明和按标签命名的颜色字典')
    if re.search(r'深色背景|深色底|深色模式|黑底|暗底|深底|背景(?:为|用)?深色|dark (?:background|mode)',request,re.I):
        if background is None:
            background = '#18202A'
    background = color(background or '#FFFFFF')
    raw = LIB.read_bytes()
    lib = _library(raw)
    palettes = {p['id']:p for p in lib['palettes']}
    project, inherited = _project(project_style, color_by)
    named, excluded, avoid, fixed, hues = _brief(request,lib,levels)
    if isinstance(palette_id,str) and re.fullmatch(r'[BbGg]\d\d',palette_id):
        palette_id = 'bf-'+palette_id.lower()
    elif isinstance(palette_id,str) and palette_id not in palettes:
        from scientific_palette import scale_by_id
        scale = scale_by_id(palette_id)
        if scale:
            palette_id = 'bf-'+scale['code'].lower()
    if named and palette_id and named != palette_id:
        raise ValueError('色板名称与指定 ID 冲突')
    pid = palette_id or named or inherited
    if pid and (not isinstance(pid,str) or pid not in palettes or palettes[pid]['kind']!=kind or pid in excluded):
        raise ValueError(f'{pid} 与色标语义或排除条件冲突，请明确选用同类型色板')
    if pid and 'style_code' in palettes[pid] and len(levels)>6:
        raise ValueError('样册色板最多 6 类，请改用更长色板或分面')
    user = intent(request)
    ranks = {}
    if kind=='categorical' and not pid and request.strip() and len(levels)<=6:
        from style_intent import suggest
        # A verbatim scientific description is also a way to refer to a row.
        # Keep alternatives available, unlike an explicit hard ID lock.
        match = next((p for p in palettes.values() if p.get('style_code') and
                      request.strip(' 。') in (p['brief'],p['use'])),None)
        if match:
            # A description of two warm swatches does not constrain the whole palette.
            user.pop('hue_range',None)
        ranks = ({match['style_code']:1.0} if match else
                 {r['style_code']:r['score'] for r in suggest(request)})
    prefs = dict(preferences or {})
    if 'hue_range' in prefs and 'hue_range' not in user and (pid or ranks or locked or project or fixed or hues or avoid or kind!='categorical'):
        prefs.pop('hue_range')
    tone = user.get('palette_tone',prefs.get('palette_tone','balanced'))
    spread = user.get('hue_range',prefs.get('hue_range','multi' if kind=='categorical' else None))
    warnings = []
    if inherited and pid != inherited:
        warnings.append('指定色板覆盖项目色板，原有标签锁保持，改锁需明确指定标签色并更新项目样式')
    if re.search(CVD, request,re.I) and not diagnose:
        raise ValueError('要求色觉检查时不能禁用诊断')
    if set(preferences or {})-set(prefs):
        warnings.append('当前指定色或色标语义优先，未沿用历史色相偏好')
    result = dict(kind=kind, mark=mark, color_by=color_by, background=background, alpha=alpha,
                  library_sha256=hashlib.sha256(raw).hexdigest(), explicit=user,
                  preferences_used={k:v for k,v in prefs.items() if k not in user and k in ('palette_tone','hue_range')},
                  filters=dict(tone=tone,hues=spread,avoid=sorted(avoid),exclude=sorted(excluded),palette=pid),
                  warnings=warnings, advisory_only=True)
    options = [p for key,p in palettes.items() if p['kind']==kind and key not in excluded
               and (key==pid if pid else not key.startswith('cpnet-'))]
    if kind=='categorical' and not pid:
        if studio and len(levels)<=6:
            options=[p for p in options if 'style_code' in p]
        # High-key colors and grayscale need explicit intent or a dark background.
        options=[p for p in options if (p.get('style_code')!='B17' or _attributes('#FFFFFF',background,1)[1]>4 or
                                        re.search(r'极光|荧光|霓虹|neon',request,re.I))
                 and (p.get('style_code')!='B19' or re.search(r'黑白|无彩|灰阶|灰度|单色|gr[ae]yscale|monochrome',request,re.I))]
    if kind=='categorical' and not pid and re.search(r'黑白打印|黑白印刷|纯灰阶|只用灰度|gr[ae]yscale only',request,re.I) and not re.search(NEG+r'(?:黑白|灰度|灰阶)',request,re.I):
        options=[p for p in options if p.get('style_code')=='B19']
    if ranks:
        result['style_matches']=ranks
    default = lib['default_palettes'][kind]
    favorite = prefs.get(kind+'_palette')
    if pid or ranks or any((fixed,project,locked,hues,avoid,excluded,_hue_goal(request))) or 'palette_tone' in user or 'hue_range' in user:
        favorite = None
    target = 3 if mark in ('point','line') else 1.65
    def attr(c):
        return _attributes(c,background,alpha)
    def allowed(c):
        hue = attr(c)[2]
        return hue not in avoid and (spread not in ('cool','warm') or
            hue in (('teal','blue','green','purple') if spread=='cool' else ('red','orange','yellow','pink')))
    def tone_cost(cs):
        l,ch = TARGET[tone]
        return sum(abs(attr(c)[0][0]-l)+1.8*abs(math.hypot(*attr(c)[0][1:])-ch) for c in cs)/len(cs)
    candidates = []
    if kind != 'categorical':
        if levels or locked or project:
            raise ValueError('连续色标不能复用分类映射')
        if not isinstance(limits,(list,tuple)) or len(limits)!=2 or not all(type(x) in (int,float) and math.isfinite(x) for x in limits) or not limits[0]<limits[1] or not math.isfinite(limits[1]-limits[0]):
            raise ValueError('连续色标需要明确的递增有限范围 --limits LOW HIGH')
        if kind=='diverging' and (type(center) not in (int,float) or not limits[0]<center<limits[1]):
            raise ValueError('发散色标须明确范围内部有科学含义的 --center')
        if kind=='sequential' and center is not None:
            raise ValueError('顺序色标不接受中心值')
        from scientific_palette import suggested, strip_scales, SCALES
        suggested_codes = {g['code'] for g in suggested(request)} if not pid else set()
        endpoints = _scale_intent(strip_scales(request) if named else request)
        result['filters']['endpoints'] = endpoints
        auto_direction = direction is None and not re.search(r'反转|倒序|反向|reverse|红白蓝|蓝白红|red.white.blue|blue.white.red',request,re.I)
        if direction is None:
            reverse = any(not re.search(NEG+'$',request[:m.start()],re.I)
                          for m in re.finditer(r'反转|倒序|反向|reverse|红白蓝|red.white.blue',request,re.I))
            direction = -1 if reverse else 1
        if type(direction) is not int or direction not in (-1,1):
            raise ValueError('direction 必须为 1 或 -1')
        for p in options:
            stops = _stops(p)[::direction]
            orientation = direction
            def fits(sequence):
                return all(attr(sequence[0 if side=='low' else -1])[2]==h for side,h in endpoints.items())
            if not fits(stops):
                if auto_direction and fits(stops[::-1]):
                    stops.reverse()
                    orientation *= -1
                else:
                    continue
            if any(not allowed(c) for c in stops if attr(c)[2]!='gray' or 'gray' in avoid):
                continue
            cs = p['colors']
            score = (8 if p.get('lookup_table') else 0) - 48*tone_cost(cs)
            if tone=='balanced' and p['id']==default:
                score += 25
            meta = {}
            if 'scale_code' in p:
                if p['scale_code'] in suggested_codes and not favorite:
                    score += 55
                meta.update(scale_code=p['scale_code'],scale_name=p['label'],use=p['use'],
                            scale_sha256=hashlib.sha256(SCALES.read_bytes()).hexdigest())
            candidates.append(dict(palette_id=p['id'],score=round(score,3),stops=stops,
                                   endpoints=[stops[0],stops[-1]],direction=orientation,n_colors=len(stops),**meta))
        result.update(limits=limits,center=center,direction=direction,missing='#D9DDE2')
    else:
        if not levels or limits is not None or center is not None or direction is not None:
            raise ValueError('分类色需要实际标签，不能传入连续范围、中心或方向')
        if set(locked or {}) - set(levels):
            raise ValueError('指定颜色中的标签不存在于数据')
        if any(k in fixed and color(v)!=fixed[k] for k,v in (locked or {}).items()):
            raise ValueError('同一标签收到互相冲突的色值')
        pins = {k:v for k,v in project.items() if k in levels}
        for k,v in {**(locked or {}), **fixed}.items():
            if k in pins and color(v)!=pins[k]:
                warnings.append(f'{k} 明确改色，需更新项目样式并重验相关面板')
            if any(name!=k and val==color(v) for name,val in project.items()):
                raise ValueError('同一变量的其他标签已保留该颜色')
            pins[k] = color(v)
        if len(set(pins.values()))!=len(pins) or any(not allowed(c) or k in hues and attr(c)[2]!=hues[k] for k,c in pins.items()):
            raise ValueError('固定颜色重复或与要求冲突，请明确解锁或修改排除条件')
        remaining = [k for k in levels if k not in pins]
        requested = [k for k in remaining if k in hues]
        preferred = _hue_goal(request)
        result['filters']['preferred_hues'] = sorted(preferred)
        result.update(locked=pins,requested_hues=hues,levels=list(levels))
        if mark=='stack':
            result['stack_outline'] = user.get('stack_outline',prefs.get('stack_outline','outer'))
        if len(pins)>256:
            raise ValueError('分类标签超过 256，需先分面或重设编码')
        if not remaining and not pid:
            options = [{'id':'custom','colors':[]}]
        cvd = bool(re.search(CVD,request,re.I)) and len(levels)>1
        screen = {}
        if cvd and remaining:
            pool = dict.fromkeys([*pins.values(),*(c for p in options for c in p['colors'])])
            screen = _pair_screen({c:attr(c)[3] for c in pool},background)
        for p in options:
            key = p['id']
            if key.startswith('cpnet-') and (len(levels)!=5 or pins or hues or avoid):
                raise ValueError('cpnet 仅支持完整原序五色，请核对非商业使用条件')
            pool = [c for c in p['colors'] if allowed(c) and c not in pins.values()]
            # Preserve colors reserved for categories absent in this panel.
            pool = [c for c in pool if c not in project.values()]
            if len(pool)<len(remaining):
                continue
            if p.get('style_code') and not requested:
                pool=pool[:len(remaining)]
            best = None
            for subset in itertools.combinations(pool,len(remaining)):
                assigned = pins.copy()
                available = list(subset)
                for k in requested:
                    match = next((c for c in available if attr(c)[2]==hues[k]), None)
                    if match:
                        assigned[k] = match
                        available.remove(match)
                if any(k not in assigned for k in requested):
                    continue
                assigned.update(zip((k for k in remaining if k not in hues),available))
                cs = [assigned[k] for k in levels]
                labs = [attr(c)[0] for c in cs]
                sep = min((math.dist(a,b) for a,b in itertools.combinations(labs,2)),default=.24)*100
                ratio = min(attr(c)[1] for c in cs)
                distinct = len({attr(c)[2] for c in cs}-{'gray'})
                hue_fit = sum(attr(c)[2] in preferred for c in cs)/len(cs)
                if preferred and not hue_fit:
                    continue
                peak = max(math.hypot(*lab[1:]) for lab in labs)
                score = (min(sep,22)*1.25 + hue_fit*44
                         - (max(0,peak-.115)*160 if tone=='muted' else 0) + (20 if spread=='multi' else 6)*distinct/len(cs)
                         - max(0,target-ratio)*18 - tone_cost(cs)*(130 if tone!='balanced' else 45)
                         + (7 if key==default and tone=='balanced' else 0))
                if screen:
                    distance = min(screen[pair] for pair in itertools.combinations(cs,2))
                    score += 3*min(distance,14)
                if best is None or score>best['score']:
                    best = dict(palette_id=key,score=score,mapping=dict(zip(levels,cs)),
                                contrast_min=round(ratio,2),oklab_min=round(sep,2) if len(cs)>1 else None,
                                hue_count=distinct,shown=[attr(c)[3] for c in cs])
            if best:
                if 'style_code' in p:
                    best.update(style_code=p['style_code'],style_name=p['label'],keywords=p['keywords'],use=p['use'],
                                adapted=list(best['mapping'].values())!=p['colors'][:len(levels)])
                    best['score']+=75*ranks.get(p['style_code'],0)
                best['score']=round(best['score'],3)
                candidates.append(best)
    if not candidates and 'hue_range' in prefs and 'hue_range' not in user:
        retry = choose(studio=studio,skip=skip,kind=kind, levels=levels, request=request, palette_id=palette_id, locked=locked, mark=mark,
                       background=background, alpha=alpha, preferences={k:v for k,v in prefs.items() if k!='hue_range'},
                       color_by=color_by,project_style=project_style,diagnose=diagnose,family=family)
        retry['warnings'].append('历史色相范围无法覆盖全部标签，已放宽此偏好')
        return retry
    if not candidates:
        raise ValueError('无色板同时满足类别数、色相与禁用条件。请指定标签色、拆分面板或放宽一项限制，禁止循环补色')
    if family and not pid and not fixed and not locked and not project:
        import color_history
        model = color_history.train(family,kind)
        if model:
            # With no current lock, a rejected exact recipe cannot silently reappear.
            past = color_history.entries(family,kind=kind,limit=None,include_avoided=True)
            def same_recipe(item, prior):
                return (item['palette_id']==prior.get('palette_id') and
                        item.get('mapping')==prior.get('mapping') and item.get('direction')==prior.get('direction'))
            candidates = [item for item in candidates if not any(
                row['rating']=='avoid' and same_recipe(item,row) for row in past)]
            if not candidates:
                raise ValueError('历史否决排除了本次唯一候选，请明确新的颜色条件')
            if not (user or ranks or avoid or hues or excluded or re.search(CVD,request,re.I)):
                liked = next((row for row in past if row['rating']=='prefer'
                                  and row.get('color_by')==color_by and row.get('mark')==mark
                                  and any(same_recipe(item,row) for item in candidates)),None)
                if liked:
                    favorite=liked['palette_id']
                    result['preferences_used']['candidate_id']=liked['id']
            # Re-rank only feasible recipes. Do not change label locks or scientific semantics.
            result['personal_ranking'] = {k:v for k,v in model.items() if k!='weights'}
            for item in candidates:
                item['personal_bonus']=color_history.bonus(model,dict(item,mark=mark))
                item['score']=round(item['score']+item['personal_bonus'],3)
    if favorite:
        matched = next((item for item in candidates if item['palette_id']==favorite.removeprefix('avoid/')), None)
        if not matched:
            warnings.append('本次已按数据和指令重选，历史色板不在候选中')
        elif favorite.startswith('avoid/'):
            if len(candidates)>1:
                candidates.remove(matched)
                result['preferences_used'][kind+'_palette'] = favorite
            else:
                warnings.append('唯一可用色板与历史排除偏好冲突，请核对后选用')
        elif re.search(CVD,request,re.I):
            favorite = None
        else:
            result['preferences_used'][kind+'_palette'] = favorite
            result['filters']['learned_palette_first'] = favorite
    candidates.sort(key=lambda x:(x['palette_id']!=favorite, -x['score']))
    if skip:
        candidates=[x for x in candidates if x['palette_id'] not in skip]
        if not candidates:
            raise ValueError('符合条件的方案已经看完，可以调整风格或放宽限制')
    if (kind=='categorical' and len(candidates)>2 and candidates[0].get('style_code')
            and not cvd and len(levels)>1 and (studio or ranks)):
        # Match the set and the leading pair. Keep the winner and all hard
        # constraints. Show one nearby set, then one alternative from a different family.
        base=candidates[0]
        collection=palettes[base['palette_id']]['collection']
        def vicinity(row):
            return [attr(c)[0] for c in row['mapping'].values()]
        def nearest(a,b):
            return sum(min(math.dist(c,d) for d in b) for c in a)/len(a)
        primary=vicinity(base)
        related=[]
        for row in candidates[1:]:
            if not row.get('style_code'):
                continue
            other=vicinity(row)
            lead=sum(math.dist(a,b) for a,b in zip(primary[:2],other[:2]))/2
            distance=.4*(nearest(primary,other)+nearest(other,primary))+.2*lead
            different=palettes[row['palette_id']]['collection']!=collection
            penalty=(max(0,target-row['contrast_min'])*.035 + max(0,8-row['oklab_min'])*.02)
            related.append((row,different,distance+penalty))
        if related:
            close=min(related,key=lambda x:x[2]+.015*x[1]-.0006*x[0]['score'])[0]
            selected=[close]
            contrast=[r for r in related if r[1] and r[0] is not close]
            if contrast:
                selected.append(min(contrast,key=lambda x:abs(x[2]-.115)-.0006*x[0]['score'])[0])
            for row,reason in zip(selected,('相近风格','换个风格')):
                row['alternative_reason']=reason
            candidates=[base,*selected,*[c for c in candidates[1:] if c not in selected]]
    result['feasible_palettes']=len(candidates)
    if kind=='categorical' and diagnose and len(levels)>1:
        for item in candidates[:3]:
            _diagnose(item,background,warnings)
        if cvd:
            result['filters']['cvd_pair_screen'] = bool(screen)
    winner = candidates[0]
    if kind=='categorical':
        if winner.get('adapted'):
            warnings.append('按标签或禁用色调整过，实际顺序或色值与样册有差别')
        if winner.get('style_code')=='B19':
            warnings.append('这是黑白打印预览，彩色交付须另核配色')
        if preferred and not preferred.issubset({attr(c)[2] for c in winner['mapping'].values()}):
            warnings.append('主色倾向只部分匹配，请核对标签或指定 HEX')
        if winner['contrast_min'] < target:
            warnings.append('透明度与背景使部分颜色偏淡，检查实际图元大小、轮廓或更换背景')
        if winner.get('cvd_min',100)<10:
            warnings.append('色觉模拟发现近似颜色，增加点形、线型或直接标注')
        if winner.get('oklab_min') is not None and winner['oklab_min']<8:
            warnings.append('类别最小色差偏小，考虑分面或冗余编码')
        if winner['palette_id'].startswith('cpnet-'):
            warnings.append('ColorPalettes.net CC BY-NC-ND 4.0，保留原顺序并核对非商业用途与署名')
    elif re.search(CVD,request,re.I):
        try:
            from palette_check import evaluate
            ramp = winner['stops']
            sampled = [attr(ramp[round(i*(len(ramp)-1)/16)])[3] for i in range(17)]
            report = evaluate(sampled, kind=kind, background=background)
            result['simulated_stops'] = {k:v['colors'] for k,v in report['views'].items()}
            warnings.append('色觉模拟仅抽取 17 个位置，仍需在成图核对明度顺序、中心与色标')
        except ImportError:
            warnings.append('未安装 colorspacious，未进行色觉模拟')
    winner.pop('shown',None)
    result.update(winner)
    result['selection_basis'] = ['指定色板' if pid else '按语义匹配色板', f'色调 {tone}']
    if kind=='categorical':
        result['selection_basis'].extend([f'锁定 {len(pins)} 个标签', f'彩色色相 {winner["hue_count"]} 种',
                                          f'背景最低对比度 {winner["contrast_min"]}'])
        if 'cvd_min' in winner:
            result['selection_basis'].append(f'模拟色觉最小 CAM02-UCS 距离 {winner["cvd_min"]}')
    else:
        result['selection_basis'].append(f'取 {winner["n_colors"]} 个色阶锚点，方向 {winner["direction"]}')
    result['alternatives']=[{k:v for k,v in item.items() if k not in ('shown','CAM02_UCS','stops')} for item in candidates[1:3]]
    result['warnings']=list(dict.fromkeys(warnings))
    return result


def add_arguments(ap):
    ap.add_argument('--kind', choices=KINDS)
    ap.add_argument('--levels', nargs='+')
    ap.add_argument('--color-by')
    ap.add_argument('--palette-id')
    ap.add_argument('--candidate',help='Explicit same-family candidate ID, applied by label')
    ap.add_argument('--project-style')
    ap.add_argument('--lock',action='append',default=[],metavar='LABEL=#RRGGBB')
    ap.add_argument('--mark',choices=MARKS)
    ap.add_argument('--background')
    ap.add_argument('--alpha',type=float,default=1)
    ap.add_argument('--limits',type=float,nargs=2)
    ap.add_argument('--center',type=float)
    ap.add_argument('--direction',type=int,choices=[1,-1])


def from_args(args, prefs):
    locks=dict(x.rsplit('=',1) for x in args.lock)
    if len(locks)!=len(args.lock):
        raise ValueError('同一标签只允许一个颜色锁')
    if args.candidate:
        from color_history import entries
        previous=next((row for row in entries(args.family,limit=None,include_avoided=True)
                       if row['id']==args.candidate),None)
        if not previous or previous['kind']!=(args.kind or 'categorical'):
            raise ValueError('指定候选不属于当前图族或色标类型')
        if previous.get('mark')=='unverified-swatches':
            raise ValueError('取样色需先明确标签含义，不能自动恢复语义')
        if previous.get('color_by') and args.color_by and previous['color_by']!=args.color_by:
            raise ValueError('候选所属颜色变量不符')
        key=previous.get('palette_id')
        if key in {p['id'] for p in _library(LIB.read_bytes())['palettes']}:
            if args.palette_id and args.palette_id!=key:
                raise ValueError('指定色板与候选冲突')
            args.palette_id=key
        if previous['kind']=='categorical':
            mapping=previous['mapping']
            if not args.levels or set(args.levels)-set(mapping):
                raise ValueError('候选未覆盖本图标签，请明确新类别的映射')
            locks={**{k:mapping[k] for k in args.levels},**locks}
        elif args.direction is None:
            args.direction=previous.get('direction')
    return choose(studio=getattr(args,'studio',False),skip=getattr(args,'skip',()),kind=args.kind or 'categorical',levels=args.levels or [],color_by=args.color_by,
                  request=args.request,palette_id=args.palette_id,locked=locks,
                  project_style=args.project_style,mark=args.mark or 'fill',background=args.background,
                  alpha=args.alpha,limits=args.limits,center=args.center,direction=args.direction,preferences=prefs,
                  family=None if getattr(args,'no_preferences',False) else args.family)


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    add_arguments(ap)
    ap.add_argument('--request',default='')
    ap.add_argument('--family')
    ap.add_argument('--task',help='Stable ID for candidate history; retries are not extra preferences')
    ap.add_argument('--no-preferences',action='store_true')
    ap.add_argument('--output',type=Path)
    ap.add_argument('--preview',type=Path,help='PNG comparison using synthetic data')
    args=ap.parse_args()
    try:
        from personal_style import snapshot
        args.family = args.family or {'stack':'composition','heatmap':'matrix'}.get(args.mark,'other')
        data=from_args(args,{} if args.no_preferences else snapshot(args.family)['defaults'])
        if args.preview:
            if args.preview==args.output or args.output and args.output.exists():
                raise ValueError('请使用不同且未占用的预览与 JSON 输出路径')
            from palette_preview import render
            render(data,args.preview)
            from color_history import remember
            data['candidate_ids']=remember(args.family,args.task,data,args.preview,comparison=True)
        raw=json.dumps(data,ensure_ascii=False,indent=2,allow_nan=False)
        if args.output:
            with args.output.open('x',encoding='utf-8') as f:
                f.write(raw+'\n')
        else:
            print(raw)
    except (OSError,ValueError,TypeError,ImportError,yaml.YAMLError) as exc:
        ap.error(str(exc))


if __name__=='__main__':
    main()
