# Independent redrawing of Chang et al. Nature Biotechnology (2025), Fig. 4g, GBM39-ER.
# CC BY 4.0. GSE253407. See SOURCE.md for scope.
# https://doi.org/10.1038/s41587-024-02447-1
# Rscript --vanilla GBM39_ER_ecMYC.R . replay
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"; ink <- "#213249"
if(!font %in% systemfonts::system_fonts()$family)stop("Arial is required.")
stem <- "GBM39_ER_ecMYC";w <- 136; h <- 128; axis_pt <- 6.6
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

# A single locus and sample. These two arrays contain published display levels,
# not counts. Keep the printed cell annotation order, independent of raster height.
make_plot <- function(input,quartz_pdf=FALSE){
  mag <- 1;ox <- oy <- 0
  with(page(),{
    pal <- read_table("palette")
    hex <- function(r) pal$hex[pal$role==r]
    ct <- colorRampPalette(c("#FFFFFF",hex("contact")))(255)
    ct <- ct[1+round(254*((0:254)/254)^.72)]
    cp <- colorRampPalette(hex("copies"))(255)
    cls <- hex("cluster")
    mute <- "#435973"
    x0 <- 17.85;dx <- 112.8;yt <- 3.1;yb <- 73.7;dy <- 188*dx/498
    field <- function(name,y0,cols,nr,nc){
      con <- gzfile(file.path(input,paste0(name,".csv.gz")),"rt")
      on.exit(close(con))
      v <- as.matrix(read.csv(con,header=FALSE,colClasses="integer"))
      stopifnot(nrow(v)==nr,ncol(v)==nc,all(v>=0 & v<=255))
      if(quartz_pdf) v <- v[nr:1,,drop=FALSE]
      mapping <- ComplexHeatmap::ColorMapping(name=name,colors=setNames(c("#FFFFFF",cols),as.character(0:255)))
      lut <- as.character(ComplexHeatmap::map_to_colors(mapping,as.character(0:255)))
      # Square display pixels for both rasters, including the white triangle mask.
      step <- dx/nc
      data.frame(xx=(x0+(as.vector(col(v))-.5)*step)/w,
                 yy=1-(y0+(as.vector(row(v))-.5)*step)/h,
                 colour=lut[as.vector(v)+1L])
    }
    top <- field("contacts",yt,ct,251,499)
    lower <- field("copies",yb,cp,188,498)
    layer <- function(tab)geom_raster(data=tab,aes(x=xx,y=yy,fill=colour),
                                  inherit.aes=FALSE,interpolate=FALSE)
    ramp <- function(x,y,len,cols){
      put(rasterGrob(as.raster(matrix(cols,nrow=1)),X(x),Y(y),
          width=unit(len,"mm"),height=unit(2.25,"mm"),just=c(0,1),interpolate=FALSE))
      box(x,y,len,2.25,NA,mute,.37)
    }
    txt(x0,6.3,"GBM39-ER  ·  ecMYC",8.5,0,bold=TRUE)
    txt(116.5,5.55,"Contacts per cell",7.4)
    ramp(103.5,8,26,ct)
    txt(c(103.5,129.5),12.8,c("0.01","1"),7)
    axis_y <- yt+251*dx/499+.26
    seg(x0,axis_y,x0+dx,axis_y,mute,.54)
    ticks <- x0+dx*(0:40)/40
    seg(ticks,axis_y,ticks,axis_y+ifelse((0:40)%%5==0,1.39,.63),mute,.42)
    txt(2.3,63.9,"chr8 (Mb)",7.25,0)
    txt(ticks[seq(1,41,5)],63.9,sprintf("%.1f",seq(126.5,130.5,.5)),7.55)
    gene <- read_table("gene_tracks")
    seg(x0+gene$u*dx,67.3,x0+gene$v*dx,67.3,ink,ifelse(gene$weight==1,2.25,.58))
    txt(x0+dx*c(.185,.291,.383,.781),70.65,c("CASC8","MYC","PVT1","CCDC26"),7.6,italic=TRUE)
    ann <- read_table("row_groups");b <- read_table("tree")
    stopifnot(identical(ann$row,0:99),nrow(b)==297,all(ann$cluster%in%0:4))
    seg(2.35+11*b$x,yb+dy*b$y,2.35+11*b$x2,yb+dy*b$y2,mute,.38)
    box(x0-3.35,yb+dy*ann$row/100,2.48,dy/100,cls[1+ann$cluster])
    box(x0-3.35,yb,2.48,dy,NA,mute,.35)
    box(x0,yb,dx,dy,NA,mute,.4)
    txt(2.35,121.9,"Cluster",7.4,0)
    present <- sort(unique(ann$cluster))
    for(j in seq_along(present)){
      xk <- x0+12*(j-1);ck <- present[j]
      box(xk,120.62,2.56,2.56,cls[ck+1],dark(cls[ck+1]),.44)
      txt(xk+3.92,121.9,paste0("C",ck),7,0)
    }
    txt(96,121.9,"Inferred copy number",7.4,1)
    ramp(99.4,120.76,29.6,cp)
    txt(c(99.4,129),125.05,c("0","≥64"),7)
    cowplot::ggdraw()+layer(top)+layer(lower)+scale_fill_identity()+
      cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill="white",colour=NA),plot.margin=unit(rep(0,4),"mm"))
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
