from collections import Counter
import csv,sys,re,math,pypdf
from pathlib import Path
out=Path(sys.argv[1])
s=pypdf.PdfReader("paper.pdf").pages[3].get_contents().get_data().decode("latin1")
labels=re.findall(r'\(([BIEMS]\d\d|[48]T\d\d|CM\d\d)\)Tj',s[s.index('(E05)Tj'):])

s=s[s.index('.416 .416 .416 SCN\n.753 w\n1 j\n1 J\nq\n1 0 0 1 89.755'):].splitlines()
points=[];lines=[]
for i,l in enumerate(s):
 if l.endswith(' SCN') and len(set(l.split()[:3]))==1:color=l.split()[:3]
 if l.endswith(' cm') and s[i+1]=='0 0 m':
  x,y=map(float,l.split()[4:6])
  if s[i+2].startswith('0 3.0') and s[i+2].endswith(' c'):points.append((x+5.49,y))
  if s[i+2].endswith(' l') and s[i+3]=='S' and len(points)<95:
   dx,dy=map(float,s[i+2].split()[:2]); assert len(set(color))==1,(i,color,len(points),x,y)
   lines.append(((x,y),(x+dx,y+dy),round(1-float(color[0]),4)))
print(len(points),len(lines))
nodes=[];edges=[];j=0
for name in labels:
 if name.startswith('CM'):
  assert name==cm
  j=0
  if name=='CM12':break
  continue
 if j==0:cm='CM%02d'%(len(set(n[0] for n in nodes))+1)
 nodes.append((cm,name,{'4':'CD4 T','8':'CD8 T','E':'Endothelial','B':'B cells','I':'Innate lymphoid','S':'Stromal','M':'Myeloid'}[name[0]],j));j+=1
assert len(nodes)==len(points)==95
def match(p):
 d,i=min((math.dist(p,q),i) for i,q in enumerate(points))
 assert abs(d-5.49)<.05,(p,d,i)
 return nodes[i][:2]
for p,q,w in lines:
 a,u=match(p);b,v=match(q);assert a==b and u!=v
 edges.append((a,u,v,w))
print(len(set(tuple(sorted(e[1:3])) for e in edges)))
assert len(edges)==161
pairs=Counter(tuple(sorted((a,b))) for _,a,b,_ in edges)
assert len(pairs)==146
edges=[(m,a,b,pairs[tuple(sorted((a,b)))]) for m,a,b,_ in edges]
nodes=[(m,n,t,k) for m in sorted(set(x[0] for x in nodes)) for k,(t,n) in enumerate(sorted((t,n) for mod,n,t,_ in nodes if mod==m))]
for name,h,rows in [('nodes','module,node,type,position',nodes),('edges','module,from,to,modules',edges)]:
 with (out/(name+'.csv')).open('w') as f:
  f.write(h+'\n');csv.writer(f).writerows(rows)
