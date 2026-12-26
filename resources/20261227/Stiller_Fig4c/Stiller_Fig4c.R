# Stiller et al. Nature (2024), Fig. 4c | 10.1038/s41586-024-07323-1
# https://erda.ku.dk/archives/341f72708302f1d0c461ad616e783b86/B10K/data_upload/07_scripts_figures/Fig4c/Fig4c.R
# Three aligned genome tracks showing normalized Robinson-Foulds distance, GC standard deviation and recombination rate over chromosome coordinates.
# No smoothing, extrapolation to chromosome 16, recalculation from raw loci or connecting across chromosome boundaries. GC is standard deviation per the author code.
# Rscript --vanilla Stiller_Fig4c.R [input_folder] [output_folder]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- 'Arial'
if (!font %in% systemfonts::system_fonts()$family) stop("Please install Arial for the original layout.")
stem <- 'Stiller_Fig4c'
w <- 180; h <- 89; axis_pt <- 7; ink <- '#232C35'
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(3,1,2),y=c(2,1,1.5),
 w=c(w-6,w-2,w-4),h=c(h-4,h-2,h-3))
pal <- setNames(c("#008280","#E18727","#0072B5","#A20056"),c("macrochromosome","intermediate_chromosome","microchromosome","sex_chromosome"))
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
 d<-read_table(input,'windows'); av<-read_table(input,'means')
 ids<-unique(d$chromosome)
 stopifnot(identical(ids,paste0('chr',c(1:15,17:28,'Z'))),!anyDuplicated(d[c('chromosome','coordinate')]),
    all(d$class %in% names(pal)),nrow(d)==1744)
 with(page(),{
  lab<-c('RF distance (%)','GC s.d.','Recombination rate')
  ticks<-list(seq(25,40,5),seq(.01,.04,.01),seq(0,25,5))
  lim<-list(c(22,42),c(.008,.046),c(-.6,26))
  L<-16; U<-176; gap<-.39; H<-18.5; YY<-c(13.5,36.2,58.9)
  bychr<-lapply(ids,function(z){r<-d[d$chromosome==z,];r[order(r$coordinate),]})
  delta<-vapply(bychr,function(r)diff(range(r$coordinate)),0)
  wd<-delta/sum(delta)*(U-L-(length(ids)-1)*gap)
  left<-L+c(0,head(cumsum(wd+gap),-1))
  for (j in 1:3) {
    y<-function(u)YY[j]+H*(1-(u-lim[[j]][1])/diff(lim[[j]]))
    key<-c('RF','GC','Recombination')[j];mu<-av$mean[match(key,av$metric)]
    stopifnot(abs(mean(d[[key]])-mu)<1e-8,all(d[[key]]>=lim[[j]][1]&d[[key]]<=lim[[j]][2]))
    for (s in ticks[[j]]) {
      seg(L-.9,y(s),U,y(s),'#DFE7EA',.38)
      txt(L-1.35,y(s),as.character(s),6.6,1)
    }
    txt(4.8,YY[j]+H/2,lab[j],7.1,.5,angle=90)
    seg(L-.1,YY[j],L-.1,YY[j]+H,axisline,.48)
    for(z in seq_along(ids)) {
      r<-bychr[[z]];clr<-pal[r$class[1]]
      xx<-left[z]+(r$coordinate-min(r$coordinate))/delta[z]*wd[z]
      line(xx,y(r[[key]]),clr,.57)
      if(j==1)box(left[z],10,wd[z],1.4,clr)
    }
    seg(L,y(mu),U,y(mu),'#384B53',.66,'42')
  }
  for(j in 1:5){
    at<-c(25,51,86,109,127)[j]
    if(j<5)box(at,4.2,4.4,1.45,pal[j])else seg(at,4.93,at+5,4.93,'#384B53',.72,'42')
    txt(at+6,4.93,c('Macro','Intermediate','Micro','Sex','Genome mean')[j],7,0)
  }
  for(j in c(1:10,28)) txt(left[j]+wd[j]/2,80.5,sub('chr','',ids[j]),6.7)
  tx<-mean(c(left[11],left[28]-gap))
  seg(left[11],78.7,left[28]-gap,78.7,'#6A7C86',.52)
  txt(tx,81.2,'11-28',6.7)
  txt((L+U)/2,85.1,'Chromosome',7.2)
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
