library(grid)
pal=c(gold='#C39815',lime='#89AA38',cyan='#149BB4',mist='#78BDB6',navy='#235496',mauve='#AD638B',plum='#5C4895',rose='#EF9996',red='#B62651',coral='#D56858',amber='#D97125',rust='#B14D22',forest='#106050',leaf='#219174')
ink='#162431'; highlight='#006860'
read_data=function(d)list(n=read.csv(file.path(d,'nodes.csv')),bands=read.csv(file.path(d,'bands.csv')),meta=read.csv(file.path(d,'summary.csv')))
plan=function(n,bands,meta){
 stopifnot(nrow(n)>1,!anyDuplicated(n$gene),all(nzchar(n$gene)),is.logical(n$predicted),!anyNA(n$predicted),all(unlist(strsplit(n$parts,':'))%in%names(pal)),all(bands$end>bands$start),nrow(meta)==1,abs(meta$opened+meta$closed-1)<1e-7,all(c(meta$opened,meta$closed)>=0))
 n=n[order(n$rank),];stopifnot(!anyDuplicated(n$rank))
 if(!all(c('x','y','lx','ly','align')%in%names(n))){
 a=seq_len(nrow(n))*2*pi/nrow(n)
 n$x=387+125*cos(a);n$y=258+125*sin(a)
 n$lx=387+142*cos(a);n$ly=258+142*sin(a)
 n$align=ifelse(abs(cos(a))<.25,'c',ifelse(cos(a)>0,'l','r'))
 }
 stopifnot(!anyNA(n[,c('x','y','lx','ly','align')]),all(n$align%in%c('l','r','c')),min(dist(n[,c('x','y')]))>12)
 list(n=n,b=bands,m=meta)
}
draw=function(p){
 pushViewport(viewport(xscale=c(0,740),yscale=c(493,7)))
 u=function(v)unit(v,'native')
 label=function(x,y,t,a='c',s=12,b=FALSE,col=ink)grid.text(t,u(x),u(y),just=c(c(l='left',r='right',c='centre')[[a]],'centre'),gp=gpar(fontfamily='Arial',fontsize=s*.825,fontface=if(b)2 else 1,col=col))
 line=function(x,y,X,Y,col=ink,w=1.65)grid.lines(u(c(x,X)),u(c(y,Y)),gp=gpar(col=col,lwd=w))
 arc=function(x,y,r,start,end,fill,inner=0){
  a=seq(start,end,length.out=max(12,ceiling(end-start)))*pi/180
  grid.polygon(u(x+c(r*cos(a),inner*cos(rev(a)))),u(y+c(r*sin(a),inner*sin(rev(a)))),gp=gpar(fill=fill,col=NA))
 }
 circle=function(x,y,r,f,col,w)grid.circle(u(x),u(y),u(r),gp=gpar(col=col,fill=f,lwd=w))
 circle(383,254,178,'#E8EFF4',NA,0)
 arc(387,258,179,p$m$start,p$m$end,'#FDE5DD')
 for(i in seq_len(nrow(p$b)))with(p$b[i,],arc(383,254,r,start,end,fill,r-11))
 for(i in seq_len(nrow(p$n)))with(p$n[i,],{
  edge=if(predicted)highlight else ink
  line(387,258,x,y,edge,if(predicted)2.1 else 1.55)
  vals=strsplit(parts,':')[[1]];k=length(vals)
  for(j in seq_len(k))arc(x,y,5.6,90+(j-1)*360/k,90+j*360/k,pal[vals[j]])
  circle(x,y,5.6,NA,if(predicted)highlight else '#3E4751',if(predicted)1.9 else .52)
  label(lx,ly,gene,align)
 })
 circle(387,258,30,'white',ink,1.8);label(387,258,p$m$hub,s=13,b=TRUE)
 for(i in which(!is.na(p$b$title)))with(p$b[i,],{
  if(!is.na(x1))line(x1,y1,x2,y2,w=2)
  # Keep peripheral labels close to the leader ends.
  if(title=='Proliferative') tx=110
  if(title=='AC-like') tx=217
  if(title=='Gliosis–hypoxia') tx=630
  if(title=='Neuronal-like') {tx=507;ty=33}
  label(tx,ty,title,s=13)
 })
 badge=function(x,y,w,t,f,rate,rx){
 grid.roundrect(u(x),u(y),u(w),unit(6.2,"mm"),r=unit(1,"mm"),gp=gpar(fill=f,col=NA))
 label(x,y,t,s=13);label(rx,y+23,sprintf('%.0f%%',100*rate),s=14)
 }
 badge(674,79,108,'Activated TRs','#FBDDD3',p$m$opened,712)
 badge(75,369,116,'Repressed TRs','#D8E5EF',p$m$closed,34)
 line(68,455,89,455,highlight,2.5);circle(89,455,4.6,'white',highlight,2.2)
 label(100,451,'scDORI','l',12);label(100,468,'predicted','l',12)
 popViewport()
}
render=function(p,out){
 dir.create(out,showWarnings=FALSE,recursive=TRUE)
 obj=grid.grabExpr(draw(p),device=function(width,height)ragg::agg_capture(width=width,height=height,units='in',res=100),width=210/25.4,height=138/25.4,wrap=TRUE,wrap.grobs=TRUE)
 fig=cowplot::ggdraw()+cowplot::draw_grob(obj)
 ragg::agg_png(file.path(out,'figure.png'),width=210,height=138,units='mm',res=300,bg='white');print(fig);dev.off()
 pdf=file.path(out,'figure.pdf')
 if(capabilities('aqua'))quartz(type='pdf',file=pdf,width=210/25.4,height=138/25.4,family='Arial',bg='white') else cairo_pdf(pdf,width=210/25.4,height=138/25.4,family='Arial',bg='white')
 print(fig);dev.off()
 write.csv(p$n,file.path(out,'ordered.csv'),row.names=FALSE)
 write.csv(p$m,file.path(out,"audit.csv"),row.names=FALSE)
}
if(sys.nframe()==0){args=commandArgs(TRUE);render(do.call(plan,read_data(args[1])),args[2])}
