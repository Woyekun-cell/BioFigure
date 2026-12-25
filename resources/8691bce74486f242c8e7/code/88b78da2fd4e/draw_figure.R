library(grid)
cols=c('#254862','#417F9D','#61ABBE','#65BFB7','#80CCA9','#46AF8B')
stops=c(0,.25,.5,.64,.75,1)
ramp=function(t){
 z=apply(t(col2rgb(cols)),2,function(v)approx(stops,v,t)$y)
 rgb(z[,1],z[,2],z[,3],maxColorValue=255)
}
plan=function(d,h){
 stopifnot(nrow(d)>0,nrow(h)>2,all(is.finite(as.matrix(d))),all(is.finite(as.matrix(h))),all(d$radius>0),all(d$tone>=0 & d$tone<=1),all(table(h$group)>=3))
 d=d[order(d$tone,d$x,d$y),];d$fill=ramp(d$tone)
 list(d=d,h=h)
}
draw=function(p){
 pushViewport(viewport(xscale=c(-12,1092),yscale=c(0,897)))
 X=function(x)unit(x,'native');Y=function(y)X(877-y)
 ink='#182735';bg='#DEEDE7'
 lab=function(x,y,t,a='centre',rot=0)grid.text(t,X(x),Y(y),just=c(a,'centre'),rot=rot,gp=gpar(fontfamily='Arial',fontsize=8.5,col=ink))
 for(v in split(p$h,p$h$group))grid.polygon(X(v$x),Y(v$y),gp=gpar(fill=bg,col=NA))
 with(p$d,grid.circle(X(x),Y(y),X(radius),gp=gpar(fill=fill,col=NA)))
 for(i in 1:2)grid.lines(X(c(66,c(137,66)[i])),Y(c(810,c(810,739)[i])),arrow=arrow(length=unit(1.25,'mm'),type='closed'),gp=gpar(col=ink,fill=ink,lwd=1.25))
 lab(104,840,'UMAP1');lab(34,774,'UMAP2',rot=90)
 grid.circle(X(c(211,229,247)),Y(772),X(7),gp=gpar(fill=cols[c(1,3,6)],col=ink,lwd=.6))
 lab(266,772,'Generations','left');lab(266,826,'Prompts','left')
 a=seq(0,2*pi,length.out=90);k=1+.12*cos(5*a)+.1*sin(3*a)
 grid.polygon(X(229+24*k*cos(a)),Y(826+16*k*sin(a)),gp=gpar(fill=bg,col='#9EBEB6',lwd=.6))
 lab(887,762,'% Sequence identity to training')
 u=seq(0,1,length.out=200)
 grid.rect(X(777+220*u),Y(818),X(2.3),X(16),gp=gpar(fill=ramp(u),col=NA))
 grid.rect(X(887),Y(818),X(221),X(16),gp=gpar(fill=NA,col=ink,lwd=.9))
 tick=seq(777,997,55);lab(tick,789,c('<20','40','60','80','100'))
 grid.segments(X(tick),Y(803),X(tick),Y(810),gp=gpar(col=ink,lwd=1))
 popViewport()
}
render=function(p,out){
 dir.create(out,showWarnings=FALSE,recursive=TRUE)
 obj=grid.grabExpr(draw(p),device=function(width,height)ragg::agg_capture(width=width,height=height,units='in',res=100),width=160/25.4,height=130/25.4,wrap=TRUE,wrap.grobs=TRUE)
 fig=ggplot2::ggplot()+ggplot2::annotation_custom(obj)+ggplot2::theme_void()
 ragg::agg_png(file.path(out,'figure.png'),width=160,height=130,units='mm',res=300,bg='white');print(fig);dev.off()
 pdf=file.path(out,'figure.pdf')
 if(capabilities('aqua'))quartz(type='pdf',file=pdf,width=160/25.4,height=130/25.4,family='Arial',bg='white') else cairo_pdf(pdf,width=160/25.4,height=130/25.4,family='Arial',bg='white')
 print(fig);dev.off()
 write.csv(p$d,file.path(out,'ordered.csv'),row.names=FALSE)
 write.csv(data.frame(display_marks=nrow(p$d),contours=length(unique(p$h$group))),file.path(out,'audit.csv'),row.names=FALSE)
}
if(sys.nframe()==0){args=commandArgs(TRUE);render(plan(read.csv(file.path(args[1],'marks.csv')),read.csv(file.path(args[1],'contours.csv'))),args[2])}
