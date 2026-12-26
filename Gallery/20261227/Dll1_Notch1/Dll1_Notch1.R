# Replot of Liu et al., Nature Genetics Fig. 3b,d. https://doi.org/10.1038/s41588-026-02624-9
# Rscript --vanilla Dll1_Notch1.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "Dll1_Notch1";w <- 183; h <- 96; axis_pt <- 6.6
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
# Independent redraw from an HQ receiver list, reconstructed neighbours and measured chord proportions.
ribbon_layout <- function(tab,cols){
  mat <- as.matrix(unclass(xtabs(relative_width ~ sender+receiver,tab)))
  rownames(mat) <- paste0("s",rownames(mat));colnames(mat) <- paste0("r",colnames(mat))
  groups <- c(rownames(mat),colnames(mat))
  grDevices::pdf(NULL,width=10,height=10)
  on.exit({circlize::circos.clear();invisible(dev.off())})
  circlize::circos.clear()
  data <- circlize::chordDiagram(mat,reduce=0,annotationTrack=NULL,link.sort=TRUE,
    grid.col=setNames(cols[substring(groups,2)],groups),link.visible=FALSE)
  data[data$value1>0,]
}
make_plot <- function(input){
 mag <- 1;ox <- -2.95;oy <- 0
 with(page(),{
  p <- read_table("palette");colour <- setNames(p$hex,p$key)
  d <- read.csv(gzfile(file.path(input,"spots.csv.gz")))
  e <- read_table("edges");tab <- read_table("ribbons")
  first <- stem=="Dll1_Notch1"
  stopifnot(!anyDuplicated(d$site),sum(d$receiver)==if(first)5625 else 4697,nrow(e)==500,
    all(d$sender[e$sender]==1),all(d$receiver[e$receiver]==1),abs(sum(tab$relative_width)-1)<1e-8)
  # Orthographic projection of one section into two display planes.
  xx <- d$x-mid(d$x); yy <- d$y-mid(d$y)
  angle <- .45;u <- xx*cos(angle)+yy*sin(angle);v <- yy*cos(angle)-xx*sin(angle)
  a <- 48+77*(u-mid(u))/ext(u);b <- 36*(v-mid(v))/ext(v)
  y1 <- 26.5+b;y2 <- 71+b
  cc <- colour[d$region_est]
  grey <- rgb(t(col2rgb(cc))*.20+255*.80,maxColorValue=255)
  tissue <- function(y,sel){
    j <- sel==0
    circ(a[j],y[j],.153,grey[j])
    circ(a[!j],y[!j],.203,cc[!j],dark(cc[!j],.88),.055)
  }
  tissue(y2,d$sender)
  seg(a[e$sender],y2[e$sender],a[e$receiver],y1[e$receiver],adjustcolor("#38536C",alpha.f=.16),.25)
  tissue(y1,d$receiver)
  txt(48,3.5,if(first)"Dll1–Notch1" else "Fgf8–Fgfr1",6.6,italic=TRUE)
  txt(4.6,26.5,"Receivers",6.6,angle=90)
  txt(4.6,71,"Senders",6.6,angle=90)
  seg(4.6,54,4.6,44,ink,.62);poly(c(3.89,5.31,4.6),c(44,44,42.05),ink)
  txt(48,92.45,if(first)"Contact-dependent" else "Diffusion-dependent",6.4)
  # Each side spans the same angle; groups have separate scales and one shared colour dictionary.
  px <- 133;py <- 48.2;rad <- 33.45
  geo <- function(a,r=rad)cbind(px+cos(a*pi/180)*r,py+sin(a*pi/180)*r)
  orderS <- p$key[order(p$sender_order)][sort(p$sender_order)>0]
  orderR <- p$key[order(p$receiver_order)][sort(p$receiver_order)>0]
  major <- 17;gap <- if(first)1.5 else 1.66;delta <- 180-major-(length(orderS)-1)*gap
  sector <- function(nms,values,start,tag){
    widths <- delta*as.numeric(values[nms])
    left <- start+cumsum(widths+gap)-widths-gap
    data.frame(key=nms,lo=left,hi=left+widths,row.names=paste0(tag,nms))
  }
  sect <- rbind(sector(orderS,tapply(tab$relative_width,tab$sender,sum),major/2,"s"),
                sector(orderR,tapply(tab$relative_width,tab$receiver,sum),180+major/2,"r"))
  links <- ribbon_layout(tab,colour)
  stopifnot(nrow(links)==nrow(tab),all(sect$hi>sect$lo))
  tt <- seq(0,1,length.out=44)
  bez <- function(p,q)outer((1-tt)^2,p)+outer(tt^2,q)+outer(2*tt*(1-tt),c(px,py))
  # Ribbon endpoints are obtained from the circlize stack order. No inferred absolute counts.
  for(i in order(-links$value1)){
    r <- links[i,]
    sa <- sect[r$rn,"lo"]+delta*r$x1;ta <- sect[r$cn,"lo"]+delta*r$x2
    sw <- delta*r$value1;tw <- delta*r$value2
    src <- geo(seq(sa-sw,sa,length.out=18));dst <- geo(seq(ta-tw,ta,length.out=18))
    vtx <- rbind(src,bez(src[18,],dst[1,]),dst,bez(dst[18,],src[1,]))
    poly(vtx[,1],vtx[,2],adjustcolor(colour[substring(r$rn,2)],alpha.f=.52))
  }
  # Separate radial annotations without changing either endpoint of a ribbon.
  phi <- (sect$lo+sect$hi)/2
  thetaLabel <- phi
  for(id in list(seq_along(orderS),length(orderS)+seq_along(orderR))){
    phi0 <- phi[id]
    thetaLabel[id] <- isoreg(phi0-seq_along(id)*4.62)$yf+seq_along(id)*4.62
  }
  for(i in seq_len(nrow(sect))){
    z <- sect[i,];theta <- seq(z$lo,z$hi,length.out=44)
    pp <- rbind(geo(theta,rad+.6),geo(rev(theta),rad+2.38))
    poly(pp[,1],pp[,2],colour[z$key],dark(colour[z$key]),.34)
    t <- thetaLabel[i]
    if(abs(phi[i]-t)>.44){
      line <- rbind(geo(phi[i],rad+2.45),geo(t,rad+3.35))
      path(line[,1],line[,2],"#607080",.32)
    }
    lab <- geo(t,rad+3.88);left <- t>90 && t<270
    txt(lab[1],lab[2],z$key,6.2,as.numeric(left),ink,if(left)180-t else -t)
  }
  txt(px,3.25,"Receiving tissues · all pairs",6.4)
  txt(px,93.1,"Sending tissues",6.4)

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
