# Independent redrawing of Wang et al. Nature Methods (2026), Fig. 5d.
# https://doi.org/10.1038/s41592-026-03069-y
# Rscript --vanilla RPS19A.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "RPS19A";w <- 183; h <- 170; axis_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(1,1,1),y=c(1,1,1),w=rep(w-2,3),h=rep(h-2,3))
export_pdf <- function(p,path,paper_w=w,paper_h=h){
  if(capabilities("aqua")){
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

# Plot public read matrices and the display geometry of the four published folds.
# The point field is an internal drawing index. It is not a biological coordinate.
make_plot <- function(input){
  mag <- 1;ox <- oy <- 0
  with(page(),{
    m <- read.csv(gzfile(file.path(input,"reads.csv.gz")),check.names=FALSE)
    d <- read_table("structure_points");l <- read_table("structure_edges")
    turns <- read_table("collapsed_spans");guide <- read_table("guides")
    idx <- read_table("landmarks");pal <- read_table("palette")
    mods <- pal$hex[pal$role=="modification"]
    ac <- pal[pal$role=="reactivity",];rc <- setNames(ac$hex,ac$key)
    outline <- pal$hex[pal$role=="focus"]
    bases <- as.character(841:1045)
    stopifnot(nrow(m)==2000,all(bases %in% names(m)),!anyDuplicated(m$iid),
              !anyDuplicated(d[c("facet","point")]),all(d$reactivity_class %in% names(rc)))
    for(i in 1:4){
      z <- m[m$facet==i,];nr <- nrow(z);counts <- c(561,439,498,502)
      stopifnot(nr==counts[i],all(z$local_read==seq_len(nr)))
      mat <- as.matrix(z[bases]);stopifnot(all(mat %in% c(0,1)))
      x <- if(i%%2==1)13.1 else 103; dy <- if(i<=2)0 else 78.2
      ww <- 76.3;hh <- 20.75;top <- 8+dy
      txt(x,4.15+dy,paste0(z$temperature[1]," °C  ·  Cluster ",z$cluster[1]),7.0,0)
      txt(x+ww,4.15+dy,paste0("n = ",nr),6.6,1)
      xat <- function(v)x+ww*(v-840.5)/205
      yat <- function(v)top+hh*(v-.5)/nr
      # An uninterrupted zero field, then exactly one vector tile per observed 1.
      box(x,top,ww,hh,mods[1])
      at <- which(mat==1,arr.ind=TRUE)
      box(x+(at[,2]-1)*ww/205,top+(at[,1]-1)*hh/nr,ww/205,hh/nr,mods[2])
      box(x,top,ww,hh,NA,"#718798",.4)
      ticks <- seq(850,1030,30); ytick <- c(1,floor(nr/2),nr)
      seg(xat(ticks),top+hh,xat(ticks),top+hh+1.0,ink,.47)
      txt(xat(ticks),top+hh+3.2,ticks,6.6)
      txt(x+ww/2,top+hh+7,"RPS19A base position",6.6)
      seg(x-1,yat(ytick),x,yat(ytick),ink,.47)
      txt(x-1.93,yat(ytick),ytick,6.6,1)
      txt(x-8.65,top+hh/2,"Read index",6.6,angle=90)
      v <- d[d$facet==i,];e <- l[l$facet==i,];b <- turns[turns$facet==i,]
      aa <- guide[guide$facet==i,]; tick <- idx[idx$facet==i,]
      stopifnot(all(v$point==seq_len(nrow(v))),all(e$i %in% v$point),all(e$j %in% v$point))
      rx <- c(v$x,b$x);ry <- c(v$y,b$y)
      ratio <- min(69/ext(rx),34/ext(ry))
      fx <- function(q)x+ww/2+(q-mid(rx))*ratio
      fy <- function(q)dy+57.65+(q-mid(ry))*ratio
      for(id in unique(aa$group)){
        bound <- aa[aa$group==id,]
        nxt <- c(2,3,4,1)
        seg(fx(bound$x),fy(bound$y),fx(bound$x[nxt]),fy(bound$y[nxt]),outline,.55,"32")
      }
      # Smooth open paths denote the collapsed spans shown by the authors.
      for(span in unique(b$span)){
        for(part in 1:4){
          chunk <- b[b$span==span & b$part==part,]
          pts <- cbind(fx(chunk$x),fy(chunk$y))
          if(nrow(pts)==4) {
            tt <- seq(0,1,length.out=42)
            pts <- cbind((1-tt)^3,3*tt*(1-tt)^2,3*(1-tt)*tt^2,tt^3)%*%pts
          }
          path(pts[,1],pts[,2],"#71839A",.77)
        }
      }
      for(type in c("bridge","backbone")){
        el <- e[e$link==type,]
        seg(fx(v$x[el$i]),fy(v$y[el$i]),fx(v$x[el$j]),fy(v$y[el$j]),
            if(type=="bridge")"#8FA2B4"else ink,if(type=="bridge").6 else .98)
      }
      fills <- rc[v$reactivity_class]
      circ(fx(v$x),fy(v$y),ratio*1.05,fills,dark(fills,.61),.36)
      txt(fx(tick$x),fy(tick$y),tick$label,6.2,.5,"#40556E")
    }
    yy <- 163.75
    box(c(15.6,35),yy-1.5,3,3,mods,dark(mods,.78),.42)
    txt(c(20.3,39.7),yy,c("No call","Modification call"),6.2,0)
    txt(74.7,yy,"Normalized reactivity",6.4,0)
    circ(c(105,125,150),yy,1.38,rc,dark(rc,.68),.42)
    txt(c(108.4,128.4,153.4),yy,c("≤0.40","(0.40, 0.85]",">0.85"),6.2,0)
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
 export_pdf(p,paste0(file,".pdf"))
}
