"""Offline pixel-only, multi-scale visual mark suggestions. Never an analysis or pass/fail gate.

Run with --train NEW_DIR [--labels MANIFEST --gallery DIRECTORY] to fit a candidate.
Use --model path/to/layer-vision.npz on an image to inspect candidate scores.
Input labels are mark presence, not biological interpretation or panel count.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random

import numpy as np
from PIL import Image, ImageDraw, ImageOps

MODEL = Path(__file__).resolve().parents[1] / 'atlas/layer-vision.npz'
LABELS = ('tree','pie','bar','bubble','heatmap')
VERSION = 'layer-vision-2'
SEED = 12407
SIZE = 48
LIMITS = ('像素模型仅提示局部图元，无权判定生物学含义或绘图验收。'
          '聚类树与物种树、气泡与散点、色带与热图不能靠图形区分。'
          '小图元、重叠及环形图可能漏检或混淆。分数不是校准概率。')


def _draw(rng, kind):
    """Produce one positive patch or a chart-like distractor without gallery images."""
    im = Image.new('RGB',(144,144),'white')
    d = ImageDraw.Draw(im)
    n = rng.randint
    palette = [tuple(n(25,242) for _ in range(3)) for _ in range(n(2,8))]
    c = lambda: rng.choice(palette)
    edge = rng.choice(['#454545',None,None,'white'])
    a,b = n(0,32),n(0,24)
    w,h = n(84,144-a),n(85,144-b)
    r = n(1,3)
    count = n(4,18)
    if kind=='tree':
        shade = rng.choice(['#555555','#999999',c()])
        # Ordered binary splits, both rectangular and radial.
        radial = rng.random()<.4
        def point(x,y):
            theta = 5.9*y
            return ((72+69*x*math.cos(theta),72+69*x*math.sin(theta))
                    if radial else (a+w*x,b+h*y))
        def branch(x,left,right):
            y = (left+right)/2
            if right-left < 1/count:
                d.line((point(x,y),point(1,y)),shade,r)
                return
            split = (right-left)*rng.uniform(.35,.65)+left
            z = min(.95,x+rng.uniform(.07,.3))
            d.line((point(x,y),point(z,y)),shade,r)
            d.line((point(z,(left+split)/2),point(z,(right+split)/2)),shade,r)
            branch(z,left,split)
            branch(z,split,right)
        branch(.04,0,1)
    elif kind=='pie':
        m = rng.choice([1,1,1,2,3,4])
        for j in range(m):
            for k in range(m):
                x,y = (j+.5)*144/m,(k+.5)*144/m
                radius = n(27,67)/m
                rect = (x-radius,y-radius,x+radius,y+radius)
                start = n(0,359)
                for end in sorted([start+n(1,359) for _ in range(n(1,6))]+[start+360]):
                    d.pieslice(rect,start,end,fill=c(),outline=edge)
                    start = end
                if n(1,6)==1:
                    d.ellipse((x-radius*.5,y-radius*.5,x+radius*.5,y+radius*.5),fill='white')
    elif kind=='bar':
        bw = w/count * rng.uniform(.35,1)
        stacked = n(1,5)
        flat = n(1,4)==1
        for j in range(count):
            x = a+j*w/count
            maxh = h if flat else rng.uniform(.12,1)*h
            top = b+h
            for k in range(stacked):
                y = top-maxh/stacked
                d.rectangle((x,y,x+bw,top),fill=palette[k%len(palette)] if flat else c(),outline=edge)
                top = y
    elif kind=='bubble':
        grid = rng.choice((True,True,False))
        for j in range(count**2 if grid else n(12,250)):
            x,y = ((a+(j%count)*w/count,b+(j//count)*h/count) if grid
                   else (n(a,a+w),n(b,b+h)))
            radius = rng.uniform(.5,54/count if grid else 5)
            d.ellipse((x-radius,y-radius,x+radius,y+radius),fill=c(),outline=edge)
    elif kind=='heatmap':
        cols,rows = n(3,20),n(4,22)
        for i in range(rows):
            for j in range(cols):
                d.rectangle((a+w*j/cols,b+h*i/rows,a+w*(j+1)/cols,b+h*(i+1)/rows),c(),edge)
    else:
        for _ in range(n(0,8)):
            y = n(10,130)
            line = [(5+9*i, y+n(-12,12)) for i in range(16)]
            d.line(line,c(),r)
    if n(0,1):
        d.line([(a,b),(a,b+h),(a+w,b+h)],'#444444',1)
    for _ in range(rng.choice([0,1,3,6,9])):
        d.text((n(-12,133),n(0,140)),str(n(0,99999)),fill='#444444')
    return im.transpose(rng.choice((Image.Transpose.FLIP_LEFT_RIGHT,Image.Transpose.ROTATE_90,
                                    Image.Transpose.FLIP_TOP_BOTTOM,Image.Transpose.ROTATE_270)))


def _patch(im):
    return np.asarray(im.resize((SIZE,SIZE),Image.Resampling.LANCZOS),dtype=np.uint8)


def _features(raw):
    """Pooled unsigned gradient orientations, occupied area and chroma in a 3x3 grid."""
    x = np.asarray(raw,dtype=np.float32)/255
    gray = x.mean(axis=3)
    chroma = x.max(axis=3)-x.min(axis=3)
    dy,dx = np.gradient(gray,axis=(1,2))
    norm = np.hypot(dy,dx)
    bins = (np.rint(np.arctan2(dy,dx)*(8/np.pi)).astype(np.int32)%8)
    def pool(arr):
        return arr.reshape(len(x),3,16,3,16).mean(axis=(2,4)).reshape(len(x),9)
    hist = np.stack([pool(norm*(bins==k)) for k in range(8)],axis=2)
    hist /= (.004+hist.sum(axis=2,keepdims=True))
    maps = (1-gray,chroma,norm,(gray<.93).astype('f'),(chroma>.12).astype('f'))
    blocks = np.stack([pool(a) for a in maps],axis=2)
    # Averaging across blocks removes dependence on the corner where a legend sits.
    stats = np.concatenate((hist,blocks),axis=2)
    return np.concatenate((stats.reshape(len(x),-1),stats.mean(1),stats.std(1)),axis=1)


def _read(path):
    with Image.open(path) as src:
        if src.width*src.height>60_000_000 or min(src.size)<16:
            raise ValueError('请提供短边至少 16 像素、总像素不超过 6000 万的参考图')
        src.thumbnail((1536,1536))
        im = ImageOps.exif_transpose(src).convert('RGBA')
        bg = Image.new('RGB',im.size,'white')
        bg.paste(im,mask=im.getchannel('A'))
        return bg


def _tiles(im):
    w,h = im.size
    yield _patch(im)
    for frac in (1.,.58,.32):
        size = max(12,int(min(w,h)*frac))
        def positions(axis):
            return np.linspace(0,axis-size,min(10,1+math.ceil((axis-size)/(.65*size)))).astype(int)
        for y in positions(h):
            for x in positions(w):
                if w==h==size:
                    continue
                yield _patch(im.crop((x,y,x+size,y+size)))


def _forward(x,p):
    # Apple Accelerate may set spurious FP flags. Check actual logits explicitly.
    with np.errstate(divide='ignore',over='ignore',invalid='ignore'):
        h = np.maximum(0,np.dot(x,p['w1'])+p['b1'])
        z = np.maximum(0,np.dot(h,p['w2'])+p['b2'])
        a = np.dot(z,p['w3'])+p['b3']
    if not np.isfinite(a).all():
        raise ValueError('Nonfinite visual mark logits')
    e = np.exp(a-a.max(axis=1,keepdims=True))
    return h,z,e/e.sum(axis=1,keepdims=True)


def _transform(x,p):
    return np.clip((x-p['mean'])/p['scale'],-5,5)


def _disk_features(im):
    """Count compact islands and test whether colors persist radially like sectors."""
    im = im.copy()
    im.thumbnail((384,384))
    a = np.asarray(im,dtype='f')/255
    mask = (a.min(2)<.81)
    # Track adjacent rows of foreground runs. Text, shapes touching axes and
    # extreme aspect ratios are filtered before inspecting angular variation.
    boxes, rows = [], []
    for y, pixels in enumerate(mask):
        edges = np.flatnonzero(np.diff(np.pad(pixels,1))).reshape(-1,2).tolist()
        new = []
        k = 0
        for left,right in edges:
            while k<len(rows) and rows[k][1]<=left:
                k += 1
            index = len(boxes)
            boxes.append([left,y,right,y+1,index])
            for lo,hi,j in rows[k:]:
                if lo>=right:
                    break
                while j!=boxes[j][4]:
                    j = boxes[j][4]
                if j!=index:
                    boxes[j][4]=index
                    box = boxes[index]
                    box[:4] = [min(box[0],boxes[j][0]),min(box[1],boxes[j][1]),
                               max(box[2],boxes[j][2]),y+1]
            new.append((left,right,index))
        rows=new
    circles,sector,largest = 0,0,0.
    angles = np.arange(32)*(np.pi/16)
    for i,(l,t,r,b,j) in enumerate(boxes):
        w,h = r-l,b-t
        if i!=j or min(w,h)<5 or min(w,h)/max(w,h)<.79:
            continue
        piece = mask[t:b,l:r]
        if not .56<piece.mean()<.93:
            continue
        def ring(scale):
            x = np.minimum(w-1, ((1+scale*np.cos(angles))*w/2).astype(int))
            y = np.minimum(h-1, ((1+scale*np.sin(angles))*h/2).astype(int))
            return a[y+t,x+l]
        inner,outer=ring(.48),ring(.7)
        if (outer.min(1)<.84).mean()<.8:
            continue
        circles += 1
        spread = np.percentile(inner,90,axis=0)-np.percentile(inner,10,axis=0)
        if spread.max()>.2 and abs(inner-outer).mean()<.08:
            sector += 1
            largest = max(largest,max(w,h)/max(im.size))
    return np.array([math.log1p(circles),math.log1p(sector),largest,sector/max(circles,1)])


def _embedding(im,p):
    patches = list(_tiles(im))
    x = np.concatenate([_features(patches[k:k+72]) for k in range(0,len(patches),72)])
    _,latent,probs = _forward(_transform(x,p),p)
    # Rotation-insensitive summaries preserve local evidence in complex panels.
    local = np.column_stack([latent,x[:,-26:],probs])
    summary = [local[0],local.mean(0),local.std(0),local.max(0)]
    tiny = np.asarray(im.resize((144,144)),dtype='f')/255
    density = 1-tiny.min(axis=2)
    levels = np.linspace(.05,.8,5)
    for level in levels:
        binary = (density>level)
        features = [binary.mean()]
        for axis in (0,1):
            means = binary.mean(axis=axis)
            transitions = np.diff(binary,axis=axis).mean(axis=axis)
            features.extend([means.std(),means.max(),transitions.mean(),transitions.std()])
        summary.append(features)
    y,x = np.ogrid[-72:72,-72:72]
    distances = np.hypot(y,x).astype(int)
    radial = np.bincount(distances.ravel(),density.ravel())/np.bincount(distances.ravel())
    summary.extend([radial[:96].reshape(16,6).mean(1), _disk_features(im)])
    return np.concatenate([probs.mean(0)[:5], *summary])


def _kernel(x,centers):
    linear = x @ centers.T / x.shape[1]
    distance = (x*x).mean(1)[:,None]+(centers*centers).mean(1)-2*linear
    return 1+linear+np.exp(-distance*.65)


def _calibrate(x,target,p):
    # Supervised transfer: a multi-label kernel ridge head on real whole figures.
    p['origin'],p['spread'] = x.mean(0),x.std(0).clip(.001)
    centers = np.clip((x-p['origin'])/p['spread'],-3,3)
    gram = _kernel(centers,centers)
    inv = np.linalg.inv(gram+np.eye(len(x))*.22)
    weights = inv@target.astype(float)
    # Leave-one-out residuals of this fixed Gram matrix select operating points.
    held = target-weights/inv.diagonal()[:,None]
    thresholds=[]
    for i in range(len(LABELS)):
        if target[:,i].all() or not target[:,i].any():
            raise ValueError('Each mark needs positive and negative calibration images')
        options=[]
        for t in np.arange(.05,.91,.025):
            predicted = held[:,i]>=t
            tp = (predicted&target[:,i]).sum()
            f1 = 2*tp/(predicted.sum()+target[:,i].sum())
            options.append((f1,t))
        thresholds.append(max(options)[1])
    p.update(centers=centers,weights=weights,threshold=np.array(thresholds))


def _scores(x,p):
    if 'centers' not in p:
        return x[:,:5]
    norm = np.clip((x-p['origin'])/p['spread'],-3,3)
    return np.clip(_kernel(norm,p['centers'])@p['weights'],0,1)


def predict(path, model=MODEL):
    """Only decoded pixels reach the network. Scores rank suggestions for manual review."""
    im = _read(path)
    with np.load(model,allow_pickle=False) as archive:
        p = dict(archive)
    meta = json.loads(str(p['meta']))
    if meta['version']!=VERSION or meta['labels']!=list(LABELS):
        raise ValueError('图层模型版本或类别不匹配')
    if any(not np.isfinite(v).all() for k,v in p.items() if k!='meta'):
        raise ValueError('Invalid layer weights')
    blank = all(hi-lo<5 for lo,hi in im.getextrema())
    scores = np.zeros(len(LABELS)) if blank else _scores(_embedding(im,p)[None,:],p)[0]
    if not np.isfinite(scores).all():
        raise ValueError('Invalid layer output')
    return dict(model=VERSION,advisory_only=True,render_authorized=False,
                candidates=[key for key,s,t in zip(LABELS,scores,p['threshold']) if s>=t],
                scores={k:round(float(v),5) for k,v in zip(LABELS,scores)},
                thresholds={k:round(float(v),5) for k,v in zip(LABELS,p['threshold'])},
                limitations=LIMITS)


def _fit(seed,steps):
    rng = random.Random(seed)
    rand = np.random.default_rng(seed)
    kinds = (*LABELS,'other')
    def examples(n):
        y = np.arange(n)%len(kinds)
        x = np.concatenate([_features([_patch(_draw(rng,kinds[j])) for j in y[k:k+72]])
                            for k in range(0,n,72)])
        return x,y
    x,y = examples(4320)
    valid,truth = examples(720)
    p = {}
    for i,(src,dst) in enumerate(((x.shape[1],96),(96,48),(48,len(kinds))),1):
        p['w'+str(i)] = (rand.normal(size=(src,dst))*math.sqrt(2/src)).astype('f')
        p['b'+str(i)] = np.zeros(dst,'f')
    m,v = ({k:np.zeros_like(a) for k,a in p.items()} for _ in range(2))
    p.update(mean=x.mean(0),scale=x.std(0).clip(.005))
    x,valid = _transform(x,p),_transform(valid,p)
    log = []
    for step in range(steps+1):
        if step:
            ix = rand.integers(len(y),size=96)
            a = x[ix]
            h,z,e = _forward(a,p)
            e[np.arange(len(ix)),y[ix]] -= 1
            e /= len(ix)
            dz = (e@p['w3'].T)*(z>0)
            dh = (dz@p['w2'].T)*(h>0)
            gradients = dict(w1=a.T@dh,b1=dh.sum(0),w2=h.T@dz,b2=dz.sum(0),w3=z.T@e,b3=e.sum(0))
            for k,g in gradients.items():
                m[k]=.9*m[k]+.1*g
                v[k]=.999*v[k]+.001*g*g
                p[k]-=.0015*m[k]/(1-.9**step)/(np.sqrt(v[k]/(1-.999**step))+1e-8)
        if step in (0,50,200,500,1000,steps):
            pred = _forward(valid,p)[2].argmax(1)
            log.append(dict(step=step,correct=int((pred==truth).sum()),total=len(truth)))
    return p,log


def _metrics(pred,target):
    tp = (pred & target).sum(0)
    fp = (pred & ~target).sum(0)
    fn = (~pred & target).sum(0)
    def score(t,f,n):
        return dict(tp=int(t),fp=int(f),fn=int(n),f1=round(float(2*t/max(1,2*t+f+n)),4))
    return dict(images=len(target),exact=int(np.all(pred==target,axis=1).sum()),
                micro=score(tp.sum(),fp.sum(),fn.sum()),
                by_mark={k:score(*v) for k,v in zip(LABELS,zip(tp,fp,fn))})


def _gallery(manifest,root,p,split):
    examples = [r for r in manifest if r['split']==split]
    if not examples:
        raise ValueError('Missing gallery split '+split)
    scores = []
    for r in examples:
        path = (root/r['image']).resolve(strict=True)
        if not path.is_relative_to(root) or hashlib.sha256(path.read_bytes()).hexdigest()!=r['sha256']:
            raise ValueError('Unbound gallery image')
        scores.append(_embedding(_read(path),p))
    y = np.array([[k in r['marks'] for k in LABELS] for r in examples])
    return np.stack(scores),y


def train(out, labels=None, gallery=None, steps=1200):
    if not 1<=steps<=10000 or bool(labels)!=bool(gallery):
        raise ValueError('Provide a valid step count and both or neither gallery inputs')
    out.mkdir(parents=True,exist_ok=False)
    p,records = _fit(SEED,steps)
    meta = dict(version=VERSION,labels=LABELS,seed=SEED,optimizer='Adam',steps=steps,
                patch='48x48 RGB',layers=[143,96,48,6],synthetic_n=4320,batch=96,
                synthetic_validation=records,calibration='default')
    p['threshold']=np.full(len(LABELS),.45)
    if labels:
        items = json.loads(labels.read_bytes())['records']
        if len({r['sha256'] for r in items})!=len(items):
            raise ValueError('Duplicate calibration/test image')
        gallery = gallery.resolve(strict=True)
        x,y = _gallery(items,gallery,p,'calibrate')
        _calibrate(x,y,p)
        meta.update(calibration=len(y),manifest_sha256=hashlib.sha256(labels.read_bytes()).hexdigest())
    p['meta'] = np.array(json.dumps(meta,sort_keys=True))
    model = out/'layer-vision.npz'
    np.savez_compressed(model,**p)
    report = dict(meta,thresholds=p['threshold'].tolist(),
                  model_sha256=hashlib.sha256(model.read_bytes()).hexdigest())
    if labels:
        scores,target = _gallery(items,gallery,p,'test')
        chosen = _scores(scores,p)>=p['threshold']
        report['gallery_test'] = _metrics(chosen,target)
        if any(r['split']=='transfer' for r in items):
            tx,ty = _gallery(items,gallery,p,'transfer')
            labels = _scores(tx,p)>=p['threshold']
            report['transfer'] = _metrics(labels,ty)
            report['transfer_rows'] = [dict(id=r['id'], expected=r['marks'],
                predicted=[k for k,v in zip(LABELS,row) if v])
                for r,row in zip([r for r in items if r['split']=='transfer'],labels)]
    (out/'evaluation.json').write_text(json.dumps(report,indent=2)+'\n')
    return report


if __name__=='__main__':
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('image',nargs='?',type=Path)
    ap.add_argument('--model',type=Path,default=MODEL)
    ap.add_argument('--train',type=Path)
    ap.add_argument('--labels',type=Path)
    ap.add_argument('--gallery',type=Path)
    ap.add_argument('--steps',type=int,default=1200)
    a = ap.parse_args()
    if bool(a.image)==bool(a.train):
        ap.error('Choose either a reference image or --train NEW_DIR')
    result = train(a.train,a.labels,a.gallery,a.steps) if a.train else predict(a.image,a.model)
    print(json.dumps(result,ensure_ascii=False,indent=2))
