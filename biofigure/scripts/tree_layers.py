"""Single-coordinate phylogeny with branch and leaf layers. Count tables are never imputed."""
from collections import defaultdict
from pathlib import Path
from math import atan2, degrees, asinh, isfinite, isclose, sqrt, pi, sin, cos, hypot, ceil, log10
import csv
import hashlib
import json
import subprocess

TABLES = ('CG22.tsv','Alluvial.tsv','ReceptorComposition.tsv')
CLASSES = ('Single-copy','Multi-copy','Partial','Species-only','Unassigned')
FAMILIES = ('MOR','TAAR','V2R','V1R')
INK, MUTED, RULE, EDGE = '#152E3D','#415B6C','#C9D6DC','#203847'
GAIN,LOSS,DOT = '#2CAF86','#518AC4','#296A81'
PT = 72/25.4


def directory(path):
    path=Path(path)
    for sub in (path,path/'Fig02',path/'02_Data/Fig02'):
        if (sub/TABLES[0]).is_file():
            return sub
    return path


def required(condition,msg):
    if not condition:
        raise ValueError(msg)


def filehash(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def readtab(path,fields):
    with path.open(encoding='utf-8-sig', newline='') as f:
        r=csv.DictReader(f,delimiter='\t',quoting=csv.QUOTE_NONE)
        names=r.fieldnames or []
        required(len(names)==len(set(names)) and set(fields.split())<=set(names),f'{path.name} 缺列或列名重复，需 {fields}')
        for row in r:
            required(None not in row and None not in row.values(),f'{path.name} 第 {r.line_num} 行缺列或多列')
            yield row


def count(s):
    required(s.isascii() and s.isdigit(),f'非负整数计数无效 {s!r}')
    return int(s)


def load(path):
    root=directory(path).resolve(strict=True)
    nodes={}
    children=defaultdict(list)
    tips={}
    for r in readtab(root/TABLES[0],'Node Parent Sample Taxon Version Age_Ma Expansion Contraction'):
        key=r['Node']
        required(key.strip() and key not in nodes,'节点为空或重复')
        age=float(r['Age_Ma'])
        required(isfinite(age) and age>=0,'节点年龄无效')
        x=dict(node=key,parent=r['Parent'],sample=r['Sample'],taxon=r['Taxon'],age=age,version=r['Version'])
        nodes[key]=x
        children[x['parent']].append(key)
        if r['Parent']:
            x.update(gain=count(r['Expansion']),loss=count(r['Contraction']))
        if x['sample']:
            required(age==0 and x['taxon'].strip() and x['sample'] not in tips,'叶端非现生、物种名为空或 Sample 重复')
            tips[x['sample']]=x
    required(len(children[''])==1 and 3<=len(tips)<=28,'需要一棵有 3–28 个现生叶端的树')
    top=children[''][0]
    order={s:i for i,s in enumerate(tips)}
    visited=set()
    def place(node):
        required(node not in visited,'重复节点或环')
        visited.add(node)
        n=nodes[node]
        if n['sample']:
            required(not children[node],'叶端同时有子节点')
            i=order[n['sample']]
            n['row']=i
            return [i]
        kids=children[node]
        required(len(kids)>=2 and all(nodes[c]['age']<=n['age'] for c in kids),'内节点缺分支或年龄矛盾')
        indices=sorted(i for k in kids for i in place(k))
        required(indices[-1]-indices[0]+1==len(indices),'原始叶序与分支矛盾，不能无交叉对齐')
        n['row']=(min(nodes[k]['row'] for k in kids)+max(nodes[k]['row'] for k in kids))/2
        return indices
    place(top)
    required(len(visited)==len(nodes) and nodes[top]['age']>0,'存在孤立分支、环或根年龄为零')
    screens=set()
    for f,key,groups,field in [(TABLES[1],'Class',CLASSES,'proteins'),(TABLES[2],'Family',FAMILIES,'receptors')]:
        blocks=defaultdict(dict)
        for r in readtab(root/f,f'Sample Species {key} Count Total'):
            s,g=r['Sample'],r[key]
            required(s in tips and tips[s]['taxon']==r['Species'] and r.get('Version',tips[s]['version'])==tips[s]['version'],f'{f} 样本、版本或物种不一致 {s}')
            required(g in groups and g not in blocks[s],f'{f} 分类无效或重复 {s} {g}')
            blocks[s][g]=r
            if field=='receptors' and 'Screen' in r:
                screens.add(r['Screen'])
        for s,x in tips.items():
            block=blocks[s]
            required(set(block)==set(groups),f'{f} 分类不全 {s}')
            x[field]=[count(block[g]['Count']) for g in groups]
            total=sum(x[field])
            for g,v in zip(groups,x[field]):
                row=block[g]
                required(total==count(row['Total']),f'{f} 合计不符 {s}')
                for name,scale in [('Fraction',1),('Percent',100)]:
                    if name in row and total:
                        required(isclose(float(row[name]),scale*v/total,abs_tol=1e-5),f'{f} 占比不符 {s}')
    required(len(screens)<=1,'受体筛查口径不一致')
    return dict(source=str(root),sha256={k:filehash(root/k) for k in TABLES},nodes=nodes,
                tips=list(tips),root=top,screen=next(iter(screens),None))


def nice(value):
    base=10**int(log10(max(value,1)))
    return next(int(v*base) for v in (1,1.5,2,2.5,3,4,5,6,8,10) if v*base>=value)


def recipe(tree,scale='G06',palette_id='B05'):
    from scientific_palette import scale_by_id
    from palette_select import _stops, LIB, _library
    pal=next((p for p in _library(LIB.read_bytes())['palettes']
              if palette_id.lower() in (p.get('style_code','').lower(),p['id'].lower()) and p.get('style_code')),None)
    required(pal is not None and len(pal['colors'])>=len(CLASSES),'请选择 B01–B20 分类色板')
    required(pal['style_code']!='B17','B17 是深色背景方案，当前树图为白底')
    g=scale_by_id(scale)
    required(g and g['kind']=='diverging','家族净变化需发散色阶，如 G06')
    fills=_stops(dict(colors=g['stops'],scale_code=g['code'],kind=g['kind']))
    tips=[r for r in tree['nodes'].values() if r['sample']]
    span=max(1,max(abs(t['gain']-t['loss']) for t in tips))
    span=100*ceil(span/100) if span>100 else nice(span)
    softness=span/8
    def normalize(x):
        return asinh(x/softness)/asinh(span/softness)
    for x in tips:
        x['net']=x['gain']-x['loss']
        x['fill']=fills[round(128+128*normalize(x['net']))]
    return dict(proteins=pal['colors'][:len(CLASSES)],palette_id=pal['id'],span=span,transform='asinh',softness=softness,scale=g['code'],anchors=g['stops'],
                maxbar=nice(max(sum(x['proteins']) for x in tips)),
                maxdot=nice(max(max(x['receptors']) for x in tips)))


def marks(tree,style,radial):
    """One row index per leaf. Every mark shares its y coordinate or polar angle."""
    n=len(tree['tips'])
    depth=tree['nodes'][tree['root']]['age']
    gap=50
    pitch=(360-gap)/n if radial else min(7.1,181/(n-1))
    height=229 if radial else 22+(n-1)*pitch+39
    def agepos(age):
        return (39 if radial else 68) - age/depth*(33 if radial else 60)
    def linepos(i):
        return (gap/2+(i+.5)*pitch) if radial else 22+i*pitch
    def point(r,v):
        if radial:
            a=v*pi/180
            return 105+r*sin(a),97-r*cos(a)
        return r,v
    def coords(x):
        return point(agepos(x['age']),linepos(x['row']))
    return dict(n=n,depth=depth,pitch=pitch,height=height,agepos=agepos,linepos=linepos,
                point=point,coords=coords)


def font_setup():
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from matplotlib.font_manager import findfont,FontProperties
    for face in ['regular','bold','italic','bolditalic']:
        if face in pdfmetrics.getRegisteredFontNames():
            continue
        prop=FontProperties(family=['Arial','Liberation Sans','DejaVu Sans'],
                            weight='bold' if 'bold' in face else 'normal',
                            style='italic' if 'italic' in face else 'normal')
        pdfmetrics.registerFont(TTFont(face,findfont(prop)))


class Canvas:
    def __init__(self,path,height):
        from reportlab.pdfgen import canvas
        font_setup()
        self.c=canvas.Canvas(str(path),pagesize=(210*PT,height*PT),invariant=1)
        self.c.setTitle('Gene family evolution and protein repertoires')
        self.c.scale(PT,PT)
        self.c.setLineJoin(1)
        self.h=height
        self.labels=[]

    def pen(self,fill=None,edge=None,lw=.47):
        if fill:self.c.setFillColor(fill)
        if edge:self.c.setStrokeColor(edge)
        self.c.setLineWidth(lw/PT)
        return dict(fill=int(bool(fill)),stroke=int(bool(edge)))

    def path(self,pts,fill=None,edge=INK,lw=.5,closed=False):
        p=self.c.beginPath()
        p.moveTo(pts[0][0],self.h-pts[0][1])
        for x,y in pts[1:]:
            p.lineTo(x,self.h-y)
        if closed:p.close()
        self.c.drawPath(p,**self.pen(fill,edge,lw))

    def line(self,a,b,color=INK,lw=.48):
        self.path([a,b],None,color,lw)

    def dot(self,x,y,r,fill,edge=EDGE,lw=.43):
        self.c.circle(x,self.h-y,r,**self.pen(fill,edge,lw))

    def box(self,x,y,w,h,fill,edge=EDGE,lw=.43):
        self.c.rect(x,self.h-y-h,w,h,**self.pen(fill,edge,lw))

    def text(self,x,y,s,sz=7.5,align=.5,face='regular',color=INK,angle=0):
        from reportlab.pdfbase.pdfmetrics import stringWidth,getAscentDescent
        s=str(s)
        w=stringWidth(s,face,sz)/PT
        a,d=getAscentDescent(face,sz)
        bottom=-(a+d)/2/PT
        c=self.c
        c.saveState()
        c.translate(x,self.h-y)
        c.rotate(angle)
        c.setFont(face,sz/PT)
        c.setFillColor(color)
        c.drawString(-w*align,bottom,s)
        c.restoreState()
        rad=angle*pi/180
        pts=[(x+u*cos(rad)-v*sin(rad),y-u*sin(rad)-v*cos(rad))
             for u in [-w*align,w*(1-align)] for v in [-(a-d)/2/PT,(a-d)/2/PT]]
        self.labels.append(dict(text=s,x=x,y=y,size=sz,face=face,angle=angle,box=pts))
        return w

    def pie(self,x,y,r,gain,total):
        if not total:
            self.dot(x,y,r,'#FFFFFF')
            self.line((x-r*.65,y+r*.65),(x+r*.65,y-r*.65))
            return
        self.dot(x,y,r,LOSS,None)
        if gain:
            self.c.wedge(x-r,self.h-y-r,x+r,self.h-y+r,90,-360*gain/total,**self.pen(GAIN))
        self.dot(x,y,r,None,EDGE,.46)

    def legend(self,y,style,dotr):
        from reportlab.lib.colors import HexColor
        self.line((5,y-5.2),(205,y-5.2),RULE,.52)
        def head(x,s):self.text(x,y,s,7.55,0,'bold')
        def key(x,yy,fill,txt):
            self.box(x,yy-1.28,3.4,2.56,fill)
            self.text(x+4.9,yy,txt,7.1,0)
        head(5,'Ancestral changes')
        self.pie(8.5,y+8.6,3.35,1,2)
        key(14,y+5.8,GAIN,'Expansion')
        key(14,y+11.4,LOSS,'Contraction')
        for x,note in [(5,'Share of gains + losses'),(42,'Gene families'),(85,'Stack length by model count'),
                       (152,'Area by screening count')]:
            self.text(x,y+17,note,7.05,0,color=MUTED)
        head(42,'Tip gain − loss (asinh)')
        self.c.saveState()
        clip=self.c.beginPath()
        clip.rect(42,self.h-y-6.9,35,2.8)
        self.c.clipPath(clip,stroke=0)
        self.c.linearGradient(42,self.h-y-5.5,77,self.h-y-5.5,[HexColor(s) for s in style['anchors']],extend=False)
        self.c.restoreState()
        self.box(42,y+4.1,35,2.8,None)
        span=style['span']
        for v in sorted({-span,-round(span/4),0,round(span/4),span}):
            x=59.5+17.5*asinh(v/style['softness'])/asinh(8)
            self.line((x,y+6.9),(x,y+7.85),INK,.4)
            self.text(x,y+10.7,v,7.05)
        head(85,'Protein models')
        for xx,dy,k in [(85,5.8,0),(106,5.8,1),(127,5.8,2),(85,11.4,3),(106,11.4,4)]:
            key(xx,y+dy,style['proteins'][k],CLASSES[k])
        head(152,'Candidate receptor proteins')
        for i,v in enumerate(sorted({0,1,round(style['maxdot']/8),round(style['maxdot']/2),style['maxdot']})):
            x=154+11.5*i
            self.bubble(x,y+5.3,dotr(v))
            self.text(x,y+11.2,v,7.05)

    def bubble(self,x,y,r):
        if r:
            self.dot(x,y,r,DOT,EDGE,.35)
        else:
            self.line((x-.38,y-.38),(x+.38,y+.38),MUTED)
            self.line((x-.38,y+.38),(x+.38,y-.38),MUTED)

    def finish(self):
        self.c.showPage()
        self.c.save()

def check_text(labels,height):
    """Separate oriented text boxes on each text axis, including radial labels."""
    boundary=min(min(x,y,210-x,height-y) for t in labels for x,y in t['box'])
    required(boundary>=0,'文字超出画布')
    closest=float('inf')
    pair=None
    for i,t in enumerate(labels):
        for s in labels[:i]:
            gap=-float('inf')
            for a in (t['angle'],s['angle']):
                angle=a*pi/180
                for u,v in [(cos(angle),-sin(angle)),(sin(angle),cos(angle))]:
                    aa=[x*u+y*v for x,y in t['box']]
                    bb=[x*u+y*v for x,y in s['box']]
                    gap=max(gap,min(aa)-max(bb),min(bb)-max(aa))
            if gap<closest:
                closest,pair=gap,[s['text'],t['text']]
    required(closest>0,f'文字包围框相交，请调整排版 {pair}')
    return dict(min_gap_mm=closest,closest=pair,min_margin_mm=boundary,
                min_point_size=min(t['size'] for t in labels))


def draw(tree,style,out,radial):
    name='radial' if radial else 'rectangular'
    geo=marks(tree,style,radial)
    pos,xy,age=geo['linepos'],geo['point'],geo['agepos']
    step=geo['pitch']
    height=geo['height']
    c=Canvas(out/(name+'.pdf'),height)
    tips=[x for x in tree['nodes'].values() if x['sample']]
    nodes=tree['nodes']
    branches=[x for x in nodes.values() if x['parent']]
    ancestors=[x for x in branches if not x['sample']]
    dotr=lambda count: (2.0 if radial else 2.64)*sqrt(count/style['maxdot'])
    if radial:
        heat=(40.6,44.6)
        circles=[47.6,52.6,57.6,62.6]
        base,width=66.5,13.5
    else:
        heat=(100.7,110.7)
        circles=[163.6,173.8,184,194.2]
        base,width=114,41.2
    def arc(radius,start,end):
        count=max(1,ceil(abs(end-start)/1.5)) if radial else 1
        return [xy(radius,start+(end-start)*k/count) for k in range(count+1)]
    def band(a,b,v,half,fill,edge=EDGE,lw=.45):
        c.path(arc(a,v-half,v+half)+arc(b,v+half,v-half),fill,edge,lw,True)
    def age_ticks():
        max_age=geo['depth']
        unit=100 if 300<=max_age<400 else nice(max_age/4)
        return list(range(0,int(max_age)+1,unit))
    c.text(5,7,'A',14,0,'bold')
    if radial:
        for i,x in enumerate(tips):
            if x['taxon']=='Pampus argenteus':
                band(37,101,pos(i),step*.48,'#E6F6F2',None)
        for j in range(len(tips)+1):
            v=pos(j)-step/2
            c.line(xy(40.5,v),xy(base+width,v),'#CCDDE2',.37)
        for tick in age_ticks():
            r=age(tick)
            c.path(arc(r,25,335),edge='#DBE5E9',lw=.37)
            c.line(xy(r,0),xy(r,3),MUTED,.5)
            c.text(106.6,97-r,tick,7.2,0,color=MUTED)
        c.line(xy(age(0),0),xy(age(geo['depth']),0),MUTED)
        c.text(100.3,72,'Age (Ma)',7.5,face='bold',angle=90)
        c.text(105,97-sum(heat)/2,'Net change',7.45,face='bold')
        for b,label in zip(circles,FAMILIES):
            c.path(arc(b,25,335),edge='#DFE7EA',lw=.4)
            c.text(105,97-b,label,7.2,face='bold')
            for a1,a2 in [(7,25),(335,353)]:
                c.path(arc(b,a1,a2),edge=RULE,lw=.43)
        c.text(105,10,'Protein models',8.25,face='bold')
        for k in range(4):
            r=base+width*k/3
            c.path(arc(r,25,335),edge='#CDDCE1',lw=.41)
            c.text(105,97-r,format(round(style['maxbar']*k/3),','),7.1,color=MUTED)
            for a1,a2 in [(5,25),(335,355)]:
                c.path(arc(r,a1,a2),edge=RULE,lw=.4)
    else:
        for i,x in enumerate(tips):
            if x['taxon']=='Pampus argenteus':
                c.box(69.2,pos(i)-step*.48,136.8,step*.96,'#E5F5EF',None)
            elif i%2:
                c.box(69.2,pos(i)-step*.48,136.8,step*.96,'#F3F7F9',None)
        end=pos(len(tips)-1)+step*.45
        for x1,x2 in [(8,68),(base,base+width)]:
            c.line((x1,17.25),(x2,17.25),MUTED,.46)
        for tick in age_ticks():
            x=age(tick)
            c.line((x,17.25),(x,end),'#DAE5EA',.37)
            c.line((x,16.1),(x,17.25),MUTED,.47)
            c.text(x,13.7,tick,7.2,color=MUTED)
        for k in range(4):
            x=base+k*width/3
            c.line((x,17.25),(x,end),'#DAE5EA',.37)
            c.line((x,16.1),(x,17.25),MUTED,.47)
            c.text(x,13.7,format(round(k*style['maxbar']/3),','),7.2,color=MUTED)
        for x,title in [(38,'Divergence (Ma)'),(84.5,'Species'),(105.7,'Net'),(134.6,'Protein models'),(182.6,'Candidate receptor proteins')]:
            c.text(x,7,title,8.25,face='bold')
        for x,label in zip(circles+[203.2],list(FAMILIES)+['Total']):
            c.text(x,13.7,label,7.1,face='bold',color=MUTED)
        c.text(105.7,13.7,'families',7.05,color=MUTED)
    # Every branch follows the original parent relation, not the sequence in a table.
    strokes=[]
    for x in branches:
        a=nodes[x['parent']]
        v=pos(x['row'])
        path=arc(age(a['age']),pos(a['row']),v)+[xy(age(x['age']),v)]
        strokes.extend((x['node'],a['node'],p,q) for p,q in zip(path,path[1:]) if p!=q)
        x[name+'_branch_start_mm']=xy(age(a['age']),v)
        c.path(path,edge=INK,lw=.62)
    for x in nodes.values():
        x[name+'_mm']=geo['coords'](x)
    pie_r=1.36 if radial else 1.68
    placed=[]
    def distance(x,y,a,b):
        dx,dy=b[0]-a[0],b[1]-a[1]
        u=max(0,min(1,((x-a[0])*dx+(y-a[1])*dy)/(dx*dx+dy*dy)))
        return hypot(a[0]+u*dx-x,a[1]+u*dy-y)
    for n in ancestors:
        x,y=geo['coords'](n)
        closest=min(hypot(xx-x,yy-y) for other in ancestors if n!=other for xx,yy in [geo['coords'](other)]) if len(ancestors)>1 else 9
        r=min(pie_r,(closest-.26)/2)
        required(r>=.7,'内部节点过密，需增大成图尺寸或分开图层')
        n[name+'_pie_mm']=r
        # The true node must remain inside its glyph. Keep unrelated branches visible.
        unrelated=[(p,q) for i,j,p,q in strokes if n['node'] not in (i,j)]
        def clear(pt):
            a,b=pt
            d=min([distance(a,b,p,q) for p,q in unrelated]+
                  [hypot(a-x0,b-y0)-r0 for x0,y0,r0 in placed]+[50])
            return d>=r+.23
        if not clear((x,y)):
            positions=[(x+r*k*.09*cos(j*pi/12),y+r*k*.09*sin(j*pi/12))
                       for k in range(1,9) for j in range(24)]
            moved=next((p for p in positions if clear(p)),None)
            required(moved is not None,'图元可能遮挡无关分支，请放宽间距')
            x,y=moved
        placed.append((x,y,r))
        total=n['gain']+n['loss']
        n[name+'_pie_center_mm']=(x,y)
        n[name+'_pie_fraction']=n['gain']/total if total else None
        c.pie(x,y,r,n['gain'],total)
    for t in tips:
        v=pos(t['row'])
        highlighted=t['taxon']=='Pampus argenteus'
        genus,_,species=t['taxon'].partition(' ')
        label=genus[0]+'. '+species if species else genus
        face='bolditalic' if highlighted else 'italic'
        color='#006B55' if highlighted else INK
        band(*heat,v,step*.45,t['fill'])
        rgb=bytes.fromhex(t['fill'][1:])
        net_ink=INK if sum(a*b for a,b in zip(rgb,(.21,.72,.07)))>143 else '#FFFFFF'
        if radial:
            rot=(90-v)%180-90
            c.text(*xy(sum(heat)/2,v),f"{t['net']:+d}",7.05,color=net_ink,angle=rot)
            # Adjacent text boxes alone cannot catch a number printed across its tile.
            for x,y in c.labels[-1]['box']:
                theta=degrees(atan2(x-105,97-y))%360
                required(heat[0]<hypot(x-105,y-97)<heat[1] and abs(theta-v)<step*.45,
                         '净值文字超出对应扇区，需扩大色带或减小叶节点数量')
        else:
            c.text(71.3,v,label,7.95,0,face,color)
            c.text(105.7,v,f"{t['net']:+d}",7.15,color=net_ink)
            c.text(203.2,v,sum(t['receptors']),7.25,color=MUTED)
        start=base
        segments=[]
        for value,fill in zip(t['proteins'],style['proteins']):
            stop=start+value/style['maxbar']*width
            if value:
                band(start,stop,v,step*.323,fill,None)
            segments.append((start,stop))
            start=stop
        band(base,start,v,step*.323,None,EDGE,.47)
        bubble_marks=[]
        for loc,num in zip(circles,t['receptors']):
            x,y=xy(loc,v)
            c.bubble(x,y,dotr(num))
            bubble_marks.append((x,y,dotr(num)))
        t[name+'_layers']=dict(index=v,bar_mm=segments,bar_xy_mm=[(xy(a,v),xy(b,v)) for a,b in segments],heat_center_mm=xy(sum(heat)/2,v),circles_mm=bubble_marks)
        if radial:
            flip=v>180
            x,y=xy(base+width+1.45,v)
            c.text(x,y,label,7.35,int(flip),face,color,90-v+(180 if flip else 0))
    c.legend(height-23.6,style,dotr)
    checks=check_text(c.labels,height)
    c.finish()
    subprocess.run(['pdftoppm','-r','360','-singlefile','-png',str(out/(name+'.pdf')),str(out/name)],check=True)
    return dict(path=name,mm=[210,height],labels=c.labels,text_check=checks,max_radius=dotr(style['maxdot']),
                tip_count=len(tips),pie_count=len(ancestors),scale_max=style['maxbar'],bar_length_mm=width)


def audit_pixels(tree,style,layout,image):
    """Probe exported PNGs in data space. Subpixel segments must stay proportional."""
    from PIL import Image
    def rgb(s):
        return tuple(bytes.fromhex(s[1:]))
    def dist(a,b):
        return sum((u-v)**2 for u,v in zip(a,b))
    checks=dict(pie_fraction_errors=[],bar_fills=0,thin_segments=0,bubble_fills=0,inspect=[])
    with Image.open(image) as raw:
        im=raw.convert('RGB')
    unit=im.width/210
    def pixel(x,y):
        return im.getpixel((int(x*unit),int(y*unit)))
    for key,x in tree['nodes'].items():
        if x.get(layout+'_pie_fraction') is not None:
            cx,cy=x[layout+'_pie_center_mm']
            r=x[layout+'_pie_mm']*.66
            pts=[pixel(cx+r*sin(i*pi/180),cy-r*cos(i*pi/180)) for i in range(360)]
            fraction=sum(dist(p,rgb(GAIN))<dist(p,rgb(LOSS)) for p in pts)/360
            err=abs(fraction-x[layout+'_pie_fraction'])
            checks['pie_fraction_errors'].append(round(err,5))
            if err>.05:checks['inspect'].append([key,'pie'])
        if not x['sample']:continue
        layer=x[layout+'_layers']
        for (a,b),fill,cat in zip(layer['bar_xy_mm'],style['proteins'],CLASSES):
            if hypot(b[0]-a[0],b[1]-a[1])*unit<5:
                checks['thin_segments']+=1
                continue
            value=pixel((a[0]+b[0])/2,(a[1]+b[1])/2)
            if dist(value,rgb(fill))>225:checks['inspect'].append([key,cat])
            else:checks['bar_fills']+=1
        for (cx,cy,r),family in zip(layer['circles_mm'],FAMILIES):
            if r*unit<2.5:continue
            if dist(pixel(cx,cy),rgb(DOT))>400:checks['inspect'].append([key,family])
            else:checks['bubble_fills']+=1
    return checks


def run(source,dest,layout='both',scale='G06',task=None,palette_id='B05'):
    tree=load(source)
    style=recipe(tree,scale,palette_id)
    protein_colors=dict(zip(CLASSES,style['proteins']))
    out=Path(dest).resolve()
    out.mkdir(parents=True,exist_ok=False)
    layouts=['rectangular','radial'] if layout=='both' else [layout]
    required(all(x in ('rectangular','radial') for x in layouts),'布局无效')
    pages=[draw(tree,style,out,k=='radial') for k in layouts]
    result=dict(mode='overlay',stage='exploratory',accepted_artifact=False,render_authorized=False,
                layout=layouts,output=str(out),screen=tree['screen'],scientific_scale=style['scale'])
    # Independent pixel proposals never authorize an image or replace its draw log.
    from layer_vision import predict
    for page in pages:
        proof=predict(out/(page['path']+'.png'))
        page['vision']=proof
        page['pixel_checks']=audit_pixels(tree,style,page['path'],out/(page['path']+'.png'))
        page['inspect_manually']=sorted({'tree','pie','bar','bubble','heatmap'}-set(proof['candidates']))
    (out/'mapping.json').write_text(json.dumps(dict(**result,tree=tree,style=style,geometry=pages,
       colors=dict(proteins=protein_colors,gain=GAIN,loss=LOSS,bubbles=DOT),families=FAMILIES,
       script_sha256=filehash(__file__)),ensure_ascii=False,indent=2))
    import color_history
    import scientific_palette
    candidates={}
    for key in layouts:
        png=out/(key+'.png')
        cand=[]
        for field,mark,mapping in [('protein_models','stack',protein_colors),
                                   ('family_events','pie',{'Expansion':GAIN,'Contraction':LOSS}),
                                   ('receptor_screen','point',{'Protein':DOT})]:
            decision=dict(kind='categorical',palette_id=style['palette_id'] if field=='protein_models' else 'custom',mapping=mapping,
                          color_by=field,mark=mark,stack_outline='outer')
            cand+=color_history.remember('tree',task or filehash(png),decision,png)
        anchors=style['anchors']
        decision=dict(kind='diverging',palette_id='bf-'+style['scale'].lower(),endpoints=[anchors[0],anchors[-1]],
                      direction=1,color_by='net_families',mark='heatmap',scale_sha256=filehash(scientific_palette.SCALES))
        cand+=color_history.remember('tree',task or filehash(png),decision,png)
        candidates[key]=cand
    result['candidate_ids']=candidates
    result['manual_review']={p['path']:p['inspect_manually'] for p in pages}
    return result
