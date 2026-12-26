# Spencer Chapman et al. Nature (2024), Fig. 2a | 10.1038/s41586-024-08128-y
# https://github.com/mspencerchapman/Clonal_dynamics_of_HSCT/blob/a99f0940cc9f88d53321e02e6187f07110be6a62/06%20Generating_figures/Figure_2/Generate_Fig2_new.R
# Ten posterior density curves of engrafting cells, log10 axis in the same age order as Fig 2a, using supplied model outputs only.
# Posterior samples are model draws, not participants. Do not refit the model or infer relative sample numbers from the areas. Only panel a.
# Rscript --vanilla Chapman_Fig2a.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Chapman_Fig2a'
w <- 132; h <- 104; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#72A8C1","#0072B5","#91C9B5","#008280","#F1C75B","#E18727","#F39B7F","#D57C6A","#A998C8","#5F559B"),c("pair1","pair2","pair3","pair4","pair5","pair6","pair7","pair8","pair9","pair10"))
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
  dat <- read_table(input,"posterior")
  stopifnot(nrow(dat)==10001,all(dat$hsc_count>0),all(table(dat$pair)==c(rep(1000,9),1001)),!anyDuplicated(dat[c('pair','draw')]))
  # As in ggridges, estimate one bandwidth across the log-transformed groups.
  z<-split(log10(dat$hsc_count),dat$pair)
  bw<-mean(vapply(z,bw.nrd0,1));lim<-range(log10(dat$hsc_count))+c(-3,3)*bw
  cur<-lapply(z,function(v)density(v,bw=bw,from=lim[1],to=lim[2],n=512))
  peak<-max(vapply(cur,function(d)max(d$y),1))
  with(page(),{
   pitch<-4.53; base<-function(k)84-(k-1)*pitch
   lo<-min(lim[1],log10(300));hi<-max(lim[2],5)
   xp<-function(x)21.5+101*(x-lo)/(hi-lo)
   for(k in 10:1){
    d<-cur[[k]];xx<-xp(d$x);yy<-base(k)-8*pitch*d$y/peak
    poly(c(xx[1],xx,tail(xx,1)),c(base(k),yy,base(k)),pal[k])
    line(xx,yy,'#273A46',.81)
    txt(17.9,base(k),paste('Pair',k),7,1)
   }
   at<-c(300,1000,3000,10000,30000,100000)
   seg(19.5,4.8,19.5,87,axisline,.66);seg(19.5,87,125,87,axisline,.66)
   seg(xp(log10(at)),87,xp(log10(at)),88.5,axisline,.6)
   txt(xp(log10(at)),91.4,format(at,big.mark=',',trim=TRUE,scientific=FALSE),7)
   txt(72,98.2,'Estimated number of engrafting HSCs',7.8)
   txt(4.7,46,'Posterior density',7.6,angle=90)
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
