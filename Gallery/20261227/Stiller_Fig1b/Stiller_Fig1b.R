# Stiller et al. Nature (2024), Fig. 1b | 10.1038/s41586-024-07323-1
# https://erda.ku.dk/archives/341f72708302f1d0c461ad616e783b86/B10K/data_upload/07_scripts_figures/Fig1/Fig1b.R
# Phylogeny with branch lengths, node age intervals, fossil calibrations and clade sectors on a semicircular time axis.
# Omit bird photographs. Preserve Telluraves as one group per the script. No molecular dating refit or invented ages.
# Rscript --vanilla Stiller_Fig1b.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Stiller_Fig1b'
w <- 180; h <- 100; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#A20056","#E64B35","#F39B7F","#E18727","#E6AB02","#008B45","#79AF97","#7876B1","#3C5488","#0072B5","#008280","#374E55"),c("Palaeognathae","Galloanseres","Mirandornithes","Columbimorphae","Otidimorphae","Opisthocomiformes","Cursorimorphae","Strisores","Phaethontimorphae","Aequornithes","Telluraves","Backbone"))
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
 d<-read_table(input,'nodes'); f<-read_table(input,'calibrations')
 d<-d[order(d$node),]; k<-d$tip==1; n<-sum(k); ix<-which(!is.na(d$parent))
 stopifnot(n==363, nrow(d)==2*n-1,identical(d$node,seq_len(nrow(d))),sum(!k)==362,
     all(d$clade %in% names(pal)),all(d$age_ma[ix]<=d$age_ma[d$parent[ix]]+1e-5),
     all(is.finite(d$lo[!k])),all(is.finite(d$hi[!k])),
     !anyDuplicated(d$taxon[k]),setequal(f$node,which(d$calibrated==1)),nrow(f)==34)
 with(page(),{
  cx<-79; cy<-81; R<-72.5; rx<-function(age)R*(102-age)/102
  theta<-function(z)pi*(z-.5)/n
  arc<-function(r,l=0,u=pi,c=ink,wd=.56,lt=1) {
    a<-seq(l,u,length.out=max(3,ceiling(160*(u-l))))
    put(polylineGrob(X(cx+r*cos(a)),Y(cy-r*sin(a)),gp=gpar(col=c,lwd=wd,lty=lt,lineend='butt',linejoin='round')))
  }
  # Geological boundaries are on the same radial scale as every node.
  for(t in seq(0,100,20))arc(rx(t),c='#D6DFE3',wd=.4)
  for(t in c(66,23.03))arc(rx(t),c='#607782',wd=.7,lt='32')
  a<-theta(d$position);dr<-rx(d$age_ma)
  col<-pal[d$clade]
  ray<-function(j,from,to,c,wd){
    seg(cx+from*cos(a[j]),cy-from*sin(a[j]),cx+to*cos(a[j]),cy-to*sin(a[j]),c,wd)
  }
  # HPD endpoints remain separate from the posterior point estimate.
  j<-which(!k);ray(j,rx(d$hi[j]),rx(d$lo[j]),'#B6C2C880',1.50)
  ch<-split(ix,d$parent[ix])
  for (j in which(!k)){
    u<-ch[[as.character(j)]]
    arc(dr[j],min(a[u]),max(a[u]),col[j],.58)
  }
  ray(ix,dr[d$parent[ix]],dr[ix],col[ix],.62)
  j<-f$node
  points_mm(cx+dr[j]*cos(a[j]),cy-dr[j]*sin(a[j]),ink,1.80,21,'white',.46)
  cl<-unique(d$clade[which(k)[order(a[k])]])
  stopifnot(length(cl)==11L)
  for(j in seq_along(cl)) {
    q<-which(k&d$clade==cl[j]); cc<-pal[cl[j]]
    lo<-min(a[q])-.32*pi/n;hi<-max(a[q])+.32*pi/n
    arc(R+1.95,lo,hi,cc,5)
    ang<-if(j==11)2.35 else mean(c(lo,hi))
    u<-cx+(R+3.15)*cos(ang);v<-cy-(R+3.15)*sin(ang)
    if(j==11) {
      line(c(u,u-3,6),c(v,v-3,v-3),cc,.75)
      txt(6,v-6,cl[j],8.6,0,ink,bold=TRUE)
    } else {
      ty<-c(75,63,56.5,50.5,44.5,38.5,29,20.5,14.5,5.5)[j]
      tx<-c(158,156,154,151,148,144,139,129,125,116)[j]
      line(c(u,tx-1.5,tx),c(v,ty,ty),cc,.65)
      txt(tx+.8,ty,cl[j],7,0,ink)
    }
  }
  for (s in c(-1,1)) {
    seg(cx+s*rx(100),cy+1.7,cx+s*rx(0),cy+1.7,axisline,.5)
    for(t in seq(0,80,20)) {
      x<-cx+s*rx(t)
      seg(x,cy+1.7,x,cy+2.8,axisline,.5);txt(x,cy+5.1,t,6.8)
    }
    for(t in c(23.03,66)){
      x<-cx+s*rx(t);seg(x,cy+1.7,x,cy+8.1,'#607782',.6,2)
      txt(x,cy+10.5,if(t==66)'K-Pg'else 'Pg-Neogene',6.7,.5,'#435C69')
      txt(x,cy+14,as.character(t),6.15,.5,'#435C69')
    }
  }
  txt(cx,cy+5.1,'100',6.8);txt(cx,cy+12.3,'Age (Ma)',8,bold=TRUE)
  points_mm(8,6,ink,1.9);txt(11.7,6,'Fossil calibration',7,0)
  seg(5.5,11,10.5,11,'#C5D0D5',2.6);seg(5.5,11,10.5,11,'#667D89',.55)
  txt(11.7,11,'95% HPD',7,0)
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
