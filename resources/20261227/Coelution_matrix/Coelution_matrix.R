# Independent redrawing of Frommelt et al. Nature Methods (2024), Fig. 5b.
# https://doi.org/10.1038/s41592-024-02211-y
# Rscript --vanilla Coelution_matrix.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "Coelution_matrix";w <- 167; h <- 199; axis_pt <- 6.6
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

# Paired fraction windows, aligned by worksheet display rows, with independent names.
make_plot <- function(input){
  mag <- 1;ox <- 8;oy <- 0
  with(page(),{
    d <- read_table("intensities");p <- read_table("palette")
    lut <- colorRampPalette(p$hex[p$role=="intensity"])(401)
    tones <- p$hex[p$role=="block"]
    bins <- sprintf("bin%02d",1:17)
    stopifnot(all(bins %in% names(d)),all(table(d$start)==c(47,27)),
      !anyDuplicated(d[c("start","display_row")]),!anyNA(d[bins]),all(d[bins]>=0 & d[bins]<=1))
    cell <- 3.14;top <- 10.4;gap <- 2.08
    yr <- function(id,grp)top+(id-.5)*cell+(grp-1)*gap
    bottom <- yr(49,7)+cell/2
    group <- list("PFD subunits",c("CCT/TRiC","subunits"),c("Reported","cochaperones"),
                c("Shuttled","substrates"),c("CCT/TRiC","substrates"),c("Shared","unclassified"),
                c("Section-specific","unclassified"))
    for(bid in 1:7){
      loc <- range(yr(d$display_row[d$block==bid],bid))
      a <- group[[bid]]
      txt(28.5,mean(loc)+3.75*(seq_along(a)-mean(seq_along(a))),a,6.6,1)
      box(30.8,loc[1]-cell/2,1.05,diff(loc)+cell,tones[bid],dark(tones[bid]),.34)
    }
    for(j in 1:2){
      x0 <- c(47,105)[j];st <- c(18,50)[j];m <- d[d$start==st,]
      txt(x0+8.5*cell,5,c("CCT/TRiC–PFD","Canonical PFD")[j],7.1)
      for(i in seq_len(nrow(m))){
        t <- m[i,]; val <- unlist(t[bins],use.names=FALSE)
        y <- yr(t$display_row,t$block)
        box(x0+cell*0:16,y-cell/2,cell,cell,lut[1+round(400*val)],"#DBE6E9",.23)
        txt(if(j==1)x0-1.7 else x0+cell*17+1.7,y,t$gene,6.6,if(j==1)1 else 0)
      }
      tx <- seq(0,16,by=4)
      axis <- bottom+1.12
      seg(x0,axis,x0+cell*17,axis,ink,.51)
      seg(x0+(tx+.5)*cell,axis,x0+(tx+.5)*cell,axis+1.12,ink,.51)
      txt(x0+(tx+.5)*cell,axis+3.62,st+tx,6.6)
      txt(x0+8.5*cell,axis+7.8,"Fraction",6.6)
    }
    xl <- 91;yl <- 191.95
    txt(xl-4,yl,"Normalized MS2 intensity",6.4,1)
    box(xl+(0:400)*42/401,yl-1.43,pmin(.32,42-(0:400)*42/401),2.86,lut)
    box(xl,yl-1.43,42,2.86,NA,"#5E7786",.37)
    txt(xl+c(0,21,42),yl+3.78,c("0","0.5","1"),6.2)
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
