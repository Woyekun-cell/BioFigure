# Replot of Restrepo et al., Nature Genetics Fig. 4b. https://doi.org/10.1038/s41588-026-02552-8
# Rscript --vanilla Skin_enrichment.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "Skin_enrichment";w <- 136; h <- 103; axis_pt <- 6.6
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
# Plot a calibrated transcription of Fig. 4b. Associations and stars have not been refit.
make_plot <- function(input){
 mag <- 1;ox <- oy <- 0
 with(page(),{
  m <- read_table("enrichment");v <- read_table("variance");p <- palettes(input)
  sites <- unique(m$site);hood <- v$neighborhood
  stopifnot(nrow(m)==130,nrow(v)==10,length(sites)==13,
    all(abs(rowSums(v[,-1])-1)<1e-6),identical(hood,unique(m$neighborhood)),all(m$stars %in% 0:3))
  xx <- 33.3+(0:12)*4.83+floor((0:12)/4)*1.27
  yy <- 36.8+(0:9)*4.83+ifelse(1:10>7,1.47,0)
  lut <- colorRampPalette(p$enrichment,space="Lab")(301)
  for(i in 1:10){
    a <- m[m$neighborhood==hood[i],];stopifnot(identical(a$site,sites))
    fc <- lut[151+pmax(-150,pmin(150,round(50*a$logFC_est)))]
    box(xx-2.415,yy[i]-2.415,4.83,4.83,fc,"#667282",.29)
    sig <- a$stars>0
    if(any(sig))txt(xx[sig],yy[i]+.54,strrep("*",a$stars[sig]),6.6,.5,ifelse(abs(a$logFC_est[sig])>2.03,"white",ink))
  }
  txt(29.5,yy,gsub("-"," ",hood),6.2,1)
  txt(xx,33.15,sites,6.2,0,angle=90)
  # Reconstruct the published hierarchy as a topology. Branch lengths in this redraw are diagrammatic.
  tree <- function(positions,root,transposed=FALSE){
   f <- function(i) c(positions[i],root)
   node <- function(a,b,dist){
    if(length(a)==1)a <- f(a);if(length(b)==1)b <- f(b)
    d <- root-dist;u <- c(a[1],a[1],b[1],b[1]);z <- c(a[2],d,d,b[2])
    if(transposed)path(z,u,"#42566A",.48)else path(u,z,"#42566A",.48)
    c(mean(c(a[1],b[1])),d)
   }
   node
  }
  nt <- tree(xx,12.55)
  g1 <- nt(nt(nt(1,2,1.2),3,2.25),4,3.25)
  g2 <- nt(nt(nt(5,6,1.52),7,2.3),8,3.7)
  g3 <- nt(nt(nt(9,10,1.16),11,1.97),12,3.1)
  nt(g1,nt(nt(g2,g3,5.36),13,7.16),9.38)
  nr <- tree(yy,12.35,TRUE)
  c1 <- nr(1,nr(2,nr(3,nr(nr(4,5,1.26),nr(6,7,1.93),2.87),3.72),4.68),5.84)
  c2 <- nr(8,nr(9,10,3.25),6.45)
  nr(c1,c2,9.82)
  txt(c(mean(xx[1:4]),mean(xx[5:8]),mean(xx[9:12]),xx[13]),86.7,c("C4","C1","C3","C2"),6.2)
  left <- 103.7;len <- 29.3
  txt(left+len/2,24.8,"Variance explained",6.4)
  txt(left+len*c(0,.5,1),29.53,c("0%","50%","100%"),6.2,c(0,.5,1))
  seg(left,32.47,left+len,32.47,ink,.5)
  pos <- left+c(0,.5,1)*len
  seg(pos,31.53,pos,32.47,ink,.44)
  for(i in 1:10){
    q <- as.numeric(v[i,-1]);a <- left+len*(cumsum(q)-q);nz <- q>0
    box(a[nz],yy[i]-2.415,len*q[nz],4.83,p$variance[nz])
    box(left,yy[i]-2.415,len,4.83,NA,"#455465",.44)
  }
  xb <- 5;yb <- 93.45;rw <- 25
  txt(xb+rw/2,90.54,"Estimated log(FC)",6.4)
  iw <- rw/301
  box(xb+(0:300)*iw,yb,pmin(iw+.36,rw-(0:300)*iw),2.47,lut)
  box(xb,yb,rw,2.47,NA,"#4D6176",.32)
  txt(xb+rw*c(0,.5,1),98.43,c("−3","0","3"),6.2,c(0,.5,1))
  kx <- c(38,64,91,115,38,64,91);ky <- c(rep(91.0,4),rep(97.55,3))
  box(kx,ky-1.27,2.54,2.54,p$variance,dark(p$variance),.42)
  txt(kx+3.75,ky,names(v)[-1],6.2,0)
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
