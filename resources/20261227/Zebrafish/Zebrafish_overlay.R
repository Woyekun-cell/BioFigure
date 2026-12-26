# Zebrafish lipid atlas | 72 hpf | Schede et al., Nature Methods, Fig. 5a-d
# https://doi.org/10.1038/s41592-025-02771-7
# Rscript --vanilla Zebrafish.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "Zebrafish";w <- 183; h <- 119; axis_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(1,1,1),y=c(1,1,1),w=c(181,181,181),h=c(116,116,116))
export_pdf <- function(p, path, paper_w=183, paper_h=119) {
  if (capabilities("aqua")) {
    # The Quartz PDF device used here draws rasterGrob rows bottom up.
    # Reverse only in this output device. PNG and Cairo keep native row order.
    g <- p$layers[[1]]$geom_params$grob
    for(i in seq_along(g$children)) {
      z <- g$children[[i]]
      if(inherits(z,"rastergrob")){
        a <- z$raster
        z$raster <- a[rev(seq_len(nrow(a))), ,drop=FALSE]
        g$children[[i]] <- z
      }
    }
    p$layers[[1]]$geom_params$grob <- g
    grDevices::quartz(type = "pdf", file = path, width = paper_w/25.4, height = paper_h/25.4, family = font, bg = "white")
  } else {
    grDevices::cairo_pdf(filename = path, width = paper_w/25.4, height = paper_h/25.4, family = font, bg = "white")
  }
  on.exit(dev.off())
  print(p)
}


# Positions in mm from the upper left. Scale data before composing the layers.
page <- function() {
  g <- list()
  put <- function(ob) {
    if(!is.null(ob$gp$lwd))ob$gp$lwd <- ob$gp$lwd*mag
    if(!is.null(ob$gp$fontsize))ob$gp$fontsize <- ob$gp$fontsize*mag
    g[[length(g)+1L]] <<- ob; invisible(NULL)}
  X <- function(a) unit((a-ox)/w,"npc")
  Y <- function(b) unit(1-(b-oy)/h,"npc")
  seg <- function(x,y,to,b,col=ink,lwd=.55,lt=1) put(segmentsGrob(X(x),Y(y),X(to),Y(b),gp=gpar(col=col,lwd=lwd,lty=lt,lineend="butt")))
  box <- function(x,y,dx,dy,fill=NA,col=NA,lwd=.4) put(rectGrob(X(x),Y(y),unit(dx/w,"npc"),unit(dy/h,"npc"),just=c(0,1),gp=gpar(fill=fill,col=col,lwd=lwd)))
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.95)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

# Build orthographic volume projections, sharing the complete voxel table.
palettes <- function(input) {
  d <- read.csv(file.path(input,'palette.csv'),stringsAsFactors=FALSE)
  lapply(split(d,d$role),function(q)q$hex)
}
volumes <- function(input,ss=4L){
  Rcpp::sourceCpp(file.path(input,"raycast.cpp"),cacheDir=Sys.getenv('RCPP_CACHE_DIR',tempdir()))
  f <- gzfile(file.path(input,"voxels.csv.gz"),"rt")
  d <- read.csv(f,check.names=FALSE);close(f)
  pos <- as.matrix(d[,1:3]);storage.mode(pos)<-"integer"
  stopifnot(!anyDuplicated(pos),all(d$cluster %in% 1:10),all(is.finite(as.matrix(d))))
  co <- palettes(input)
  cc <- read.csv(file.path(input,"regions.csv"))
  stopifnot(identical(sort(cc$id),1:10),identical(cc$set,rep(1:2,each=5)))
  rgba <- function(p)t(grDevices::col2rgb(p))/255
  ramp <- function(p)rgba(grDevices::colorRampPalette(p,space="Lab")(513))
  qs <- function(s)unname(quantile(s,c(.20,.995)))
  limit <- function(x)pmin(1,pmax(0,x))
  lips <- sapply(d[,4:7],function(s){a<-qs(s);limit((s-a[1])/(a[2]-a[1]))})
  pcs <- sapply(d[paste0("PC",1:9)],function(s)s/quantile(abs(s),.99))
  render <- function(v,pal,kind,dorsal=FALSE)trace_embryo(pos,as.matrix(v),pal,kind,dorsal,ss,4.1)
  both <- function(v,pal,kind)list(render(v,pal,kind),render(v,pal,kind,TRUE))
  one <- lapply(1:4,function(j)both(lips[,j],ramp(co$intensity),1L))
  mix <- both(lips,rgba(co$overlay),2L)
  pc <- lapply(1:9,function(j)both(pcs[,j],ramp(co$score),3L))
  regions <- lapply(1:2,function(g){
    a <- (g-1)*5+(1:5)
    render(match(d$cluster,cc$id[a],nomatch=0),rgba(co$cluster[a]),4L)
  })
  list(one=one,mix=mix,pc=pc,regions=regions,co=co,cc=cc)
}
as_hex <- function(m)matrix(sprintf("#%06X",as.integer(m)),nrow(m),ncol(m))
frame <- list(all=c(0,0,183,119),lipids=c(0,0,93,83),overlay=c(93,0,90,36.5),
              scores=c(93,36.5,90,46.5),tissues=c(0,81.5,183,36))
make_plot <- function(input,view='all',mag=1,atlas=volumes(input)) {
  force(atlas)
  r <- frame[[view]]
  ox<-r[1];oy<-r[2];w<-r[3];h<-r[4];co<-atlas$co
  with(page(),{
    tile<-function(im,x,y,width,height)put(rasterGrob(as.raster(im),X(x),Y(y),
         width=unit(width/w,'npc'),height=unit(height/h,'npc'),interpolate=FALSE))
    fish<-function(m,x,y,width)tile(as_hex(m),x,y,width,width*nrow(m)/ncol(m))
    dot<-function(x,y,col,r=.95)put(circleGrob(X(x),Y(y),r=unit(r*mag,'mm'),gp=gpar(col='#455262',fill=col,lwd=.27)))
    key<-function(col,xa,xb,y){
      tile(matrix(colorRampPalette(col,space='Lab')(513),nrow=1),(xa+xb)/2,y,xb-xa,1.85)
      box(xa,y-.925,xb-xa,1.85,col='#425572',lwd=.3)
    }
    if(view%in%c('all','lipids')){
      txt(c(24.2,69.1),3.1,c('Sagittal','Dorsal'),7.35,bold=TRUE)
      nm<-c('PC (32:0)','TG (52:4) + TG (50:1)','PE (38:6)','PC (32:2)')
      mz<-c('772.525','855.740','764.521','730.538')
      for(k in 1:4){
        y<-7.65+17.75*(k-1)
        dot(4.2,y,co$overlay[k]);txt(6.25,y,nm[k],6.7,0,bold=TRUE)
        txt(43.7,y,paste('m/z',mz[k]),6.1,1,col='#495E6F')
        fish(atlas$one[[k]][[1]],24.3,y+7.71,44.4)
        fish(atlas$one[[k]][[2]],69,y+7.71,43.5)
      }
      txt(3.2,78.55,'Relative signal',6.4,0)
      txt(26,78.55,'Low',6.2,1);key(co$intensity,27.5,81.5,78.55)
      txt(83,78.55,'High',6.2,0)
    }
    if(view%in%c('all','overlay')){
      fish(atlas$mix[[1]],138.2,24.85,85.4)
      y<-seq(2.55,12.25,length.out=4)
      dot(rep(97,4),y,co$overlay,.94)
      txt(99,y,c('PC (32:0)','TG (52:4) + TG (50:1)','PE (38:6)','PC (32:2)'),6.2,0)
      fish(atlas$mix[[2]],154.7,7.17,51.3)
    }
    if(view%in%c('all','scores')){
      txt(95.9,39.55,'PC score',6.4,0)
      txt(117.8,39.55,'Negative',6.2,1);key(co$score,119.5,171.5,39.55)
      txt(173,39.55,'Positive',6.2,0)
      seg(145.5,38.62,145.5,40.48,ink,.32)
      txt(145.5,42.1,'0',6.2)
      for(j in 1:9){
        xx<-108.85+29.4*((j-1)%%3);yy<-44.8+12.85*((j-1)%/%3)
        txt(xx-13.05,yy,paste0('PC',j),6.1,0,bold=TRUE)
        fish(atlas$pc[[j]][[2]],xx+4.55,yy,17.0)
        fish(atlas$pc[[j]][[1]],xx,yy+5.75,28.8)
      }
    }
    if(view%in%c('all','tissues')){
      for(k in 1:2){
        shift<-91.1*(k-1)
        fish(atlas$regions[[k]],45.99+shift,94.65,88.2)
        il<-(k-1)*5+1:5
        ix<-shift+c(4.8,34.5,64.1,4.8,34.5)
        iy<-c(109.45,109.45,109.45,113.85,113.85)
        dot(ix,iy,co$cluster[il],1.04)
        txt(ix+1.95,iy,atlas$cc$label[il],6.2,0)
      }
    }
    plot()
  })
}
parts <- function(input,out,a){
  folder <- out
  dir.create(folder,showWarnings=FALSE,recursive=TRUE)
  titles <- c(lipids="单脂质双视角",overlay="四色脂质叠加",scores="主成分空间分布",tissues="代谢分区")
  for(view in "overlay"){
    mag<-switch(view,lipids=1.5,overlay=1.75,scores=1.85,tissues=1.07)
    wh<-frame[[view]][3:4]*mag
    p<-make_plot(input,view,mag,a)
    prefix<-file.path(folder,"Zebrafish_overlay")
    ragg::agg_png(paste0(prefix,'.png'),width=wh[1],height=wh[2],units='mm',res=600,background='white')
    print(p);invisible(dev.off())
    export_pdf(p,paste0(prefix,'.pdf'),wh[1],wh[2])
  }
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt)>1) opt[2] else input
  parts(input,out,volumes(input))
}
