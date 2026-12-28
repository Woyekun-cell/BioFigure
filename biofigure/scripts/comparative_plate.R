# Exploratory, native vector proof. Personal 22-taxon comparison + locus + expression layout.
# Adapted from CG22.R, CG22set/{alluvial_medium,olfactory22,copy22}.R,
# Fig3a_lollipop.R and Fig3c_bubble.R. No external R code is sourced.
suppressPackageStartupMessages(library(grid))
args=commandArgs(TRUE)
root=normalizePath(args[1],mustWork=TRUE); dest=normalizePath(args[2],mustWork=TRUE)
photo=if(length(args)>=3 && nzchar(args[3])) args[3] else NULL
# If called directly, retain the original reviewed values.
scaleSpec=Sys.getenv('BIOFIGURE_PANEL_STOPS','{}')
scales=jsonlite::fromJSON(scaleSpec)
stops=function(role,original)if(is.null(scales[[role]]))original else scales[[role]]
gainScale=stops('gain',c('#EDF8E7','#94D8B8','#1C9069'))
lossScale=stops('loss',c('#E6F4F9','#87C6DA','#246EA6'))
font="Arial"
W=360;H=298
readtab=function(panel,file){
 p=file.path(root,panel,file)
 read.table(p,header=TRUE,sep=if(endsWith(p,"csv"))"," else "\t",fileEncoding="UTF-8-BOM",
            quote=if(endsWith(p,"csv"))'"' else "",comment.char="",na.strings="",check.names=FALSE,stringsAsFactors=FALSE)
}
a=function(f) readtab("Fig02",paste0(f,".tsv"))
b=function(f) readtab("Fig03",f)
tree=a("CG22"); rec=a("ReceptorComposition"); prot=a("Alluvial")
copy=a("CopyNumber"); delta=a("CopyChange"); changes=delta[delta$Shown==1,]
win=b("Fig3a_lollipop.tsv"); genes=b("emale_genes.csv"); links=b("links.tsv")
gaps=b("emale_tirs.csv"); gc=b("emale_gc.csv"); counts=b("counts.tsv"); anchors=b("emale_ngaros.csv")
expr=b("Fig3c_bubble.tsv")
tax=tree[!is.na(tree$Sample),]; ids=tax$Sample
stopifnot(nrow(tree)==43,nrow(tax)==22,!anyDuplicated(tree$Node),!anyDuplicated(ids),
          identical(ids[1],"Pa"),all(tree$Tested[!is.na(tree$Parent)]==16976),
          nrow(copy)==283,!anyDuplicated(copy$OG),all(copy$Pa_copies==copy$Pa),
          all(copy$Pa_change==copy$Pa-copy$parent_copies),all(changes$Pa-changes$Parent==changes$Change),
          nrow(changes)==20,all(changes$Change==copy$Pa_change[match(changes$FamilyID,copy$OG)]),
          all(changes$Pa==copy$Pa[match(changes$FamilyID,copy$OG)]),
          all(changes$Direction==copy$Call[match(changes$FamilyID,copy$OG)]),
          all(changes$Family==copy$Display[match(changes$FamilyID,copy$OG)]),
          all(table(changes$Direction,changes$Order)==1),all(abs(changes$Change)<=12),
          setequal(changes$FamilyID,copy$OG[copy$Rank<=10]),all(copy$Call==ifelse(copy$Pa_change>0,'Expansion','Contraction')))
wide=function(tb,key,classes){
  sp=match(tb$Sample,ids)
  stopifnot(!anyNA(sp),all(tb$Species==tax$Taxon[sp]),all(table(tb$Sample,tb[[key]])==1),
    setequal(tb$Sample,ids),setequal(tb[[key]],classes),all(tb$Count>=0))
  if('Version'%in%names(tb))stopifnot(all(tb$Version==tax$Version[sp]))
  mat=sapply(classes,function(k){d=tb[tb[[key]]==k,]; d$Count[match(ids,d$Sample)]})
  stopifnot(all(rowSums(mat)[sp]==tb$Total))
  mat
}
pc=c('Single-copy','Multi-copy','Partial','Species-only','Unassigned')
rc=c('MOR','TAAR','V2R','V1R')
pm=wide(prot,'Class',pc);rm=wide(rec,'Family',rc)
stopifnot(max(abs(rec$Fraction-rec$Count/rec$Total))<1e-6,all(rowSums(pm)<=30000),all(rowSums(rm)<=370))
labs=function(s)sub('^([A-Z])[a-z]+ ','\\1. ',s)
xy=list(); marks=list(); panel='A'
ink='#183243';edge='#14242D';soft='#466377';green='#087555';blue='#256C9D'
g=list(); add=function(o)g[[length(g)+1]]<<-o
u=function(x)unit(x,'mm'); v=function(y)u(H-y)
ln=function(x,y,xx,yy,cl=ink,l=.53)add(segmentsGrob(u(x),v(y),u(xx),v(yy),gp=gpar(col=cl,lwd=l/.75,lineend='butt')))
box=function(x,y,w,h,fill,cl=edge,l=.48)add(rectGrob(u(x),v(y),u(w),u(h),gp=gpar(fill=fill,col=cl,lwd=l/.75,linejoin='mitre')))
dot=function(x,y,r,fill,cl=edge,l=.50)add(circleGrob(u(x),v(y),u(r),gp=gpar(fill=fill,col=cl,lwd=l/.75)))
poly=function(x,y,fill,cl=NA,l=.42)add(polygonGrob(u(x),v(y),gp=gpar(col=cl,fill=fill,lwd=l/.75,linejoin='round')))
txt=function(x,y,s,sz=8.2,j=.5,face='plain',col=ink,rot=0){
 s=as.character(s)
 stopifnot(length(s)==1,is.finite(x),is.finite(y),!is.na(s),nzchar(s))
 xy[[length(xy)+1]]<<-data.frame(panel=panel,text=s,x=x,y=y,pt=sz,just=j,face=face,angle=rot)
 add(textGrob(s,u(x),v(y),hjust=j,vjust=.5,rot=rot,gp=gpar(fontfamily=font,fontsize=sz,fontface=face,col=col)))
}
tag=function(code,x,y){panel<<-code;txt(x,y,code,13,0,'bold','#0A2433')}
ramp=function(x)linearGradient(x,x1=0,y1=.5,x2=1,y2=.5)
key=function(x,y,f,s,sz=7.45){box(x,y,3,3,f);txt(x+2.65,y,s,sz,0)}
axisx=function(x,y,w,values,nm,scale,fmt=as.character){
 ticks=x+scale(values)*w;ln(x,y,x+w,y)
 ln(ticks,y,ticks,y+1)
 for(i in seq_along(ticks))txt(ticks[i],y+3.35,fmt(values[i]),7.5)
 txt(x+w/2,y+7.95,nm,8.6,.5,'bold')
}
# Personal archive: path clipping and full-opacity local reference photographs.
# Native grid clipping paths over the original photographs. Coordinates are in a
# 300-unit wide image plane. The same physical scale applies to both axes.
photoSet=function(path,src,d){
 ph=read.delim(src,fileEncoding='UTF-8-BOM',quote='',stringsAsFactors=FALSE)
 cuts=read.delim(file.path(path,'outline.tsv'),quote='',stringsAsFactors=FALSE)
 stopifnot(identical(ph$Taxon,d$Taxon[1:22]),identical(ph$Taxon,cuts$Taxon))
 cache=new.env(parent=emptyenv())
 lapply(1:22,function(i){
  f=file.path(path,ph$File[i])
  if(is.null(cache[[f]]))cache[[f]]=if(grepl('png$',f))png::readPNG(f) else jpeg::readJPEG(f)
  z=cache[[f]];ix=ph$Top[i]:ph$Bottom[i];jx=ph$Left[i]:ph$Right[i]
  flip=grepl('mirrored',ph$Display[i],fixed=TRUE)
  if(flip)jx=rev(jx)
  a=as.raster(if(length(dim(z))==3)z[ix,jx,,drop=FALSE] else z[ix,jx])
  hh=300*nrow(a)/ncol(a)
  xy=matrix(as.numeric(strsplit(cuts$Path[i],'[ ,]+')[[1]]),ncol=2,byrow=TRUE)
  # Round the traced corners over a short span, keeping fin tips sharp.
  for(j in 1:3){
    nxt=xy[c(2:nrow(xy),1),]
    amt=pmin(.245,(5/j)/sqrt(rowSums((nxt-xy)^2)))
    xy=rbind(xy+amt*(nxt-xy),nxt-amt*(nxt-xy))[as.vector(rbind(seq_len(nrow(xy)),nrow(xy)+seq_len(nrow(xy)))),]
  }
  if(flip)xy[,1]=300-xy[,1]
  xy[,2]=hh-xy[,2]
  list(a=a,xy=xy,h=hh,angle=if(ph$Taxon[i]=='Oryzias latipes')-10.5 else 0)
 })
}
portrait=function(p,x,y,ww,hh){
 box=apply(p$xy,2,range)
 scale=min(ww/diff(box[,1]),hh/diff(box[,2]))
 left=x-mean(box[,1])*scale
 bot=y-mean(box[,2])*scale
 shape=polygonGrob(p$xy[,1]/300,p$xy[,2]/p$h,default.units='npc',gp=gpar(col=NA))
 rasterGrob(p$a,width=1,height=1,default.units='npc',interpolate=TRUE,
    vp=viewport(x=unit(left,'mm'),y=unit(bot,'mm'),width=unit(300*scale,'mm'),height=unit(p$h*scale,'mm'),just=c('left','bottom'),clip=shape))
}
# Resolve each path and its photo together on a transparent, high-resolution
# device. Keep the tree, axes, fonts, legends and counts as vector elements.
placedPhoto=function(p,x,y,ww,hh){
 width=12;height=6
 grab=ragg::agg_capture(width=width*48,height=height*48,units='px',res=48*25.4,background='transparent')
 on.exit(dev.off())
 grid.newpage()
 pushViewport(viewport(angle=p$angle))
 grid.draw(portrait(p,width/2,height/2,ww,hh))
 popViewport()
 pic=grab()
 rasterGrob(pic,x=unit(x,'mm'),y=unit(y,'mm'),width=unit(width,'mm'),height=unit(height,'mm'),interpolate=TRUE)
}
# A. Dated tree. Ages remain in Ma, with an explicit change of scale at 125.
tag('A',3.5,5.6)
py=c(seq(13.1,118.1,by=5),rep(NA_real_,21))
pa=match(tree$Parent,tree$Node)
stopifnot(all(tree$Node[1:22]==tax$Node),is.na(pa[23]),sum(is.na(pa))==1,
          all(table(pa)==2),all(tree$Age_Ma[pa[-23]]>tree$Age_Ma[-23]))
for(i in 43:23)py[i]=mean(py[which(pa==i)])
tx=function(t)60-pmin(125,t)*.316-pmax(0,t-125)*.087
px=tx(tree$Age_Ma)
roots=c('<28>','<34>','<39>','<42>','Oryzias_latipes<19>','<43>','Lepisosteus_oculatus<22>')
hues=c('#087956','#266EAB','#CB8035','#178D97','#CA5E74','#6569B1','#935BA5')
clade=rep('#647E90',43)
for(k in seq_along(roots)){
  take=match(roots[k],tree$Node)
  repeat{ more=setdiff(which(pa%in%take),take); if(!length(more))break; take=c(take,more) }
  clade[take]=hues[k]
}
for(i in which(!is.na(pa))){
 j=pa[i]
 ln(px[j],py[j],px[j],py[i],clade[i],.82)
 ln(px[j]-.12,py[i],px[i],py[i],clade[i],.82)
}
pie=function(x,y,f,r=1.24){
 dot(x,y,r,'#78B9DA',NA)
 z=seq(0,2*pi*f,length.out=80)
 poly(c(x,x+r*sin(z)),c(y,y-r*cos(z)),'#6BCEA2')
 ln(x,y,x,y-r,edge,.34);ln(x,y,x+r*sin(tail(z,1)),y-r*cos(tail(z,1)),edge,.34)
 dot(x,y,r,NA,edge,.48)
}
dot(px[23],py[23],.85,'white')
for(i in 24:43)pie(px[i],py[i],tree$Expansion[i]/(tree$Expansion[i]+tree$Contraction[i]))
pie(12.6,5.6,.6,1.56)
txt(15.4,5.6,'Ancestral branches',7.6,0)
key(42.3,5.6,'#6BCEA2','Gain');key(54.8,5.6,'#78B9DA','Loss')
txt(74,5.6,'Taxon',8.4,0,'bold')
ln(4.6,120.9,60,120.9)
ticks=c(300,200,125,100,75,50,25,0)
for(k in ticks){ln(tx(k),120.9,tx(k),122);txt(tx(k),124.3,k,7.4)}
txt(32.5,128.85,'Divergence time (Ma)',8.6,.5,'bold')
txt(73.8,128.85,'125–300 Ma compressed',7.3,0,'plain',soft)
if(!is.null(photo))fish=photoSet(photo,file.path(root,'Fig02/CG22_photos.tsv'),tree)
for(i in 1:22){
 if(!is.null(photo))add(placedPhoto(fish[[i]],66.6,H-py[i],10.5,4.35)) else dot(64,py[i],.95,clade[i])
 txt(if(is.null(photo))67 else 73,py[i],labs(tax$Taxon[i]),8.15,0,
      if(i==1)'bold.italic' else 'italic',if(i==1)green else ink)
}
# B. Two opposed scales share one zero. Per-tip counts are printed in the margins.
tag('B',98.6,5.6)
txt(115.1,5.6,'Expansion',8.3,.5,'bold',green);txt(141.3,5.6,'Contraction',8.3,.5,'bold',blue)
center=128;span=21
ex=tax$Expansion;co=tax$Contraction
stopifnot(max(ex,co)<=4000,all(ex>=0),all(co>=0))
for(i in 1:22){
 y=py[i]; p=ex[i]*span/4000;q=co[i]*span/4000
 box(center-p/2,y,p,3.14,ramp(rev(gainScale)),edge,.45)
 box(center+q/2,y,q,3.14,ramp(lossScale),edge,.45)
 txt(center-p-1.05,y,ex[i],7.55,1);txt(center+q+1.05,y,co[i],7.55,0)
}
ln(center,10.6,center,120.9)
axisx(center-span,120.9,2*span,seq(-4,4,2),'Gene families (thousands)',function(z)(z+4)/8,function(z)abs(z))
# C/D. Encode absolute counts, with only one stroke around each entire stack.
pcfill=c('#79C4AC','#67AFBB','#7CA7C8','#979DCC','#C497C3')
if(length(args)>=4) {
 pcfill=strsplit(args[4],",",fixed=TRUE)[[1]]
 stopifnot(length(pcfill)==5,all(grepl("^#[0-9A-Fa-f]{6}$",pcfill)))
}
rcfill=c('#8BCEBA','#558EBA','#BCDCE4','#B6A5D4')
stack=function(mat,x,w,mx,cols,bands){
  lo=t(apply(mat,1,function(z)c(0,cumsum(z))))*w/mx+x
  h=1.64
  if(bands)for(i in 1:21)for(k in 1:ncol(mat)){
    poly(c(lo[i,k],lo[i,k+1],lo[i+1,k+1],lo[i+1,k]),
         py[c(i,i,i+1,i+1)]+c(h,h,-h,-h),adjustcolor(cols[k],alpha.f=.36))
  }
  for(i in 1:22){
    line=lo[i,]
    for(k in 1:ncol(mat))if(mat[i,k]>0)box(mean(line[k:(k+1)]),py[i],diff(line)[k],h*2,cols[k],NA)
    box(mean(range(line)),py[i],diff(range(line)),h*2,NA,edge,.53)
    txt(max(line)+1.2,py[i],format(sum(mat[i,]),big.mark=','),7.4,0)
  }
  ln(x,10.7,x,120.9)
}
tag('C',158.6,5.6)
for(k in 1:5)key(c(166,185.4,204,218.6,239.4)[k],5.6,pcfill[k],pc[k],7.12)
stack(pm,160,87,30000,pcfill,TRUE)
axisx(160,120.9,87,seq(0,30,5),'Protein models (thousands)',function(x)x/30)
tag('D',261.5,5.6)
for(k in 1:4)key(c(272.5,289.3,307.3,323.5)[k],5.6,rcfill[k],rc[k])
stack(rm,263,74,370,rcfill,FALSE)
axisx(263,120.9,74,seq(0,350,50),'Candidate receptor proteins',function(x)x/370)
txt(350.5,4.45,'TAAR',7.7,.5,'bold',blue);txt(350.5,7.65,'screen',7.2)
shade=colorRampPalette(c('#F3F9F9','#ABDBD6','#569DB7','#1D5688'))(256)
for(i in 1:22){
 val=rm[i,'TAAR'];k=round(255*val/max(rm[,'TAAR']))+1
 box(350.5,py[i],9.6,4.42,shade[k],edge,.38)
 txt(350.5,py[i],val,7.65,.5,'bold',if(k>174)'white' else ink)
}

# E. Circular matrix, two Ward.D2 dendrograms and two distinct outer annotations.
# Same transform and seven anchor colors as the reviewed CopyNumber plate.
tag('E',3.5,139.7)
m=t(as.matrix(copy[,ids]));colnames(m)=copy$OG
stopifnot(all(m>=0),max(m)<=81,all(m==round(m)))
z=log2(1+m);rh=hclust(dist(z),method='ward.D2');ch=hclust(dist(t(z)),method='ward.D2')
tree_nodes=function(hc){
 pos=order(hc$order);nodes=vector('list',length(hc$height))
 for(i in seq_along(nodes)){
  kids=lapply(hc$merge[i,],function(j)if(j<0)list(x=pos[-j]-.5,h=0) else nodes[[j]])
  nodes[[i]]=list(x=mean(sapply(kids,'[[','x')),h=hc$height[i]/max(hc$height),kids=kids)
 }
 nodes
}
redraw=m[rh$order,ch$order,drop=FALSE];fam=copy[ch$order,]
nk=ncol(redraw);cx=83;cy=215.9;inner=29.2;outer=61.25
step=303/nk; dr=(outer-inner)/22
th=function(p)(90-step*p)*pi/180
X=function(p,r)cx+cos(th(p))*r
Y=function(p,r)cy-sin(th(p))*r
copyColors=stops('copies',c('#F5F8F9','#ADE0CD','#60B8B3','#528EB8','#5A62A0','#412C69','#241435'))
# Preserve the reviewed G02 breakpoints. Other ramps span the same log-count range.
rampCopy=if(length(copyColors)==7) {
 circlize::colorRamp2(log2(1+c(0,1,3,7,15,32,81)),copyColors)
} else {
 circlize::colorRamp2(seq(0,log2(82),length.out=length(copyColors)),copyColors,space='RGB')
}
fillCopy=function(x)substr(rampCopy(log2(1+x)),1,7)
arc=function(p,q,r,cl,l){
 pts=seq(p,q,length.out=max(3,ceiling(abs(p-q)*3)+1))
 add(linesGrob(u(X(pts,r)),v(Y(pts,r)),gp=gpar(col=cl,lwd=l/.75)))
}
ring=function(ri,ro,colors,sep,l){
 pos=rep(0:(nk-1),each=8)+rep(c(seq(0,1,length.out=4),seq(1,0,length.out=4)),nk)
 rr=rep(c(rep(ri,4),rep(ro,4)),nk)
 add(polygonGrob(u(X(pos,rr)),v(Y(pos,rr)),id=rep(1:nk,each=8),
   gp=gpar(fill=colors,col=sep,lwd=l/.75,linejoin='round')))
}
ctr=outer-dr*(1:22-.5)
for(i in 1:22)ring(ctr[i]-dr/2,ctr[i]+dr/2,fillCopy(redraw[i,]),'#FFFFFFD9',.185)
callCol=c(Expansion='#16956B',Contraction='#327EB6')
ring(outer+.55,outer+2.45,callCol[fam$Call],'#FFFFFF',.12)
for(r in c(outer,inner,outer+.55,outer+2.45))arc(0,nk,r,ink,.42)
for(i in c(0,nk))ln(X(i,inner),Y(i,inner),X(i,outer),Y(i,outer),ink,.46)
tr=function(h)inner-.6-8.4*sqrt(h)
for(nd in tree_nodes(ch)){
  p=sapply(nd$kids,'[[','x'); r=tr(nd$h)
  arc(p[1],p[2],r,soft,.34)
  for(k in 1:2){
    rr=tr(nd$kids[[k]]$h)
    ln(X(p[k],r),Y(p[k],r),X(p[k],rr),Y(p[k],rr),soft,.34)
  }
}
for(nd in tree_nodes(rh)){
 ys=cy-outer+sapply(nd$kids,'[[','x')*dr;xx=cx-.5-5.8*nd$h
 ln(xx,ys[1],xx,ys[2],ink,.40)
 for(k in 1:2)ln(xx,ys[k],cx-.5-5.8*nd$kids[[k]]$h,ys[k],ink,.4)
}
for(i in 1:22){
 yy=143.4+(i-1)*2.45
 ln(cx-10.8,yy,cx-6.7,cy-ctr[i],'#769099',.30)
 txt(cx-11.5,yy,labs(tax$Taxon[rh$order[i]]),6.32,1,
   if(rh$order[i]==1)'bold.italic' else 'italic',if(rh$order[i]==1)green else ink)
}
hit=match(changes$FamilyID,fam$OG)
stopifnot(!anyNA(hit),length(unique(hit))==20)
hit=sort(hit); p=hit-.5; pos=p
for(k in 2:length(p))pos[k]=max(pos[k-1]+2.48,pos[k])
for(k in (length(p)-1):1)pos[k]=min(pos[k],pos[k+1]-2.48)
for(k in seq_along(hit)){
  i=hit[k]; q=pos[k];deg=90-step*q;flip=deg< -90
  cl=if(fam$Call[i]=='Expansion')green else blue
  r0=outer+3.5; r1=outer+6.35
  ln(X(p[k],r0),Y(p[k],r0),X(q,r1),Y(q,r1),cl,.44)
  dot(X(p[k],r0),Y(p[k],r0),.44,cl,edge,.34)
  txt(X(q,r1+.5),Y(q,r1+.5),fam$Display[i],7.05,as.numeric(flip),'bold',cl,deg+180*flip)
}
txt(cx,cy-10.9,'Copy number',8.3,.5,'bold')
barGradient=function(x,y,w,colors,h=2.85)box(x+w/2,y,w,h,ramp(colors),edge,.45)
barGradient(cx-15.7,cy-6.6,31.4,fillCopy(82^seq(0,1,length.out=128)-1))
for(i in c(0,1,3,7,15,32,81)){
 x=cx-15.7+31.4*log1p(i)/log(82);ln(x,cy-5.15,x,cy-4.4)
 txt(x,cy-2.6,i,6.65)
}
txt(cx,cy+2.3,'P. argenteus',8.0,.5,'bold.italic')
key(cx-12.2,cy+7.1,callCol[1],'Gain',7.2);key(cx+2,cy+7.1,callCol[2],'Loss',7.2)
dot(cx-10.3,cy+11.65,.44,ink);txt(cx-8.35,cy+11.65,'Top 10 per group',6.8,0)
# F. Native split-window synteny. Alignment geometry comes from the oriented links table.
tag('F',166.4,139.7)
sites=unique(win$row); offsets=setNames(win$display_offset_bp,win$window)
stopifnot(identical(sites,counts$row),all(counts$taxon==tax$Taxon[match(sites,ids)]),
 nrow(win)==9,nrow(genes)==74,identical(sites,c('Pa','Pe','Pm','Pp','Pl','Pc','Pg')),
 identical(win$window[1],'Pa'),identical(win$scaffold[1],'Chr11'),
 all(win$taxon==tax$Taxon[match(win$row,ids)]), !anyDuplicated(win$window),
 all(win$row[match(links$seq_id,win$window)]==sites[8-links$y]),all(win$row[match(links$seq_id2,win$window)]==sites[8-links$yend]),
 nrow(links)==190,all(links$y-links$yend==1),all(links$y%in%2:7),
 all(genes$seq_id%in%win$window),all(genes$strand%in%c('+','-')),
 all(as.numeric(table(factor(genes$seq_id,levels=win$window)))==win$arrows),
 all(tapply(win$arrows,win$row,sum)[sites]==counts$candidates),all(win$shown_bp+win$display_offset_bp<=194700))
xStart=205.4; scale=(354.5-xStart)/194700
gx=function(x)xStart+scale*x
gx0=function(s,x)gx(offsets[s]+x)
gy=function(lev)147.2+8.18*(7-lev)
seqy=setNames(gy(8-match(win$row,sites)),win$window)
txt(178.3,139.7,'Assembly',7.6)
txt(195.6,139.7,'Local TAAR',7.6)
txt(xStart,139.7,win$scaffold[1],8.1,0,'bold');txt(xStart+10.1,139.7,paste(format(win$shown_bp[1],big.mark=','),'bp'),7.7,0)
key(244,139.7,'#31B28D','TAAR (+)')
key(264,139.7,'#F6A458','TAAR (−)')
key(284,139.7,ink,'Anchor')
key(301.5,139.7,'#A8BCC9','Assembly gap')
segX=354.5-scale*20000
ln(segX,140.8,354.5,140.8,ink,.82);ln(c(segX,354.5),140.1,c(segX,354.5),141.5)
txt((segX+354.5)/2,138.2,'20 kb',7.1)
t=seq(0,1,length.out=28);ease=t*t*(3-2*t)
eff=3*(1-t)^2*t*.39+3*(1-t)*t^2*.61+t^3
for(i in order(links$band_colour!='#DCE3E7')){
 row=links[i,]
 xx=c(row$x+(row$xmin-row$x)*ease,rev(row$xend+(row$xmax-row$xend)*ease))
 yy=gy(row$y)+2.57+(8.18-2.57-1.16)*c(eff,rev(eff))
 poly(gx(xx),yy,adjustcolor(row$band_colour,alpha.f=if(row$band_colour=='#DCE3E7').77 else .96))
}
for(s in win$window){
 yy=seqy[s]
 d=gc[gc$seq_id==s,]
 run=cumsum(c(TRUE,d$start[-1]-head(d$end,-1)>1))
 for(piece in split(d,run)){
   xx=gx0(s,(piece$start-1+piece$end)/2)
   zz=yy+1.74-(piece$score-.40)*3.1
   poly(c(xx[1],xx,tail(xx,1)),c(yy+1.74,zz,yy+1.74),'#6892A9')
   ln(xx[1],yy+1.74,tail(xx,1),yy+1.74,'#47758E',.2)
 }
 ln(gx0(s,0),yy,gx0(s,win$shown_bp[match(s,win$window)]),yy,ink,.6)
}
for(k in 1:nrow(gaps)){
 r=gaps[k,];s=r$seq_id
 box(gx0(s,(r$start-1+r$end)/2),seqy[s],scale*(r$end-r$start+1),1.75,'#A8BCC9','#385566',.27)
}
for(s in c('Pc_R','Pg_R'))for(j in c(-.46,.46)){
 xx=gx0(s,-4250)+j;ln(xx-.31,seqy[s]+.91,xx+.31,seqy[s]-.91,ink,.65)
}
for(k in 1:nrow(anchors)){
 r=anchors[k,];s=r$seq_id
 box(gx0(s,if(r$name=='Left')0 else win$shown_bp[match(s,win$window)]),seqy[s],1.48,1.90,ink)
}
for(k in 1:nrow(genes)){
 r=genes[k,]; s=r$seq_id; xx=gx0(s,r$start-1);dx=scale*(r$end-r$start+1)
 tail=dx-min(.72,.78*dx); q=c(0,tail,tail,dx,tail,tail,0)
 poly(if(r$strand=='+')xx+q else xx+dx-q,seqy[s]+c(-.49,-.49,-1.07,0,1.07,.49,.49),
      if(r$strand=='+')'#31B28D' else '#F6A458','#112935',.35)
}
for(k in 1:7){
 y=gy(8-k)
 txt(185.7,y,labs(counts$taxon[k]),7.9,1,'italic')
 w=counts$candidates[k]*.65
 box(188+w/2,y,w,2.73,ramp(c('#CBEFE6','#238C81')),edge,.46)
 txt(189.05+w,y,counts$candidates[k],7.6,0)
}
key(188.5,203.5,'#DCE3E7','Aligned DNA')
key(216,203.5,'#7CC5AD','Aligned TAAR (+)')
key(248.8,203.5,'#EEAA78','Aligned TAAR (−)')
txt(283.2,203.5,'//',9,.5,'bold');txt(286,203.5,'Scaffold break',7.4,0)
poly(c(312,313,314,315,316,317,318),c(204,203,204,201.9,203.4,202.9,204),'#6892A9')
txt(319.5,203.5,'GC (300 bp, 40% baseline)',7.35,0)

# G. Use the 20 originally selected rows, including the original boundary tie choices.
tag('G',166.4,213.8)
txt(175,213.7,'P. argenteus',8.65,0,'bold.italic')
txt(198,213.7,'Copy change from parent',8.2,0)
ta=changes[changes$FamilyID=='OG0000006',]
stopifnot(nrow(ta)==1,ta$Family=='TAAR',ta$Direction=='Expansion',ta$Order==1)

for(j in 1:2){
 dir=c('Expansion','Contraction')[j]; rows=changes[changes$Direction==dir,]
 rows=rows[order(rows$Order),];x=c(185,232)[j]
 fill=c('#93D9BD','#A0CBE2')[j];cl=c(green,blue)[j]
 box(x+1.55,220.9,40.3,5.55,c('#D5F2E9','#DFEEF9')[j],edge,.44)
 txt(x+1.55,220.9,dir,8.35,.5,'bold',cl)
 for(i in 1:10){
  yy=228.3+(i-1)*6.06; k=rows$Change[i]
  if(j==1 && i==1){
    txt(x-1.6,yy-1.05,rows$Family[i],7.65,1,'bold',green)
    txt(x-1.6,yy+1.42,ta$FamilyID,6.2,1,'plain',soft)
  } else txt(x-1.6,yy,rows$Family[i],7.9,1,if(i==1)'bold' else 'plain')
  dx=abs(k)*1.65
  box(x+dx/2,yy,dx,2.13,ramp(c('#F4FAFC',fill,cl)),edge,.38)
  dot(x+dx,yy,2.22,fill,edge,.55)
  txt(x+dx,yy,sprintf('%+d',k),if(abs(k)>=10)6.05 else 7.35,.5,'bold')
 }
 ln(x,225.5,x,286.4)
 axisx(x,286.4,19.8,seq(0,12,4),'Copies',function(q)q/12)
}
# H. Direct measured median CPM on a log1p color scale; discrete library detections
# determine symbol AREA. Zero hits remain blank; no inference about independence.
tag('H',261.5,213.8)
lev=unique(expr$interval); st=LETTERS[1:6]
stopifnot(length(lev)==14,nrow(expr)==84,!anyNA(expr$stage),!anyNA(expr$interval),all(table(expr$interval,expr$stage)==1),setequal(expr$stage,st),
  identical(unique(expr$interval[expr$chr11_cluster==1]),lev[1:6]))
tone=colorRampPalette(stops('expression',c('#F3F9F5','#A3DFCD','#48AB9F','#075451')))(512)
area=function(n)1.99*sqrt(n/3)
mix=function(v)log1p(v)/log1p(128)
for(j in 1:2){
 tp=c('JO','JT')[j]; xx=c(284.8,322.2)[j]+(0:5)*5.82
 box(mean(xx),213.9,34.85,5,c('#C1E7DB','#D6E8F2')[j],edge,.49)
 txt(mean(xx),213.9,tp,8.75,.5,'bold')
 cols=paste0(tp,1:3,'_CPM')
 med=expr[[paste0(tp,'_median')]]; hits=expr[[paste0(tp,'_detected')]]
 stopifnot(all(abs(med-apply(expr[cols],1,median))<1e-6),
   all(hits==rowSums(expr[cols]>0)),all(med>=0 & med<=128))
 for(i in 1:14){
  yy=220.4+(i-1)*4.42+ifelse(i>6,1.12,0)
  idx=match(paste(lev[i],st),paste(expr$interval,expr$stage))
  if(j==1)txt(279.6,yy,lev[i],7.35,1)
  for(k in 1:6){
   ix=idx[k]; q=hits[ix]
   if(q>0)dot(xx[k],yy,area(q),tone[1+round(511*mix(med[ix]))],edge,.52)
  }
 }
 for(k in 1:6)txt(xx[k],283,st[k],7.65)
}
txt(272.5,213.9,'Interval',7.8,.5,'bold')
for(i in 1:2){
 n=c(6,8)[i];y0=c(220.4,220.4+4.42*6+1.12)[i]
 box(262.35,y0+(n-1)*2.21,2.36,(n-1)*4.42+4.0,c('#F3BE8F','#D4E2EC')[i],edge,.4)
 key(c(262.7,280.5)[i],289.6,c('#F3BE8F','#D4E2EC')[i],c('Chr11','Other')[i])
}
txt(272,283,'Stage',7.55)
txt(301,288.5,'Positive',7.15)
txt(301,291.6,'libraries',7.15)
for(i in 1:3){
 xx=304.6+4.55*i
 dot(xx,289.3,area(i),if(is.null(scales$expression) || identical(scales$expression[1],'#F3F9F5')) '#90CBBD' else '#D9DFE3',edge,.52)
 txt(xx,293.8,i,6.9)
}
txt(340,286.8,'Median CPM',7.15)
barGradient(325,290,30,tone,2.35)
for(k in c(0,1,10,128)){
 xx=325+30*mix(k);ln(xx,291.18,xx,291.97)
 txt(xx,293.92,k,6.75)
}
# Preserve track order, values, marks and replay context beside the exploratory plate.
saveTab=function(df,name)write.table(df,file.path(dest,name),sep='\t',quote=FALSE,row.names=FALSE)
labels=do.call(rbind,xy)
# Include ink metrics in millimetres for two-dimensional collision testing.
measure=function(text,face,pt){
 gi=systemfonts::glyph_info(text,family=font,weight=if(grepl('bold',face))'bold' else 'normal',
        italic=grepl('italic',face),size=pt,res=720)
 bounds=do.call(rbind,gi$bbox)
 25.4/720*c(sum(gi$x_advance),max(bounds[,4])-min(bounds[,3]))
}
wh=t(mapply(measure,labels$text,labels$face,labels$pt))
labels$width_mm=wh[,1];labels$height_mm=wh[,2]
saveTab(labels,'labels.tsv')
saveTab(data.frame(label=c(pc,rc,'TAAR (+)','TAAR (-)','Gain','Loss','Chr11','Other'),
 color=c(pcfill,rcfill,'#31B28D','#F6A458','#6BCEA2','#78B9DA','#F3BE8F','#D4E2EC')),'palette.tsv')
saveTab(data.frame(Sample=ids,Taxon=tax$Taxon,Version=tax$Version,y_mm=py[1:22],
 expansion=ex,contraction=co,proteins=rowSums(pm),receptor_candidates=rowSums(rm),
 TAAR_screen=rm[,'TAAR'],OG0000006=as.numeric(copy[copy$OG=='OG0000006',ids])),'mapping.tsv')
saveTab(data.frame(OG=fam$OG,display=fam$Display,status=fam$Call,t(redraw),check.names=FALSE),'ring.tsv')
# Prepared table geometry uses the same keys as the reviewed references. This is a
# trial figure only, without CP3 authorization or automated claims of CP4 approval.
stopifnot(min(labels$pt)>=6,all(labels$x>0 & labels$x<W & labels$y>0 & labels$y<H),
  all(c('A','B','C','D','E','F','G','H')%in%labels$panel))
picture=gTree(children=do.call(gList,g))
render=function(){grid.newpage();grid.draw(picture);invisible(dev.off())}
if (capabilities('aqua')) {
 grDevices::quartz(type='pdf',file=file.path(dest,'Pampus.pdf'),width=W/25.4,height=H/25.4,family=font,bg='white')
} else {
 grDevices::cairo_pdf(file.path(dest,'Pampus.pdf'),width=W/25.4,height=H/25.4,family=font,bg='white',fallback_resolution=450)
}
render()
ragg::agg_png(file.path(dest,'Pampus.png'),width=W,height=H,units='mm',res=360,background='white')
render()
writeLines(capture.output(sessionInfo()),file.path(dest,'runtime.txt'))
