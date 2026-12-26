# Replot of Restrepo et al., Nature Genetics Fig. 4a. https://doi.org/10.1038/s41588-026-02552-8
# Rscript --vanilla Skin_atlas.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "Skin_atlas";w <- 183; h <- 114; axis_pt <- 6.6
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

# Group the palette by visual role.
palettes <- function(input) {
  d <- read.csv(file.path(input,'palette.csv'),stringsAsFactors=FALSE)
  lapply(split(d,d$role),function(q)q$hex)
}
# Anatomical landmarks are schematic. The rings use measured MERFISH cell totals.
make_plot <- function(input){
 mag <- 1;ox <- -1.35;oy <- 0
 with(page(),{
  d <- read_table("sites");p <- read_table("palette");don <- read_table("site_donor")
  z <- as.matrix(d[p$key]);stopifnot(nrow(z)==12,ncol(z)==10,sum(z)==841356,all(z>=0))
  for(i in seq_len(nrow(d)))stopifnot(all(colSums(don[don$site==d$site[i],p$key])==z[i,]))
  cols <- p$hex;names(cols) <- p$key
  outline <- "#687C89";detail <- "#A4B5C1"
  # A neutral proportional anatomy drawing built from front and back landmarks in mm.
  body <- function(cx,front){
    y0 <- 7
    sx <- c(0,2.2,3.4,3.8,3.7,4.05,3.98,3.4,2.42,2.24,3.5,7.45,8.68,9.32,9.72,10.46,10.68,11.63,12.1,13.29,14.0,14.8,15.62,15.63,15.1,14.5,13.92,13.45,12.8,12.56,12.44,12.54,11.65,10.05,9.15,8.27,7.74,6.94,6.38,5.86,5.61,5.76,6.49,7.47,7.6,7.19,6.69,6.11,5.85,6.11,6.04,5.33,4.92,5.1,5.76,6.45,6.54,5.83,4.56,3.03,2.17,2.27,2.47,2.06,1.57,1.32,1.57,1.47,.95,.69,.49,.1,0)
    sy <- c(0,.53,1.93,3.96,4.95,5.33,6.39,6.95,8.79,10.57,11.53,12.96,14.35,17.06,19.93,23.38,25.88,28.22,30.08,33.94,35.47,36.88,39.06,39.6,39.57,38.79,39.07,40.22,40.05,38.9,37.94,36.15,34.18,31.51,28.71,26.84,24.09,21.88,19.43,22.2,25.54,28.28,31.03,35.12,39.62,44.2,48.43,52.41,55.35,58.7,62.66,67.64,72.02,74.77,76.64,78.47,79.59,80,80.12,79.97,79.45,77.51,74.88,71.62,67.02,63.03,58.31,54.04,50.12,45.14,41.59,40.42,40.34)
    shape <- function(x,y,fill=NA,stroke=detail,lwd=.42){
      u <- seq_along(x);j <- seq(1,length(u),length.out=length(u)*6)
      a <- cx+spline(u,x,xout=j,method="natural")$y
      b <- y0+spline(u,y,xout=j,method="natural")$y
      if(is.na(fill))path(a,b,stroke,lwd)else poly(a,b,fill,stroke,lwd)
    }
    shape(c(sx,-rev(sx[-c(1,length(sx))]),0),c(sy,rev(sy[-c(1,length(sy))]),0),"#EBEFF2",outline,.68)
    for(sign in c(-1,1)){
      line <- function(x,y) shape(sign*x,y)
      line(c(13.3,13.7,14.1),c(36.1,37.7,38.92))
      line(c(13.05,13.17,13.59),c(37.35,38.8,40))
      line(c(2.5,3.54,4.4),if(front)c(54.75,55.36,54.95)else c(54.55,54.31,54.53))
      line(c(2.62,3.16,3.98),c(75.28,76.04,76.32))
      if(front){
        line(c(.4,2,4.7,6.0),c(14.22,13.62,13.28,13.42))
        line(c(.4,1.9,4.4),c(39.16,37.1,35.43))
        line(c(1.98,3.35,4.1),c(8.5,7.28,5.42))
        line(c(8.56,9.19,10),c(25.72,25.14,25.3))
      }else{
        line(c(1,3.06,4.74,5.62),c(15.06,16.14,19.01,16.62))
        line(c(.17,1.51,4.11,5.69),c(38,39.3,39.6,38.69))
        line(c(2.99,2.51,1.2),c(7.46,6.47,6.5))
      }
    }
    if(front)circ(cx,35.9,.33,detail)else {
      path(cx+c(0,0,.1,0),7+c(11.2,20,27,30),detail,.43)
      path(cx+c(0,0),7+c(36.5,38.5),detail,.48)
    }
  }
  body(45,TRUE);body(135,FALSE)
  # Ring centres and anchor points share this page coordinate system.
  pts <- data.frame(site=c("central scalp","antecubital fossa","knee","abdomen","inguinal fold","occipital scalp","back","buttocks","sole","postauricular","elbow","popliteal fossae"),
    cx=c(14.8,14.8,18.9,77.6,76.5,101.6,101.6,101.6,107,164,165.8,164),
    cy=c(17,46,75,26,58,15,39,63,87,17,46,75),
    ax=c(45,35.5,41,45,46.4,135,135,132,131.3,138.53,144.5,139),
    ay=c(8.15,32.1,61.6,35.9,44.5,10,25,43.9,85.82,13,32.2,61.55))
  lab <- c("Central scalp","Antecubital fossa","Knee","Abdomen","Inguinal fold","Occipital scalp","Back","Buttocks","Sole","Postauricular","Elbow","Popliteal fossa")
  rad <- 8.5;inner <- 4.25
  for(i in 1:12){
    a <- pts[i,];j <- match(a$site,d$site);score <- z[j,]/sum(z[j,])
    left <- a$ax>a$cx;sign <- if(left)1 else -1
    linkx <- a$cx+sign*(rad+2.4)
    path(c(a$cx+sign*rad,linkx,a$ax),c(a$cy,a$cy,a$ay),ink,.6)
    circ(a$ax,a$ay,.735,"white",ink,.75)
    br <- (c(0,cumsum(score))*2-.5)*pi
    for(q in seq_along(score)){
      if(score[q]==0)next
      theta <- seq(br[q],br[q+1],length.out=max(5,ceiling(200*score[q])))
      poly(a$cx+c(rad*cos(theta),inner*cos(rev(theta))),a$cy+c(rad*sin(theta),inner*sin(rev(theta))),cols[q],dark(cols[q],.65),.275)
    }
    txt(a$cx,a$cy-rad-2.65,lab[i],6.6)
  }
  txt(c(45,135),92.4,c("Anterior","Posterior"),6.6)
  xx <- rep(c(10,45,80,115,150),2)
  yy <- rep(c(101.15,108.1),each=5)
  box(xx,yy-1.54,3.08,3.08,cols,dark(cols),.42)
  txt(xx+4.7,yy,gsub("-"," ",p$key),6.2,0)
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
