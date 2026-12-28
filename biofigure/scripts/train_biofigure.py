"""Offline, source-disjoint training. Run via biofigure agent train --gallery ... --output NEW_DIR."""
from collections import Counter
import hashlib
import json
from pathlib import Path
import sys

import numpy as np
import yaml

import analysis_policy as policy
import biofigure_model as net
from table_signature import source

STEPS = (0, 1, 25, 75, 150, 300, 600, 900, 1200)
WIDTH, BATCH, SEED = 72, 64, 2718
PANEL_STEPS = STEPS + (1600, 2000, 2400, 3000, 3600)
PANEL_WIDTH, PANEL_BATCH, PANEL_RATE = 192, 96, .0015


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def merge_tables(groups):
    """Inputs reused across papers, titles or methods must stay in one split."""
    parent = list(range(len(groups)))
    def root(n):
        while parent[n] != n:
            parent[n] = parent[parent[n]]
            n = parent[n]
        return n
    owner = {}
    for i,group in enumerate(groups):
        for row in group:
            for key in row.get('verified_tables',()):
                parent[root(i)] = root(owner.setdefault(key,i))
    merged = {}
    for i,group in enumerate(groups):
        merged.setdefault(root(i),[]).extend(group)
    return list(merged.values())


def partition(groups):
    # Allocate entire connected components before fitting vocabulary or parameters.
    # Deal large groups first, balancing card counts by requested split proportions.
    splits = [[],[],[]]
    counts = np.zeros(3)
    for group in sorted(groups, key=lambda g:(-len(g),hashlib.sha256(g[0]['id'].encode()).hexdigest())):
        k = int(np.argmin(counts / [7,1.5,1.5]))
        counts[k] += len(group)
        splits[k].append(group)
    return splits


def collect(gallery,cycle=3):
    from biofigure_examples import (requests, edits, variations, practice, compositions,
                                    gallery_views, panel_workflow, PANEL_VALIDATION)
    if cycle not in (1,2,3):
        raise ValueError('unknown training cycle')
    def chart(ctx):
        return net.encode(ctx,True,panels=cycle==3)
    groups, stats = policy._sources(gallery)
    for group in groups:
        for row in group:
            row['signature'], row['verified_tables'] = source(row,gallery.parent)
    groups = merge_tables(groups)
    splits = partition(groups)
    contract = yaml.safe_load((net.ROOT/'static/core/execution-contract.yaml').read_bytes())
    failures = contract['layout_quality']['CP3_and_CP4_hard_failures']
    stats.update(gallery_sha256=digest(gallery), seed=SEED, cycle=cycle, splits=[], shared_input_hashes=0,
                 value_profiles=sum(bool(r['signature']) for g in groups for r in g))
    if not stats['value_profiles']:
        raise ValueError('需要有本机已核对的成图与数据表')
    used = set()
    results = []
    for part,split in enumerate(splits):
        hashes = {h for g in split for r in g for h in r['verified_tables']}
        if used & hashes:
            raise ValueError('repeated source table in evaluation')
        used |= hashes
        rows = [row for group in split for row in group]
        stats['splits'].append(dict(groups=len(split),tables=len(hashes),cards=sum('category' in r for r in rows),
                                    multi_cards=sum(r.get('category')=='multi' for r in rows),
                                    patterns=sum('category' not in r for r in rows),
                                    manifest=sorted(r['id'] for r in rows)))
        data = []
        gallery_extra = 0
        for row in rows:
            seed = int(hashlib.sha256(row['id'].encode()).hexdigest()[:8],16)
            for ctx, actions in policy._examples(row,seed,part!=0,failures):
                if row['columns'] and ctx['data'].get('columns') == row['columns']:
                    ctx['signature'] = row['signature']
                data.append((net.encode(ctx), (None,*actions),'workflow'))
            if 'category' not in row:
                continue
            # Evaluate one Chinese description per card. Additional views train only.
            views = [('intro','zh')]
            if not part:
                views += [('intro','en'),('chart','zh'),('chart','en'),('table','')]
            for field,lang in views:
                text = (row.get(field) or {}).get(lang,'')
                if not text and field!='table':
                    continue
                ctx = dict(request=text, data={'columns':row['columns']}, signature=row['signature'])
                data.append((chart(ctx), (row['category'],None,None,None,None),'chart'))
                if not part and text:
                    data.append((chart(dict(request=text)), (row['category'],None,None,None,None),'chart'))
            if cycle==3 and not part:
                for q,label in gallery_views(row['chart'],row['category']):
                    ctx = dict(request=q,data={'columns':row['columns']},signature=row['signature'])
                    data.append((chart(ctx), (label,None,None,None,None),'chart'))
                    gallery_extra += 1
        if not part:
            extra = [(chart(dict(request=q)),(label,None,None,None,None),'chart') for q,label in requests()]
            extra.extend((net.encode(ctx),(None,*actions),'workflow') for ctx,actions in edits())
            if cycle>=2:
                extra.extend((chart(dict(request=q)),(label,None,None,None,None),'chart') for q,label in variations())
                extra.extend((net.encode(ctx),(None,*actions),'workflow') for ctx,actions in practice())
            if cycle==3:
                pairs = list(compositions())
                actions_ = list(panel_workflow())
                positives = sum(label=='multi' for q,label in pairs)
                stats['panel_extra_before_dedup'] = dict(multi=positives,single=len(pairs)-positives,
                                                         gallery_views=gallery_extra,workflow=len(actions_))
                extra.extend((chart(dict(request=q)),(label,None,None,None,None),'chart') for q,label in pairs)
                extra.extend((net.encode(ctx),(None,*actions),'workflow') for ctx,actions in actions_)
            stats['synthetic_extra_before_dedup'] = len(extra)+gallery_extra
            data.extend(extra)
        results.append(data)
    if cycle==3:
        stats['panel_validation'] = dict(requests=len(PANEL_VALIDATION))
        results.append([(chart(dict(request=q)),(label,None,None,None,None),'chart')
                        for label,q in PANEL_VALIDATION])
    return results,stats


def matrices(samples,stats):
    counts = Counter(k for x,_,_ in samples[0] for k in x)
    features = sorted(k for k,n in counts.items() if n>=2)
    index = {k:i for i,k in enumerate(features)}
    labels = [sorted(set(y[j] for _,y,_ in samples[0] if y[j])) for j in range(len(net.HEADS))]
    seen = set()
    arrays = []
    for part,data in enumerate(samples):
        by_key = {}
        collisions = set()
        for x,y,kind in data:
            v = net.vector(x,index)
            key = hashlib.sha256(v).digest()  # retain only digests of previous dense vectors
            if key in seen:
                continue
            if key in by_key and by_key[key][1]!=y:
                collisions.add(key)
            by_key[key]=(v,y,kind)
        # Exclude conflicting targets in every partition, never keep whichever came last.
        seen.update(by_key)
        for key in collisions:
            del by_key[key]
        xrows = list(by_key.values())
        info = stats['splits'][part] if part<3 else stats['panel_validation']
        info.update(examples=len(xrows),chart=sum(k=='chart' for v,y,k in xrows),
            workflow=sum(k=='workflow' for v,y,k in xrows),multi=sum(y[0]=='multi' for v,y,k in xrows),
            conflicts=len(collisions))
        if part==3 and len(xrows)!=len(data):
            raise ValueError('panel validation overlaps an existing sample or contains duplicates')
        X = np.stack([v for v,y,k in xrows])
        Y = np.array([[(-1 if key is None else names.index(key) if key in names else -2)
                      for names,key in zip(labels,y)] for v,y,k in xrows])
        arrays.append((X,Y))
    meta = dict(labels=labels,features=features,width=WIDTH,version=net.VERSION,heads=net.HEADS,seed=SEED)
    if stats.get('cycle')==3:
        meta.update(width=PANEL_WIDTH,cycle=3)
    return arrays, meta


def evaluate(arrays,weights,meta):
    x,y = arrays
    z = net.forward(x,weights)[1]
    scores = dict()
    exact = y[:,1]!=-1
    offset = 0
    correct = {}
    for j,(head,labels) in enumerate(zip(net.HEADS,meta['labels'])):
        mask = y[:,j]!=-1
        ranks = np.argsort(-z[:,offset:offset+len(labels)], axis=1,kind='stable')
        offset += len(labels)
        right = y[:,j]==ranks[:,0]
        if j==0:
            scores.update(chart_n=int(mask.sum()),chart_top1=int(right.sum()),
                          chart_top3=int((y[:,0:1]==ranks[:,:3]).any(axis=1).sum()))
        else:
            exact &= right
            correct[head]=int(right.sum())
    scores.update(workflow_n=int((y[:,1]!=-1).sum()),workflow_exact=int(exact.sum()),by_head=correct)
    return scores


def criterion(metrics):
    # Fixed equal weight to each task, independent of the number of simulated edits.
    return (.5*metrics['workflow_exact']/metrics['workflow_n'] +
            .25*(metrics['chart_top1']+metrics['chart_top3'])/metrics['chart_n'])


def panel_score(arrays,weights,meta):
    x, y = arrays
    labels = meta['labels'][0]
    preds = net.forward(x,weights)[1][:,:len(labels)].argmax(axis=1)
    target = labels.index('multi')
    pos = y[:,0]==target
    single = ~pos
    hits = preds==y[:,0]
    stats = dict(multi_n=int(pos.sum()),multi_hits=int(hits[pos].sum()),single_n=int(single.sum()),
                 single_hits=int(hits[single].sum()),false_multi=int((preds[single]==target).sum()))
    return stats, .5*(hits[pos].mean()+hits[single].mean())


def save(path,weights,meta):
    with path.open('xb') as f:
        np.savez_compressed(f, meta=json.dumps(meta,sort_keys=True), **dict(zip(('w','b','v','a'),weights)))


def fit(arrays, meta, output):
    rng = np.random.default_rng(SEED)
    width = meta['width']
    n = sum(map(len,meta['labels']))
    train, validation, test = arrays[:3]
    panel_cycle = meta.get('cycle')==3
    steps, batch = (PANEL_STEPS,PANEL_BATCH) if panel_cycle else (STEPS,BATCH)
    rate = PANEL_RATE if panel_cycle else .006
    x,y = train
    params = [rng.normal(0,.08,(x.shape[1],width)).astype('f'),np.zeros(width,'f'),
              np.zeros((width,n),'f'),np.zeros(n,'f')]
    first = [np.zeros_like(a) for a in params]
    second = [np.zeros_like(a) for a in params]
    route = np.flatnonzero(y[:,0]<0)
    chart = np.flatnonzero(y[:,0]>=0)
    records = []
    best = -1
    for step in range(steps[-1]+1):
        if step:
            ids = np.concatenate([rng.choice(route,batch//2),rng.choice(chart,batch//2)])
            bx,by = x[ids],y[ids]
            hidden, raw = net.forward(bx,params)
            grad = np.zeros_like(raw)
            offset = 0
            for j,labels in enumerate(meta['labels']):
                use = np.flatnonzero(by[:,j]>=0)
                sl = slice(offset,offset+len(labels))
                d = net.softmax(raw[use,sl])
                d[np.arange(len(use)),by[use,j]] -= 1.
                grad[use,sl] = d / (len(use)*(1 if j==0 else 4))
                offset += len(labels)
            dh = (grad @ params[2].T) * (hidden>0)
            grads = (bx.T @ dh, dh.sum(axis=0), hidden.T @ grad, grad.sum(axis=0))
            for p,g,m,v in zip(params,grads,first,second):
                m *= .9
                m += .1*g
                v *= .999
                v += .001*g*g
                p -= rate*(m/(1-.9**step))/(np.sqrt(v/(1-.999**step))+1e-8)
        if step in steps:
            metrics = evaluate(validation,params,meta)
            score = criterion(metrics)
            if panel_cycle:
                metrics['panel'], balanced = panel_score(arrays[3],params,meta)
                score = float(.8*score + .2*balanced)
            records.append(dict(step=step,validation=metrics,criterion=round(score,6)))
            save(output/f'step-{step:04d}.npz',params,dict(meta,step=step))
            if step and score>best:
                best = score
                best_params = [a.copy() for a in params]
                selected = step
    # Only the selected checkpoint sees the sealed test set.
    metrics = evaluate(test,best_params,meta)
    return records,selected,metrics,best_params


def run(gallery,output,cycle=3):
    import shutil
    output.mkdir(parents=True,exist_ok=False)
    samples,report = collect(gallery.resolve(),cycle)
    arrays,meta = matrices(samples,report)
    del samples
    records,chosen,metrics,weights = fit(arrays,meta,output)
    y, ty = arrays[0][1],arrays[2][1]
    majority = [Counter(c[c>=0]).most_common(1)[0][0] for c in y.T]
    common = Counter(tuple(row[1:]) for row in y if row[1]>=0).most_common(1)[0][0]
    target = output/'biofigure-model.npz'
    shutil.copyfile(output/f'step-{chosen:04d}.npz',target)
    batch = PANEL_BATCH if cycle==3 else BATCH
    report.update(version=net.VERSION,training='Adam',batch=batch,learning_rate=PANEL_RATE if cycle==3 else .006,
                  draws=records[-1]['step']*batch,selected_draws=chosen*batch,python=sys.version.split()[0],
                  width=meta['width'],features=len(meta['features']),parameters=sum(int(w.size) for w in weights),
                  steps=records,selected=chosen,test=metrics,model_sha256=digest(target),
                  majority_test=dict(chart_top1=int((ty[:,0]==majority[0]).sum()),
                                     workflow_exact=int((ty[:,1:]==common).all(axis=1).sum())),
                  provenance={f:digest(net.ROOT/'scripts'/f) for f in
                              ('analysis_policy.py','biofigure_examples.py','biofigure_model.py','table_signature.py','train_biofigure.py','figure_intent.py')},
                  numpy=np.__version__, classes=meta['labels'][0])
    if cycle==3:
        report['validation_weights'] = dict(workflow_exact=.4,chart_top1=.2,chart_top3=.2,
                                             panel_multi_top1=.1,panel_single_top1=.1)
    (output/'training.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
    return {k:v for k,v in report.items() if k not in ('splits','provenance')}


if __name__=='__main__':
    import argparse
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--gallery',type=Path,required=True)
    ap.add_argument('--output',type=Path,required=True)
    ap.add_argument('--cycle',type=int,choices=[1,2,3],default=3)
    print(json.dumps(run(**vars(ap.parse_args())),ensure_ascii=False,indent=2))
