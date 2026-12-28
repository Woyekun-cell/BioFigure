"""Private candidate history. Render observations and explicit preference votes are separate."""
from contextlib import closing
import hashlib
import json
import math
import os
from pathlib import Path
import sqlite3
import sys

from personal_style import default_path

RATINGS = ('prefer','avoid','revise','neutral')


def location(profile=None):
    profile = Path(profile or default_path()).expanduser()
    return profile.with_name(profile.name+'.colors.sqlite')


def _open(profile=None, *, create=False):
    path = location(profile)
    if create:
        path.parent.mkdir(parents=True,exist_ok=True)
        db = sqlite3.connect(path,timeout=8)
        db.executescript("""
          CREATE TABLE IF NOT EXISTS candidates (
            id TEXT PRIMARY KEY, family TEXT NOT NULL, recipe TEXT NOT NULL);
          CREATE INDEX IF NOT EXISTS by_family ON candidates(family);
          CREATE TABLE IF NOT EXISTS observed (
            seq INTEGER PRIMARY KEY, id TEXT NOT NULL, task TEXT NOT NULL, artifact TEXT NOT NULL,
            UNIQUE(id,task,artifact));
          CREATE TABLE IF NOT EXISTS votes (
            seq INTEGER PRIMARY KEY, id TEXT NOT NULL, task TEXT NOT NULL, rating TEXT NOT NULL,
            UNIQUE(id,task));
        """)
    else:
        db = sqlite3.connect(path.resolve().as_uri()+'?mode=ro',uri=True,timeout=3)
    db.row_factory = sqlite3.Row
    return db


def _hash(text):
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def _recipe(decision):
    from palette_select import color, KINDS
    decision=decision.get('palette_decision',decision)
    recipe={k:decision[k] for k in ('kind','palette_id','color_by','mark','background','alpha',
                                     'stack_outline','direction','endpoints','library_sha256','scale_sha256') if k in decision}
    if recipe.get('kind') not in KINDS:
        raise ValueError('候选需要注明分类、顺序或发散色标')
    if recipe['kind']=='categorical':
        mapping=decision.get('mapping')
        if not isinstance(mapping,dict) or not mapping or not all(isinstance(k,str) and k for k in mapping):
            raise ValueError('候选需给出实际标签与颜色')
        recipe['mapping']={k:color(v) for k,v in mapping.items()}
    elif not recipe.get('palette_id'):
        raise ValueError('连续候选需要色板 ID')
    if 'endpoints' in recipe:
        recipe['endpoints']=[color(v) for v in recipe['endpoints']]
    return recipe


def observe(family, task, decision, artifact, *, profile=None, comparison=False):
    """Store recipes and provenance hashes only. A retry never adds a vote."""
    if os.getenv('BIOFIGURE_COLOR_HISTORY','').lower()=='off':
        return []
    if not family or not family.strip():
        raise ValueError('需要图族')
    from PIL import Image
    path=Path(artifact)
    with Image.open(path) as image:
        image.verify()
    sha=hashlib.sha256(path.read_bytes()).hexdigest()
    parent=decision.get('palette_decision',decision)
    options=[parent]
    if comparison:
        options.extend({**parent,**item} for item in parent.get('alternatives',[]))
    normalized=[json.dumps(_recipe(x),ensure_ascii=False,sort_keys=True,separators=(',',':'),allow_nan=False)
                for x in options]
    ids=[]
    with closing(_open(profile,create=True)) as db, db:
        for raw in normalized:
            key=_hash(family+'\0'+raw)[:20]
            db.execute('INSERT OR IGNORE INTO candidates VALUES(?,?,?)',(key,family,raw))
            db.execute('INSERT OR IGNORE INTO observed(id,task,artifact) VALUES(?,?,?)',
                       (key,_hash(str(task or sha)),sha))
            ids.append(key)
    return ids


def remember(*args, **kwargs):
    """History must never change a scientific or visual pass/fail decision."""
    try:
        return observe(*args,**kwargs)
    except (OSError,ValueError,TypeError,sqlite3.Error) as exc:
        print('BioFigure 配色候选未写入 '+str(exc),file=sys.stderr)
        return []


def rate(family, task, key, rating, *, profile=None):
    if os.getenv('BIOFIGURE_COLOR_HISTORY','').lower()=='off':
        raise ValueError('个人配色记录已关闭')
    if rating not in RATINGS or not task.strip() or not location(profile).is_file():
        raise ValueError('请用有效的任务 ID、候选 ID 和评价')
    with closing(_open(profile,create=True)) as db, db:
        if not db.execute('SELECT 1 FROM candidates WHERE id=? AND family=?',(key,family)).fetchone():
            raise ValueError('当前图族中没有该候选')
        db.execute('DELETE FROM votes WHERE id=? AND task=?',(key,_hash(task)))
        if rating!='neutral':
            db.execute('INSERT INTO votes(id,task,rating) VALUES(?,?,?)',(key,_hash(task),rating))
    return {'id':key,'family':family,'rating':rating,'accepted_artifact':False}


def entries(family, profile=None, *, kind=None, limit=6, include_avoided=False):
    if not family or not location(profile).is_file() or os.getenv('BIOFIGURE_COLOR_HISTORY','').lower()=='off':
        return []
    result=[]
    with closing(_open(profile)) as db:
        rows=db.execute("""SELECT c.id,c.recipe,COUNT(DISTINCT o.task) AS tasks,
            COALESCE((SELECT rating FROM votes WHERE id=c.id ORDER BY seq DESC LIMIT 1),'candidate') AS rating
            FROM candidates c JOIN observed o ON o.id=c.id WHERE c.family=?
            GROUP BY c.id ORDER BY MAX(o.seq) DESC""",(family,))
        for row in rows:
            recipe=json.loads(row['recipe'])
            if kind and recipe['kind']!=kind or not include_avoided and row['rating']=='avoid':
                continue
            result.append(dict(id=row['id'],tasks=row['tasks'],rating=row['rating'],**recipe))
    order={'prefer':0,'candidate':1,'revise':2,'avoid':3}
    result.sort(key=lambda x:order[x['rating']])
    return result[:limit]


def _features(recipe):
    from palette_select import _attributes
    features={'scheme/'+recipe.get('palette_id','custom'):1.0, 'mark/'+str(recipe.get('mark')):.35}
    mapping=recipe.get('mapping',{})
    for c in mapping.values():
        lab,_,hue,_=_attributes(c,'#FFFFFF',1.)
        for f in ('hue/'+hue,'light/'+str(round(5*lab[0])),'chroma/'+str(round(math.hypot(*lab[1:])*12))):
            features[f]=features.get(f,0)+1/len(mapping)
    return features


def train(family, kind, profile=None):
    """Fit a tiny regularized logistic ranker from explicit votes. No implicit positives."""
    if not family or not location(profile).is_file() or os.getenv('BIOFIGURE_COLOR_HISTORY','').lower()=='off':
        return None
    samples=[]
    with closing(_open(profile)) as db:
        for row in db.execute("""SELECT c.recipe,v.rating FROM candidates c JOIN votes v ON c.id=v.id
                WHERE c.family=? AND v.rating IN ('prefer','avoid') ORDER BY v.seq DESC LIMIT 128""",(family,)):
            recipe=json.loads(row['recipe'])
            if recipe['kind']==kind:
                samples.append((_features(recipe),int(row['rating']=='prefer')))
    if not samples:
        return None
    weights={}
    losses=[]
    for epoch in range(8):
        loss=0.
        for features,target in reversed(samples):
            pred=1/(1+math.exp(-sum(weights.get(f,0)*v for f,v in features.items())))
            loss-=math.log(max(1e-12,pred if target else 1-pred))
            for f,v in features.items():
                weights[f]=.995*weights.get(f,0)+.24*(target-pred)*v
        losses.append(round(loss/len(samples),5))
    return dict(weights=weights,feedback_count=len(samples),epochs=len(losses),training_loss=losses)


def bonus(model, recipe):
    if not model:
        return 0.
    return round(8*math.tanh(sum(model['weights'].get(f,0)*v for f,v in _features(recipe).items())),3)


def rendered_recipe(path, spec):
    """Prefer verified semantic labels. Unlabelled swatches never invent data roles."""
    from PIL import Image
    from collections import Counter
    import re
    with Image.open(path) as im:
        im.thumbnail((1200,1200))
        rgb=im.convert('RGB')
        counts=Counter(rgb.get_flattened_data() if hasattr(rgb,'get_flattened_data') else rgb.getdata())
    visible={'#%02X%02X%02X'%c for c,n in counts.items() if n>=3}
    contract=spec.get('project_style_contract',{})
    raw=contract.get('semantic_colors',{})
    mapping={}
    def collect(values,prefix=''):
        for key,value in values.items():
            if isinstance(value,dict):
                collect(value,prefix+str(key)+'/')
            elif isinstance(value,str) and re.fullmatch(r'#[0-9A-Fa-f]{6}',value) and value.upper() in visible:
                mapping[prefix+str(key)]=value.upper()
    if isinstance(raw,dict):
        collect(raw)
    if mapping:
        return dict(kind='categorical',mapping=mapping,palette_id=contract.get('palette_id') or 'custom',mark='declared')
    swatches=[]
    for rgb,n in counts.most_common(180):
        if n<5 or max(rgb)-min(rgb)<24 or any(math.dist(rgb,c)<30 for c in swatches):
            continue
        swatches.append(rgb)
        if len(swatches)==8:
            break
    if not swatches:
        return None
    return dict(kind='categorical',palette_id='sampled',mark='unverified-swatches',
                mapping={f'swatch-{i+1}':'#%02X%02X%02X'%c for i,c in enumerate(swatches)})


def remember_render(family,task,path,spec,decision=None):
    if os.getenv('BIOFIGURE_COLOR_HISTORY','').lower()=='off':
        return []
    try:
        recipe=decision or rendered_recipe(path,spec)
        return remember(family,task,recipe,path) if recipe else []
    except (OSError,ValueError,TypeError,sqlite3.Error) as exc:
        print('BioFigure 未能提取本次候选色 '+str(exc),file=sys.stderr)
        return []
