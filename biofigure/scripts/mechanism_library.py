"""Local composition retrieval. No paper text or artwork is sent to an image model."""
import argparse
import csv
from collections import Counter
import hashlib
import json
from pathlib import Path
import re

import figure_intent as intent

ROOT = Path(__file__).resolve().parents[1]
REF = ROOT / 'skills/biofigure-mechanism/references'
GA = ROOT / 'references/graphical-abstracts.json'
MODEL = REF / 'intent.json'
ART = ROOT.parent / 'docs/reproductions'
LAYOUTS = json.loads((REF/'compositions.json').read_text(encoding='utf8'))
FAMILY = 'schematic-mechanism'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def library():
    cases = {r['id']: r for r in json.loads(GA.read_bytes())['cases']}
    with (REF/'lessons.tsv').open(encoding='utf8') as f:
        lessons = list(csv.DictReader(f, delimiter='\t'))
    if len({r['case'] for r in lessons}) != len(lessons):
        raise ValueError('重复的机制图案例')
    for row in lessons:
        key = row['case']
        if key not in cases or row['layout'] not in LAYOUTS:
            raise ValueError('未知案例或版式 '+key)
        cases[key].update(row)
    return {k:v for k,v in cases.items() if 'layout' in v}


def fingerprint(gray):
    """768 bits of local contrast for identifying a re-export, with no biological semantics."""
    from PIL import Image
    grid=gray.resize((17,17),Image.Resampling.BOX).load()
    bits=0
    for y in range(16):
        for x in range(16):
            p=grid[x,y]
            bits=(bits<<3) | ((p<210)<<2) | ((p-grid[x+1,y]>4)<<1) | (p-grid[x,y+1]>4)
    return bits


def inspect_image(path,signature=False):
    """Report landmarks for a subsequent visual read, never infer a pathway from pixels."""
    from PIL import Image, ImageOps
    with Image.open(path) as src:
        if min(src.size) < 16 or src.width*src.height > 60_000_000:
            raise ValueError('参考小图或分块需要满足短边 ≥16 像素且总像素 ≤6000 万')
        im = ImageOps.exif_transpose(src)
        w,h = im.size
        rgba = im.convert('RGBA')
        white = Image.new('RGB',im.size,'white')
        white.paste(rgba,mask=rgba.getchannel('A'))
        gray = white.convert('L')
        ink = gray.point(lambda p: 255 if p < 224 else 0)
        cells = []
        for r in range(3):
            row = []
            for c in range(3):
                tile = ink.crop((c*w//3,r*h//3,(c+1)*w//3,(r+1)*h//3))
                row.append(round(tile.histogram()[255]/(tile.width*tile.height),3))
            cells.append(row)
        stats=dict(sha256=digest(path),pixels=[w,h],ink_3x3=cells,
                   bounds=list(ink.getbbox() or ()),read_order='top down, left to right. Dark fraction on white only.')
        if signature:
            stats['signature']=fingerprint(gray)
        return stats


def assets(row, include_editable=False):
    """An exact ID resolves only hash-matched local material. Standalone Skills may lack the archive."""
    paths = {}
    def check(kind, path, expected):
        if path.is_file() and expected and digest(path)==expected:
            paths[kind]=str(path.resolve())
    check('original',ART/'graphical-abstract-assets'/row['local_file'],row['sha256'])
    index=ART/'graphical-abstract-vectors.json'
    if include_editable and index.is_file():
        pair=json.loads(index.read_bytes())['cases'].get(row['id'],{})
        for kind in ('svg','pptx'):
            if kind in pair:
                check(kind,ART/pair[kind],pair.get('sha256' if kind=='svg' else 'pptx_sha256'))
    return paths


def originals(cases):
    """Read only verified local originals. An installation without art still supports text queries."""
    from PIL import Image
    index={}
    for key,row in cases.items():
        path=assets(row).get('original')
        if path:
            with Image.open(path) as src:
                index[key]=fingerprint(src.convert('L'))
    return index


def near_duplicate(bits,index):
    scores=sorted([((bits&v).bit_count()/max(1,(bits|v).bit_count()),key)
                   for key,v in index.items()],reverse=True)
    if len(scores)<2:
        return None
    score,key=scores[0]
    gap=score-scores[1][0]
    if score>=.55 and gap>=.05:
        return dict(id=key,similarity=round(score,3),margin=round(gap,3),requires_visual_confirmation=True)


def rank(text,model):
    tokens = intent._features(text)
    hit = intent._decision(model,tokens)
    scores = dict.fromkeys(LAYOUTS,0.)
    if hit:
        scores[hit['category']] = hit['score']
    for k,pat in LAYOUTS.items():
        scores[k] += len(set(re.findall(pat['cues'],text.casefold())))
    return sorted((k for k,n in scores.items() if n>=.32),key=scores.get,reverse=True),hit


def recommend(text,case=None,images=(),no_search=False,layout=None):
    cases=library() if case or not no_search else {}
    if case and case not in cases:
        raise ValueError('没有此 GA 编号，不能替换为其他参考 '+case)
    photos=[]
    match=bool(images and not case and not no_search)
    known={r['sha256']:key for key,r in cases.items()} if match else {}
    vectors=ART/'graphical-abstract-vectors.json'
    if match and vectors.is_file():
        for key,pair in json.loads(vectors.read_bytes())['cases'].items():
            if key in cases:
                known.update({pair[f]:key for f in ('sha256','pptx_sha256') if pair.get(f)})
    index=None
    for path in images:
        if path.suffix.lower() in ('.pdf','.svg','.pptx','.drawio'):
            info=dict(sha256=digest(path),needs_rendered_preview=True)
        else:
            info=inspect_image(path,signature=match)
        bits=info.pop('signature',0)
        exact=known.get(info['sha256'])
        if bits and not exact:
            if index is None:
                index=originals(cases)
            candidate=near_duplicate(bits,index)
            if candidate:
                info['tentative_match']=candidate
        photos.append(dict(path=str(path.resolve()),**info,exact_id=exact))
    if not case and len(photos)==1 and photos[0]['exact_id']:
        case=photos[0]['exact_id']
    model=json.loads(MODEL.read_bytes()) if MODEL.is_file() else None
    order,hit=rank(text,model or {'labels':[],'weights':{}})
    picked=layout or (cases[case]['layout'] if case else next(iter(order),None))
    refs=[]
    if case:
        refs=[cases[case]]
    elif not images and not no_search and picked:
        # Lessons may cover any licensed source. Only explicit CC BY cards enter automatic previews.
        query=set(intent._features(text))
        def relevance(row):
            words=set(intent._features(' '.join([row['brief'],row['en'],row['title'],*row['tags']])))
            return (row['layout']==picked,len(query & words)/max(1,len(query | words)))
        rows=[r for r in cases.values() if '/licenses/by/4.0/' in str(r.get('license'))
              and r['layout'] in [picked,*order[:2]]]
        refs=sorted(rows,key=relevance,reverse=True)[:3]
    studies=[] if (case or images or no_search or not picked) else [
        s for s in json.loads((REF/'studies.json').read_bytes())['cases'] if s['layout']==picked][:2]
    return dict(layout=picked,guide=LAYOUTS.get(picked),text_hint=hit,
                alternatives=[k for k in order if k!=picked][:2],images=photos,
                references=[dict(id=r['id'],title=r['title'],lesson=r['lesson'],doi=r['doi'],
                                 license=r.get('license'),files=assets(r,bool(case))) for r in refs],
                studies=studies,manual_review=True)


def train():
    """Fit on the local bilingual annotations. Hold out entire papers, including both languages."""
    rows=list(library().values())
    def examples(r):
        return [(intent._features(s),r['layout']) for s in (r['brief'],r['en'],r['title']+' '+' '.join(r['tags']),r['lesson'])]
    train_rows=[examples(r) for r in rows]
    metrics=Counter()
    for doi in sorted({r['doi'].casefold() for r in rows}):
        trainset=[pair for i,r in enumerate(rows) if r['doi'].casefold()!=doi for pair in train_rows[i]]
        model=intent._fit(trainset)
        majority=Counter(label for _,label in trainset).most_common(1)[0][0]
        nearest=[(set(features),label) for features,label in trainset]
        for row in rows:
            if row['doi'].casefold()!=doi:
                continue
            for lang in ['brief','en']:
                text,truth=row[lang],row['layout']
                order,hit=rank(text,model)
                metrics['queries']+=1
                metrics['nearest']+=intent._nearest(intent._features(text),nearest,majority)==truth
                metrics['classifier']+=bool(hit and hit['category']==truth)
                metrics['suggested']+=bool(order and order[0]==truth)
                metrics['abstained']+=not order
    model=intent._fit([p for batch in train_rows for p in batch])
    model['scope']='Local composition suggestion only. Scores are uncalibrated. No image model fine tuning.'
    model['papers']=len({r['doi'].casefold() for r in rows})
    model['annotated_cases']=len(rows)
    model['leave_doi_out']=dict(metrics)
    model['training_files']={p.name:digest(p) for p in [GA,REF/'lessons.tsv',REF/'compositions.json']}
    return model


if __name__=='__main__':
    parser=argparse.ArgumentParser(description='Fit a candidate mechanism layout classifier from local annotations.')
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args()
    model=train()
    with args.output.open('x',encoding='utf8') as f:
        json.dump(model,f,ensure_ascii=False,sort_keys=True,separators=(',',':'))
        f.write('\n')
    print(json.dumps({k:v for k,v in model.items() if k!='weights'}))
