# Williams et al. Nature (2025), Fig. 4a | 10.1038/s41586-025-09580-0
# https://github.com/shahcompbio/spectrum_cfdna_figures/blob/076281373393e6922652371262f5975af9a41a30/scripts/Figure04_mullerplots.Rmd
# Time series section of panel 4a only. OV-044 clone fractions, cfDNA, CA-125 and treatment records with recurrence times, no anatomical illustration.
# Only the four time-aligned axes for OV-044. No manual imputation of missing therapy dates. Traces connecting samples are illustrative, not continuous measurements.
# Rscript --vanilla Williams_Fig4a.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Williams_Fig4a'
w <- 180; h <- 114; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#E18727","#3C5488","#374E55","#B24745","#0099B4","#00A087","#E64B35","#7876B1"),c("cloneB","cloneE","truncal","tp53","therapy1","therapy2","therapy3","therapy4"))
read_table <- function(input,file)read.csv(file.path(input,paste0(file,'.csv')),stringsAsFactors=FALSE,check.names=FALSE,na.strings='')
export_pdf <- function(p, path) {
  if (capabilities("aqua")) {
    grDevices::quartz(type = "pdf", file = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  } else {
    grDevices::cairo_pdf(filename = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  }
  on.exit(dev.off())
  print(p)
}


# Positions in mm from the upper left. Scale data before composing the layers.
page <- function() {
  g <- list()
  put <- function(ob) {g[[length(g)+1L]] <<- ob; invisible(NULL)}
  X <- function(a) unit(a/w,"npc")
  Y <- function(b) unit(1-b/h,"npc")
  seg <- function(x,y,to,b,col=ink,lwd=.55,lt=1) put(segmentsGrob(X(x),Y(y),X(to),Y(b),gp=gpar(col=col,lwd=lwd,lty=lt,lineend="butt")))
  box <- function(x,y,dx,dy,fill=NA,col=NA,lwd=.4) put(rectGrob(X(x),Y(y),X(dx),unit(dy/h,"npc"),just=c(0,1),gp=gpar(fill=fill,col=col,lwd=lwd)))
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.90)))
  }
  line <- function(x,y,col=ink,lwd=.55,lt=1)put(polylineGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,lty=lt,linejoin="round")))
  poly <- function(x,y,fill,col=NA,lwd=.45)put(polygonGrob(X(x),Y(y),gp=gpar(col=col,fill=fill,lwd=lwd,linejoin="round")))
  points_mm <- function(x,y,fill,mm=1.3,shape=21,stroke='white',lw=.3)
   put(pointsGrob(X(x),Y(y),pch=shape,size=unit(mm,'mm'),gp=gpar(col=stroke,fill=fill,lwd=lw)))
  tiles <- function(left,top,sx,sy,fill,id,border=NA,lw=.05){
   nr<-nrow(fill); nc<-ncol(fill)
   v<-viewport(x=X(left),y=Y(top),width=unit(sx*nc,'mm'),height=unit(sy*nr,'mm'),just=c(0,1),name=paste0('body-',id))
   put(rectGrob(x=unit(rep((seq_len(nc)-.5)/nc,each=nr),'npc'),y=unit(rep(1-(seq_len(nr)-.5)/nr,nc),'npc'),
     width=unit(1/nc,'npc'),height=unit(1/nr,'npc'),gp=gpar(fill=as.vector(fill),col=border,lwd=lw),
     vp=v,name=paste0('cells-',id)))
  }
  axisline <- '#52616E'
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

make_plot <- function(input) {
 d<-read_table(input,'samples');m<-read_table(input,'marker');t<-read_table(input,'therapy');e<-read_table(input,'events')
 stopifnot(nrow(d)==10,nrow(m)==45,nrow(t)==84,all(diff(d$day)>0),all(d$clone_B>=0),all(d$clone_E>=0))
 recur<-e$day[e$type!='zero_anchor'];anchors<-e$day[e$type=='zero_anchor']
 z<-rbind(as.matrix(d[,3:4]),matrix(0,length(anchors),2))
 z[which(d$truncal_SV<.0001),]<-0
 z<-z/rowSums(z);z[is.nan(z)]<-.001234
 days<-c(d$day,anchors);ti<-seq(min(days),max(days),by=2)
 smooth<-apply(z,2,function(q)pmin(1,pmax(0,splinefun(days,q,method="monoH.FC")(ti))))
 smooth<-smooth/pmax(1,rowSums(smooth))
 stopifnot(max(rowSums(smooth))<=1+1e-12)
 with(page(),{
  xo<-27; xr<-174;xp<-function(j) xo+(xr-xo)*j/max(m$day)
  vp<-function(v)58-18*asinh(v/.00002)/asinh(.6/.00002)
  mp<-function(v)83.2-18*v/350
  yp<-function(v)34-21*v
  rx<-xp(recur)
  for(s in list(c(13,34),c(40,58),c(65.2,83.2),c(86.2,100.1)))box(rx[1],s[1],xr-rx[1],diff(s),'#F0F2F4')
  ax<-function(low,high,loc,labs,label){
    seg(xo,low,xo,high,axisline);seg(xo,high,xr,high,axisline)
    seg(xo-1.1,loc,xo,loc,axisline)
    txt(xo-1.85,loc,labs,6.55,1)
    txt(6.15,(low+high)/2,label,7.05,angle=90)
  }
  tx<-xp(ti);be<-yp(smooth[,2])
  poly(c(tx,rev(tx)),c(yp(rowSums(smooth)),rev(be)),pal['cloneB'])
  poly(c(tx,rev(tx)),c(be,rep(34,length(tx))),pal['cloneE'])
  ax(13,34,yp(c(0,.5,1)),c('0','0.5','1'),'Clone fraction')
  sam<-function(xx,y){
    for(v in xx)poly(v+c(-.58,.58,0),y+c(1.8,1.8,.25),ink)
  }
  sam(xp(d$day),34)
  ix<-xp(d$day)
  line(ix,vp(d$truncal_SV),pal['truncal'],.95,2)
  line(ix,vp(d$TP53),pal['tp53'],.82)
  points_mm(ix,vp(d$truncal_SV),pal['truncal'],2.15,24)
  points_mm(ix,vp(d$TP53),pal['tp53'],2.05,23)
  ax(40,58,vp(c(0,.0001,.001,.01,.1)),c('0','0.0001','0.001','0.01','0.1'),'VAF')
  line(xp(m$day),mp(m$CA125),pal['truncal'],.8);points_mm(xp(m$day),mp(m$CA125),pal['truncal'],1.76)
  ax(65.2,83.2,mp(c(0,100,200,300)),c(0,100,200,300),'CA-125')
  txt(rx,62.4,c('R1','R2'),6.6);seg(rx,64,rx,mp(approx(m$day,m$CA125,xout=recur)$y)-.9,axisline,.55)
  cats<-c('T-DXd','PARPi','Chemotherapy','Anti Angiogenic')
  for(j in 1:4){
   center<-87.7+(j-1)*3.65
   dates<-t$day[t$treatment==cats[j]]
   box(xp(pmax(0,dates-15)),center-1.16,xp(dates+15)-xp(pmax(0,dates-15)),2.32,pal[paste0('therapy',j)])
   txt(xo-2,center,if(j==4)'Anti-angiogenic' else cats[j],6.55,1)
  }
  seg(xo,100.4,xr,100.4,axisline)
  at<-365*(0:5);seg(xp(at),100.4,xp(at),101.7,axisline)
  txt(xp(at),104.3,c('0','365','730','1,095','1,460','1,825'),7)
  txt((xo+xr)/2,109.5,'Days from first surgery',7.35)
  box(c(26.7,46.7),4.8,3,3,pal[1:2]);txt(c(31,51),6.3,c('Clone B','Clone E'),6.15,0)
  seg(66.5,6.3,72,6.3,pal['truncal'],.9,2);points_mm(69.3,6.3,pal['truncal'],2.15,24)
  txt(73,6.3,'Truncal SVs',6.15,0)
  seg(94.5,6.3,100,6.3,pal['tp53'],.85);points_mm(97.25,6.3,pal['tp53'],2.05,23)
  txt(101,6.3,'TP53',6.15,0,italic=TRUE)
  sam(115.8,5.3);txt(117.6,6.3,'cfDNA sample',6.15,0)
  box(142,4.8,3,3,'#F0F2F4','#CBD1DA',.22);txt(146.3,6.3,'Post-recurrence',6.15,0)
  plot()
 })
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  p <- make_plot(input)
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
