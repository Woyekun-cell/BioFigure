# Independent redrawing of Frommelt et al. Nature Methods (2024), Fig. 5a.
# https://doi.org/10.1038/s41592-024-02211-y
# Rscript --vanilla Coelution_profiles.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "Coelution_profiles";w <- 183; h <- 109; axis_pt <- 6.6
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

# Intensities and aggregate traces are supplied by the authors, without rescaling.
make_plot <- function(input){
  mag <- 1;ox <- oy <- 0
  with(page(),{
    d <- read_table("profiles");p <- read_table("palette")
    cols <- setNames(p$hex,p$key)
    stopifnot(nrow(d)==408,!anyDuplicated(d[c("start","level","label","fraction")]),
              all(d$intensity>=0&d$intensity<=1),all(d$label %in% names(cols)))
    # Published peak bands read in fraction units. Standards come from the sheet.
    for(j in 1:2){
      x <- c(21,102)[j];st <- c(18,50)[j];dx <- 74/16
      xat <- function(v) x+dx*(v-st)
      v <- d[d$start==st,]
      txt(x+37,4,c("CCT/TRiC–PFD","Canonical PFD")[j],7.1)
      r <- unique(v[!is.na(v$standard_kda),c("fraction","standard_kda")])
      txt(xat(r$fraction),9.25,format(r$standard_kda,big.mark="",trim=TRUE),6.4)
      if(j==1)txt(4,9.25,"MW (kDa)",6.4,0)
      for(row in 1:2){
        top <- c(13.2,51)[row];hh <- 31.5;bottom <- top+hh
        wlab <- c("Subunits","Complexes")[row]
        yv <- function(value)bottom-value*hh
        band <- if(j==1)c(24.75,29.82)else c(54.3,61)
        box(xat(band[1]),top,diff(band)*dx,hh,"#F1F5F6")
        seg(xat(r$fraction),top,xat(r$fraction),bottom,"#93A0AF",.54,"32")
        seg(x,top,x,bottom,ink,.57);seg(x,bottom,x+74,bottom,ink,.57)
        ty <- seq(0,1,.25);tx <- seq(st,st+16,4)
        seg(xat(tx),bottom,xat(tx),bottom+1.25,ink,.54)
        if(j==1) {
          txt(8.4,top+hh/2,wlab,6.6,angle=90)
          seg(x-1.25,yv(ty),x,yv(ty),ink,.53)
          txt(x-2.6,yv(ty),c("0","0.25","0.50","0.75","1.00"),6.6,1)
        }
        if(row==2)txt(xat(tx),bottom+3.9,tx,6.6)
        sub <- v[v$level==c("Subunit","Complex")[row],]
        for(nm in intersect(names(cols),unique(sub$label))){
          z <- sub[sub$label==nm,];z <- z[order(z$fraction),]
          stopifnot(nrow(z)==17,all(z$fraction==st+(0:16)))
          path(xat(z$fraction),yv(z$intensity),cols[[nm]],if(row==1)1.05 else 1.53)
        }
      }
    }
    txt(3.65,48,"Normalized intensity",6.6,angle=90)
    txt(98.5,90.5,"Fraction",6.6)
    # Labels and hue families are shared by both chromatographic sections.
    for(j in 1:2){
      left <- c(16,110)[j]
      tag <- c("CCT/TRiC","PFD")[j]
      genes <- p$key[if(j==1)1:9 else 10:15]
      n <- seq_along(genes)-1
      yy <- 94+(n%%3)*5.05;xx <- left+21+(n%/%3)*22.8
      seg(left,99.05,left+5,99.05,cols[[tag]],1.53)
      txt(left+6.65,99.05,tag,6.4,0)
      seg(xx,yy,xx+5,yy,cols[genes],1.08)
      txt(xx+6.7,yy,genes,6.2,0)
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
