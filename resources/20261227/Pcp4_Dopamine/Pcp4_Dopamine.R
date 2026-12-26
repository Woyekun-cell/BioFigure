# Replot of Causer et al., Nature Methods Fig. 2i,j. https://doi.org/10.1038/s41592-026-03140-8
# Rscript --vanilla Pcp4_Dopamine.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "Pcp4_Dopamine";w <- 132; h <- 100; axis_pt <- 6.6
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

# Build orthographic volume projections, sharing the complete voxel table.
palettes <- function(input) {
  d <- read.csv(file.path(input,'palette.csv'),stringsAsFactors=FALSE)
  lapply(split(d,d$role),function(q)q$hex)
}
make_plot <- function(input) {
 mag <- 1;ox <- oy <- 0;pal <- palettes(input)
 with(page(),{
  d <- read_table("spots")
  stopifnot(nrow(d)==2820, !anyDuplicated(d$barcode),all(d$cluster %in% 0:11),
    max(abs(d$x_i/d$x-d$y_i/d$y)) < 1e-8)
  # Visium row x and column y. Both features share one oblique projection.
  k <- 90/ext(d$x+d$y); squash <- .49
  px <- function(x,y)48+k*(x+y-mid(d$x+d$y))
  py <- function(x,y)k*squash*(x-y-mid(d$x-d$y))
  a <- px(d$x,d$y);b <- py(d$x,d$y)
  centres <- c(17.3,50,82.7)
  idx <- c(which.min(a),which.max(a),which.min(b),which.max(b))
  seg(a[idx],centres[1]+b[idx],a[idx],centres[3]+b[idx],"#91A8B7",.48,2)
  # Contour the two class indicators only. Neither a lesion mask nor a fitted boundary of the RNA signal.
  xx <- seq(min(d$x)-1500,max(d$x)+1500,by=200)
  yy <- seq(min(d$y)-1500,max(d$y)+1500,by=200)
  outlines <- lapply(c(1,2),function(id){
    u <- d[d$cluster==id,]
    gx <- dnorm(outer(xx,u$x,"-"),sd=650)
    gy <- dnorm(outer(yy,u$y,"-"),sd=650)
    z <- tcrossprod(gx,gy)*580^2*sqrt(3)/2
    co <- contourLines(xx,yy,z,levels=.5)
    co[[which.max(vapply(co,function(x) length(x$x),integer(1)))]]
  })
  ramp <- function(p)colorRampPalette(p,space="Lab")(256)
  ramps <- list(ramp(pal$Pcp4),ramp(pal$mz674))
  vals <- list(d$Pcp4,d$mz674);r <- 580*k*sqrt(2)*.477
  theta <- seq(0,2*pi,length.out=17)[-17]
  dx <- r*cos(theta); dy <- r*squash*sin(theta)
  for(j in 3:1){
    y <- centres[j]
    if(j < 3){
      u <- vals[[j]]
      fc <- ramps[[j]][1+round(255*u/max(u))]
    } else fc <- pal$cluster[d$cluster+1L]
    poly(as.vector(outer(dx,a,"+")),y+as.vector(outer(dy,b,"+")),fc,dark(fc,.84),.105,rep(seq_along(a),each=length(dx)))
    for(cp in outlines){
      path(px(cp$x,cp$y),y+py(cp$x,cp$y),"#FFFFFF",1.33)
      path(px(cp$x,cp$y),y+py(cp$x,cp$y),ink,.61)
    }
    x0 <- 98
    if(j<3){
      txt(x0,y-7.1,c("Pcp4","Dopamine")[j],6.6,0,bold=j==2,italic=j==1)
      txt(x0,y-3.4,c("RNA signal","m/z 674.2805")[j],6.2,0,"#44556A")
      col <- ramps[[j]];barw <- 29;step <- barw/length(col)
      box(x0+step*(seq_along(col)-1),y-.25,pmin(29-step*(seq_along(col)-1),step+.39),3.15,col)
      box(x0,y-.25,barw,3.15,NA,"#5C7084",.36)
      txt(x0,y+5.7,"0",6.2,0)
      txt(x0+barw,y+5.7,sprintf("%.2f",max(vals[[j]])),6.2,1)
    } else{
      txt(x0,y-8.4,"Spatial clusters",6.4,0)
      xx0 <- x0+1.2+rep(0:3,3)*7.8;yy0 <- y-3.6+rep(0:2,each=4)*5.15
      circ(xx0,yy0,1.23,pal$cluster,dark(pal$cluster),.45)
      txt(xx0+2.05,yy0,0:11,6.2,0)
    }
  }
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
