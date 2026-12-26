# Independent redrawing of Chang et al. Nature Biotechnology (2025), Fig. 3d.
# CC BY 4.0. GSE253407. See SOURCE.md for scope.
# https://doi.org/10.1038/s41587-024-02447-1
# Rscript --vanilla ecMYC_trans.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "ecMYC_trans";w <- 120; h <- 127; axis_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(1,1,1),y=c(1,1,1),w=rep(w-2,3),h=rep(h-2,3))
export_pdf <- function(p,path,data_dir,paper_w=w,paper_h=h){
  if(capabilities("aqua")){
    # Quartz PDF uses reversed scanline order on this host. PNG uses the native order.
    p <- make_plot(data_dir,quartz_pdf=TRUE)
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
  # Vector shapes. Coordinates and radii are in final millimetres.
  circ <- function(x,y,r,fill,col=NA,lwd=.22)put(circleGrob(X(x),Y(y),r=unit(r,"mm"),gp=gpar(fill=fill,col=col,lwd=lwd)))
  poly <- function(x,y,fc,col=NA,lwd=.25,id=NULL)put(polygonGrob(X(x),Y(y),id=id,gp=gpar(fill=fc,col=col,lwd=lwd,linejoin="round")))
  path <- function(x,y,col,lwd)put(polylineGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
  ext <- function(v)diff(range(v))
  mid <- function(v)mean(range(v))
  dark <- function(v,amount=.72){
    rgb(t(col2rgb(v))*amount,maxColorValue=255)
  }
  read_table <- function(name) read.csv(file.path(input,paste0(name,".csv")),check.names=FALSE,stringsAsFactors=FALSE,fileEncoding="UTF-8")
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

# One sector per primary chromosome; labels are chromosome identities.
sectors <- function(z){
  grDevices::pdf(NULL)
  on.exit({circlize::circos.clear();grDevices::dev.off()})
  circlize::circos.clear()
  circlize::circos.par(start.degree=90,gap.degree=1.04,cell.padding=c(0,0,0,0),track.margin=c(0,0))
  circlize::circos.initialize(factors=factor(z$chrom,levels=z$chrom),xlim=cbind(0,z$length_bp))
  circlize::circos.trackPlotRegion(ylim=c(0,1),track.height=.08,bg.border=NA)
  do.call(rbind,lapply(seq_len(nrow(z)),function(j) {
    v <- circlize::circlize(c(0,z$length_bp[j]),c(1,1),sector.index=z$chrom[j],track.index=1)[,1]
    if(v[1]<v[2])v[1] <- v[1]+360
    v*pi/180
  }))
}
make_plot <- function(input,quartz_pdf=FALSE){
  mag <- 1;ox <- oy <- 0
  with(page(),{
    pal <- read_table("palette");z <- read_table("chromosomes");l <- read_table("trans")
    lib <- c("LC676","LC677");col <- pal$hex[pal$role=="pair"];gold <- pal$hex[pal$role=="anchor"]
    band <- pal$hex[pal$role=="arc"]
    stopifnot(nrow(z)==23,!anyDuplicated(z$chrom),all(l$target!=l$source),all(l$library%in%lib),
              all(l$start2<l$end2),length(unique(l$start1))==1L,length(unique(l$end1))==1L)
    pos <- sectors(z)
    angle <- function(i,bp)pos[i,1]+(pos[i,2]-pos[i,1])*(bp/z$length_bp[i])
    src <- match(unique(l$source),z$chrom);tar <- match(l$target,z$chrom)
    stopifnot(length(src)==1,all(is.finite(tar)),all(l$start2<z$length_bp[tar]))
    a <- angle(src,(l$start1[1]+l$end1[1])/2)
    b <- angle(tar,(l$start2+pmin(l$end2,z$length_bp[tar]))/2)
    cx <- 60;cy <- 59;rad <- 48.65
    arc <- function(ang,r1,r2,fill,edge=NA){
      t <- seq(ang[1],ang[2],length.out=80);u <- c(t,rev(t))
      r <- rep(c(r1,r2),each=length(t))
      poly(cx+r*cos(u),cy-r*sin(u),fill,edge,.28)
    }
    for(j in seq_len(nrow(z))){
      p0 <- pos[j,]
      arc(p0,50.65,53.1,if(j==src)gold else band,if(j==src)dark(gold)else "#88AFAF")
      ticks <- seq(0,z$length_bp[j],by=25000000)
      t0 <- angle(j,ticks);r0 <- ifelse(ticks%%100000000==0,52.15,52.61)
      seg(cx+r0*cos(t0),cy-r0*sin(t0),cx+53.05*cos(t0),cy-53.05*sin(t0),"#426367",.32)
      u <- mean(p0)
      txt(cx+55.75*cos(u),cy-55.75*sin(u),sub("chr","",z$chrom[j]),8.15,col=ink,bold=j==src)
    }
    # One uniform stroke per flagged library and target bin.
    ix <- order(l$start2,l$target,l$library);bt <- b[ix];d <- (bt-a+pi)%%(2*pi)-pi
    tt <- seq(0,1,length.out=97);tm <- a+d/2
    rctl <- cos(d/2)^3
    pathxy <- function(fn) outer((1-tt)^2,rep(fn(a),length(d)))+
        outer(2*tt*(1-tt),rctl*fn(tm))+outer(tt^2,fn(bt))
    pathcol <- col[match(l$library[ix],lib)]
    put(polylineGrob(X(cx+rad*c(pathxy(cos))),Y(cy-rad*c(pathxy(sin))),
       id=rep(seq_along(d),each=length(tt)),gp=gpar(col=adjustcolor(pathcol,alpha.f=.52),lwd=.36,lineend="round")))
    # Offset terminal ticks for targets shared by the two libraries.
    r1 <- ifelse(l$library[ix]==lib[1],48.8,49.58)
    seg(cx+r1*cos(bt),cy-r1*sin(bt),cx+(r1+.65)*cos(bt),cy-(r1+.65)*sin(bt),pathcol,.51)
    circ(cx+rad*cos(a),cy-rad*sin(a),.89,gold,"#624720",.52)
    ly <- 121.45
    for(j in 1:2){
      x0 <- c(13,44)[j];seg(x0,ly,x0+5,ly,col[j],1.5)
      txt(x0+6.8,ly,c("COLO320DM","COLO320HSR")[j],7,0)
    }
    circ(78,ly,.98,gold,dark(gold),.52)
    txt(80.6,ly,"ecMYC  ·  chr8: 127.5–128 Mb",7,0)
    plot()
  })
}

if(sys.nframe()==0L) {
 args <- commandArgs(TRUE)
 if(length(args)!=2)stop("Pass the path to the CSV folder and a separate output directory.")
 dir.create(args[2],showWarnings=FALSE,recursive=TRUE)
 p <- make_plot(args[1]);file <- file.path(args[2],stem)
 ragg::agg_png(paste0(file,".png"),width=w,height=h,units="mm",res=600,background="white")
 print(p);invisible(dev.off())
 export_pdf(p,paste0(file,".pdf"),args[1])
}
