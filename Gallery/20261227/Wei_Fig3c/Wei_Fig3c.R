# Wei et al. Nature (2026), Fig. 3c | 10.1038/s41586-025-09722-4
# https://github.com/JLWei7/animal_terrestrialisation/blob/5d6a5db7cc16aa9100cb89d250182a650dc41072/03_functional_analysis/scripts/example_upset_diagram_with_novel_pfams.R
# A mirrored UpSet matrix of Pfam intersections across 11 terrestrial lineages, with opposite novel and novel core counts.
# Author example supplies one side. Novel core values below degree five have published totals only. No upstream homology calls.
# Rscript --vanilla Wei_Fig3c.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Wei_Fig3c'
w <- 180; h <- 120; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#008280","#3C5488","#E64B35","#374E55"),c("novel","core","special","context"))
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
 d<-read_table(input,'intersections'); lin<-read_table(input,'lineages')
 M<-as.matrix(d[lin$node])
 stopifnot(identical(dim(M),c(69L,11L)),all(rowSums(M)==d$degree),!anyDuplicated(as.data.frame(M)),
     all(d$degree>=2),sum(d$novel)==178,sum(d$novel_core)==138)
 xx<-seq(34.5,175.1,length.out=nrow(d))
 lower<-80.6;upper<-39.4
 yy<-seq(42,78,length.out=11)
 with(page(),{
  dark<-'#334B56';pale<-'#E2EAEF'
  gap<-diff(xx)[1]
  # The set size at left is the total of shared novel domains in each lineage.
  total<-drop(crossprod(M,d$novel))
  for(j in seq_len(nrow(lin))){
    if(j%%2)box(32.9,yy[j]-1.77,143.6,3.54,'#F4F7F8')
    txt(31.8,yy[j],lin$taxon[j],6.7,1,italic=j==9)
    dx<-9.7*total[j]/max(total)
    box(12.35-dx,yy[j]-.69,dx,1.38,pal['novel'])
  }
  # One common matrix for the upper and lower charts.
  for(j in seq_along(xx)){
    on<-M[j,]==1
    points_mm(rep(xx[j],sum(!on)),yy[!on],pale,1.22,21,NA,0)
    seg(xx[j],min(yy[on]),xx[j],max(yy[on]),dark,.81)
    points_mm(rep(xx[j],sum(on)),yy[on],dark,1.65,21,NA,0)
  }
  txt(9,81.2,'Novel',6.15)
  txt(9,84.4,'Set size',6.15)
  for(s in c(0,50,100)){
    x<-12.35-s*9.7/max(total)
    seg(x,39.8,x,39.15,axisline,.43);txt(x,37.5,s,6.2)
  }
  seg(2.65,39.8,12.35,39.8,axisline,.43)
  # Match order across the two count series. Put names above the small bars.
  for(sign in c(-1,1)) {
   up<-sign<0
   values<-if(up)d$novel else d$novel_core
   base<-if(up)upper else lower
   names0<-if(up)d$novel_names else d$core_names_ge5
   cls<-if(up)'novel'else 'core'
   bg<-if(up)'#F0F8F6'else '#F1F4F9'
   col<-pal[cls]
   labels<-if(up)c(0,10,20,30)else c(0,10,20,30)
   scale<-if(up)1.01 else .82
   a<-if(up)5.1 else lower
   box(33.25,a,142.85,34.3,bg)
   # Context bars retain the zero baseline, including singleton intersections.
   for(q in labels){
     y<-base+sign*q*scale
     seg(32.45,y,176.1,y,if(q==0)'#778B94'else '#D7E2E6',.43)
     txt(31.6,y,q,6.4,1)
   }
   for(j in seq_along(xx)){
     n<-values[j];x<-xx[j];y<-base+sign*n*scale
     special<-up&&!is.na(names0[j])&&names0[j]=='RabGAP-TBC'
     hi<-d$degree[j]>=5
     cc<-if(special)pal['special']else if(hi)col else pal['context']
     if(n>0){
       box(x-.65,min(base,y),1.30,abs(y-base),cc)
       xn<-if(up&&j%in%3:5)x+.45*(j-4) else x
       txt(xn,y+sign*(if(n<10)1.48 else 1.88),n,6.1,.5,ink,if(n<10)0 else 90)
     }
     if((hi||special)&&n>0) {
       stopifnot(!is.na(names0[j]))
       tags<-strsplit(names0[j],'|',fixed=TRUE)[[1]]
       delta<-if(j%in%36:37)(j-36.5)*.95 else if(j%in%44:47)(j-45.5)*1.00 else if(j==68)-.65 else if(j==69).37 else 0
       xx0<-x+delta+if(length(tags)==1)0 else c(-1.5,1.5)
       for(z in seq_along(tags)){
         seg(x,y+sign*2.8,xx0[z],y+sign*5,'#7E969E',.45)
         txt(xx0[z],y+sign*5.7,tags[z],6.3,0,if(special)pal['special']else ink,-sign*90)
       }
     }
   }
   txt(26.1,base+sign*17,'Pfam domains',7,.5,ink,90)
   txt(3.25,base+sign*26,if(up)'Novel HGs'else 'Novel core HGs',7.4,0,col,bold=TRUE)
   box(4,base+sign*20-.75,1.75,1.5,pal['context'])
   txt(7,base+sign*20,'2-4 lineages',6.65,0)
   box(4,base+sign*15.7-.75,1.75,1.5,col)
   txt(7,base+sign*15.7,'5+ lineages',6.65,0)
   if(up){
     box(4,base+sign*11.4-.75,1.75,1.5,pal['special'])
     txt(7,base+sign*11.4,'RabGAP-TBC',6.65,0)
   }
  }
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
