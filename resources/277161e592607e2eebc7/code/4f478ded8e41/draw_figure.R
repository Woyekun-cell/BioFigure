library(grid)
palette6=c(HH='#C14C43',HM='#E99845',LM='#8261AA',LL='#C6AD51',MH='#316AAF',ML='#178372')
levels3=c(L='#F6F8FB',M='#91D4CB',H='#006860')
key=function(z)paste0('T',substr(z,1,1),'R',substr(z,2,2))
read_data=function(dir)list(n=read.csv(file.path(dir,'nodes.csv')),g=read.csv(file.path(dir,'groups.csv')))
plan=function(n,g){
 stopifnot(!anyDuplicated(n$id),!anyDuplicated(g$group),sum(is.na(n$parent))==1,all(na.omit(n$parent)%in%n$id),
  !anyNA(g[,setdiff(names(g),'N')]),all(g$class%in%names(palette6)),all(as.matrix(g[paste0('F',1:7)])%in%names(levels3)),all(na.omit(g$N)>0))
 pools=split(g,g$pool)
 stopifnot(all(vapply(pools,function(a)sum(!is.na(a$N))==1 && length(unique(a$class))==1,logical(1))))
 paths=list();visited=c();ord=c();counts=matrix(0,nrow(n),6,dimnames=list(n$id,names(palette6)))
 walk=function(i,r,depth){
  stopifnot(!i%in%visited,length(r)>0,depth<=5)
  visited<<-c(visited,i)
  a=g[r,];counts[as.character(i),]<<-sapply(names(palette6),function(k)sum(a$N[a$class==k],na.rm=TRUE))
  children=n[which(n$parent==i),];f=NA
  if(nrow(children)){
   stopifnot(depth<=4,length(unique(children$feature))==1)
   f=children$feature[1];v=g[[paste0('F',f)]][r]
   targets=lapply(children$level,function(l)r[v%in%strsplit(l,'')[[1]]])
   stopifnot(identical(sort(unlist(targets)),sort(r)),all(lengths(targets)>0))
   ids=order(sapply(targets,function(q)mean(g$group[q])))
   for(j in ids)walk(children$id[j],targets[[j]],depth+1)
  }else{
   a=a[order(a$group),];ord<<-c(ord,a$group)
   for(k in unique(a$pool))stopifnot(all(pools[[as.character(k)]]$group%in%a$group))
  }
  paths[[as.character(i)]]<<-list(rows=a$group,depth=depth,f=f,children=children$id)
 }
 root=n$id[is.na(n$parent)];walk(root,seq_len(nrow(g)),0)
 stopifnot(setequal(visited,n$id),identical(sort(ord),sort(g$group)),all(counts[as.character(root),]==unlist(n[n$id==root,names(palette6)])))
 g=g[match(ord,g$group),];stopifnot(!anyDuplicated(rle(g$pool)$values))
 list(n=n,g=g,paths=paths,counts=counts,root=root)
}
ink='#27384C'
txt=function(x,y,s,sz=8,b=FALSE,col=ink,rot=0,just='centre')grid.text(s,x,y,default.units='native',rot=rot,just=just,gp=gpar(fontfamily='Arial',fontsize=sz,fontface=if(b)'bold' else 'plain',col=col))
seg=function(x,y,u,v,col=ink,lwd=1.05)grid.segments(x,y,u,v,default.units='native',gp=gpar(col=col,lwd=lwd))
rect=function(x,y,w,h,fill,border=NA)grid.rect(x,y,w,h,default.units='native',gp=gpar(col=border,fill=fill,lwd=1.05))
circ=function(x,y,r,fill)grid.circle(x,y,r,default.units='native',gp=gpar(col=ink,lwd=1.02,fill=fill))
ring=function(x,y,counts,r){
 q=c(0,cumsum(counts))/sum(counts)
 for(j in which(counts>0)){
  a=seq(q[j],q[j+1],length.out=100)*2*pi
  grid.polygon(c(x,x+r*sin(a)),c(y,y-r*cos(a)),default.units='native',gp=gpar(fill=palette6[j],col=NA))
 }
 circ(x,y,r,NA);grid.circle(x,y,r*.63,default.units='native',gp=gpar(col=NA,fill='white'));txt(x,y,sum(counts),8,TRUE)
}
draw=function(p){
 pushViewport(viewport(xscale=c(0,210),yscale=c(182,0)))
 g=p$g;n=p$n;paths=p$paths;dy=139/nrow(g);stopifnot(dy>=6.5)
 y=setNames(29+dy*(seq_len(nrow(g))-.5),g$group)
 y=y-1.45;cy=sapply(paths,function(a)mean(range(y[as.character(a$rows)])))
 cx=sapply(paths,function(a)21.3+25.7*a$depth)
 for(id in names(paths)){
  a=paths[[id]];x=cx[id];v=cy[id];kids=as.character(a$children)
  if(!length(kids))next
  fork=x+8;seg(x,v,fork,v);seg(fork,min(cy[kids]),fork,max(cy[kids]))
  for(k in kids){
   d=paths[[k]];yy=cy[k];lev=n$level[n$id==as.numeric(k)]
   tag=switch(lev,LM='L/M',MH='M/H',lev)
   if(length(d$children)){
    seg(fork,yy,cx[k],yy);rect(cx[k]-12.15,yy-7.15,5.6,3.9,'white',ink);txt(cx[k]-12.15,yy-7.15,tag,8,TRUE)
   }else{
    rows=g[g$group%in%d$rows,];m=sapply(split(rows,rows$pool),function(z)mean(y[as.character(z$group)]))
    q=if(length(m)>1)fork+12 else 139
    seg(fork,yy,q,yy);seg(q,min(m),q,max(m));seg(q,m,139,m)
    rect(fork+ifelse(a$depth<=1,ifelse(length(m)==1,16,6),3.7),yy,6.6,4.1,'white',ink);txt(fork+ifelse(a$depth<=1,ifelse(length(m)==1,16,6),3.7),yy,tag,8,TRUE)
   }
  }
 }
 labs=c('Clust. /\n3′UTR','ΣB','ΔΣB','Sites /\nclust.','Dist.\nPAS','UTR\nlength','RNA\nlevel')
 for(id in names(paths)){
  a=paths[[id]];if(!length(a$children))next
  x=cx[id];v=cy[id];r=if(a$depth==0)4.75 else 4.4
  ring(x-12.15,v,p$counts[id,],r)
  if(id==p$root)seg(x-7.65,v,x-7,v)
  grid.polygon(x+c(-7.4,0,7.4,0),v+c(0,-6.4,0,6.4),default.units='native',gp=gpar(fill='white',col=ink,lwd=1.15))
  txt(x,v,labs[a$f],8,a$f %in% c(2,3))
 }
 old=y;g=g[order(g$group),];y=setNames(unname(y)+1.45,g$group)
 routes=do.call(rbind,lapply(split(g,g$pool),function(z)c(mean(old[as.character(z$group)]),mean(y[as.character(z$group)]))))
 routes=routes[order(abs(routes[,1]-routes[,2]),decreasing=TRUE),,drop=FALSE]
 lanes=list();laneid=integer(nrow(routes))
 for(j in seq_len(nrow(routes))){
  a=routes[j,1];b=routes[j,2];u=sort(c(a,b))
  l=1
  while(l<=length(lanes)&&any(vapply(lanes[[l]],function(z)max(z[1],u[1])<=min(z[2],u[2])+.2,logical(1))))l=l+1
  if(l>length(lanes))lanes[[l]]=list()
  lanes[[l]]=c(lanes[[l]],list(u));routes[j,1]=a
  laneid[j]=l
 }
 for(l in seq_along(lanes))for(j in which(laneid==l)){
  a=routes[j,1];b=routes[j,2];xx=139.4+6.1*l/(length(lanes)+1)
  for(k in 1:2)grid.lines(c(139,xx,xx,148),c(a,a,b,b),default.units='native',gp=gpar(col=c('white',ink)[k],lwd=c(2.6,.84)[k],lineend='butt'))
 }
 for(z in split(g,g$pool)){
  yy=y[as.character(z$group)];v=mean(yy);col=palette6[z$class[1]]
  if(length(yy)>1){seg(151,min(yy),151,max(yy));seg(151,yy,153,yy)}
  circ(148,v,3.05,col);txt(148,v,sum(z$N,na.rm=TRUE),8,TRUE,if(z$class[1]%in%c('HM','LL'))ink else 'white')
 }
 headers=c('Clusters/3′UTR','ΣB','ΔΣB','Sites/cluster','Distance to PAS','UTR length','RNA level')
 for(j in seq_along(headers)){
  xx=153+(j-.5)*5.05;txt(xx,27.5,headers[j],8,TRUE,rot=90,just='left')
  rect(xx,y,5.05,dy,levels3[g[[paste0('F',j)]]],ink)
 }
 txt(193,27.5,'Group',8,TRUE,rot=90,just='left');txt(201,27.5,'Functional\nmRNA class',8,TRUE,rot=90,just='left')
 txt(193,y,g$group,8,TRUE);runs=rle(g$class);bounds=29+c(0,cumsum(runs$lengths))*dy
 seg(201,29,201,168);seg(198.6,bounds,203.4,bounds)
 for(i in seq_along(runs$values)){
  v=mean(bounds[i:(i+1)]);rect(201,v,11.4,4.8,'white',ink)
  z=strsplit(key(runs$values[i]),'')[[1]]
  txt(201+c(-3.25,-1.1,1.1,3.25),v,z,8,TRUE,c(T=ink,R=ink,H='#AD382D',M='#14725B',L='#255C9B')[z])
 }
 txt(4,175,'Functional class',8,TRUE,just='left')
 for(j in 1:6){x=31+(j-1)*17;circ(x,175,1.66,palette6[j]);txt(x+2.6,175,key(names(palette6)[j]),just='left')}
 txt(136,175,'Feature level',8,TRUE,just='left')
 for(j in 1:3){x=c(158,171,190)[j];rect(x,175,4,3.5,levels3[j],ink);txt(x+3,175,c('Low','Medium','High')[j],just='left')}
 popViewport()
}
render=function(p,out){
 dir.create(out,showWarnings=FALSE,recursive=TRUE)
 obj=grid.grabExpr(draw(p),device=function(width,height)ragg::agg_capture(width=width,height=height,units='in',res=100),width=210/25.4,height=182/25.4,wrap=TRUE,wrap.grobs=TRUE)
 fig=cowplot::ggdraw()+cowplot::draw_grob(obj)
 ragg::agg_png(file.path(out,'figure.png'),width=210,height=182,units='mm',res=300,bg='white');print(fig);dev.off()
 pdf=file.path(out,'figure.pdf')
 if(capabilities('aqua'))quartz(type='pdf',file=pdf,width=210/25.4,height=182/25.4,family='Arial',bg='white') else cairo_pdf(pdf,width=210/25.4,height=182/25.4,family='Arial',bg='white')
 print(fig);dev.off()
 write.csv(p$g[order(p$g$group),],file.path(out,'ordered.csv'),row.names=FALSE)
 write.csv(data.frame(id=p$n$id,source=p$n$Frequency,routed=rowSums(p$counts),p$counts),file.path(out,'audit.csv'),row.names=FALSE)
}
if(sys.nframe()==0){args=commandArgs(TRUE);render(do.call(plan,read_data(args[1])),args[2])}
