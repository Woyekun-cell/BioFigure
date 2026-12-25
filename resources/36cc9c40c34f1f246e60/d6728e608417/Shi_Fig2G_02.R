# Chemotherapy-induced reactive myelopoiesis promotes expansion of immunosuppressive neutrophil-like monocytes in mice and humans
# https://insight.jci.org/articles/view/198360/figure/2
# Method only: https://github.com/powellgenomicslab/Nebulosa/blob/aa4b6ff06fe987ca07ddfbf866ed25541f1e8d27/R/helpers.R#L39-L72
# https://github.com/powellgenomicslab/Nebulosa/blob/aa4b6ff06fe987ca07ddfbf866ed25541f1e8d27/R/kde.R
# Two independent display tables fitted to the paper image. 2553 overview disks and 1599 detail disks. The display bar encodes relative colors only. No underlying cell count or density measurements.
# Read Nebulosa package source helpers.R and kde.R, unrelated to the authors unpublished custom code. Use registered source colors for the image replay. On separate new-cell input compute ks kernel densities weighted by each gene and multiply them at each embedding position.
# Visual reconstruction only. No original embedding, expression values or author plotting script. The paper labels Mpo1+Elane+Prtn3+S100a9+ but describes Mpo, Elane, Prtn3 and Ctsg in the text. No quantitative or co-positivity inference.
# Requires Arial, ggplot2, grid, ragg, systemfonts, cowplot. New data also require ks.
# Run with Rscript from any directory. Optional arguments: data directory, output directory.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1E303F"
if (!font %in% systemfonts::system_fonts()$family) stop("Install Arial before plotting.")
read_input <- function(folder, file) {
  read.csv(file.path(folder, file), stringsAsFactors = FALSE, na.strings = "", check.names = FALSE)
}
export_pdf <- function(p, path) {
  if (capabilities("aqua")) {
    grDevices::quartz(type = "pdf", file = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  } else {
    grDevices::cairo_pdf(filename = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  }
  on.exit(dev.off())
  print(p)
}


# Positions in mm from the upper left. Scale data before composing the layers.
page <- function() {
  g <- list()
  put <- function(ob) {g[[length(g)+1L]] <<- ob; invisible(NULL)}
  X <- function(a) unit(a/w,"npc")
  Y <- function(b) unit(1-b/h,"npc")
  seg <- function(x,y,to,b,col=ink,lwd=.55,lt=1) put(segmentsGrob(X(x),Y(y),X(to),Y(b),gp=gpar(col=col,lwd=lwd,lty=lt,lineend="butt")))
  box <- function(x,y,dx,dy,fill=NA,col=NA,lwd=.4) put(rectGrob(X(x),Y(y),X(dx),unit(dy/h,"npc"),just=c(0,1),gp=gpar(fill=fill,col=col,lwd=lwd)))
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.96)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Shi_Fig2G_02"
w <- 90
h <- 107
axis_pt <- 8.4
key_pt <- 7
layout_boxes <- data.frame(id=c('data','labels','legend'),x=c(10,1,69),y=c(8,1,18),w=c(70,88,20),h=c(89,105,76))
# Input: cell_id,UMAP_1,UMAP_2,focus, followed by 2 to 6 normalized gene columns.
# focus is 0/1. Use one shared embedding and assign membership before KDE.
from_cells <- function(path) {
  x <- read.csv(path,check.names=FALSE,colClasses=c(cell_id='character'),na.strings='')
  stopifnot(identical(names(x)[1:4],c('cell_id','UMAP_1','UMAP_2','focus')),
            !anyDuplicated(names(x)),!anyDuplicated(x$cell_id),!anyNA(x),all(nzchar(trimws(x$cell_id))),
            ncol(x)%in%6:10,all(vapply(x[-1],is.numeric,logical(1))),
            all(is.finite(as.matrix(x[-1]))),all(x$focus%in%0:1),all(as.matrix(x[-(1:4)])>=0))
  ids <- which(x$focus==1)
  pos <- as.matrix(x[ids,2:3])
  stopifnot(length(ids)>=6,qr(scale(pos,scale=FALSE))$rank==2)
  expr <- x[ids,-(1:4),drop=FALSE]
  if(any(colSums(expr)<=0))stop('Every gene needs positive signal within the focus subset.')
  # Same ks weighting and grid lookup as Nebulosa's ks path. Unsmoothed
  # expression is never multiplied directly. No fitting on the global sample.
  kd <- vapply(expr,function(v) {
    f <- ks::kde(pos,w=v/sum(v)*length(v))
    a <- findInterval(pos[,1],f$eval.points[[1]])
    b <- findInterval(pos[,2],f$eval.points[[2]])
    stopifnot(all(a>0 & b>0))
    f$estimate[cbind(a,b)]
  },numeric(length(ids)))
  z <- apply(kd,1,prod)
  stopifnot(all(is.finite(z)),diff(range(z))>0)
  dens <- as.data.frame(kd); names(dens) <- paste0("density_",names(expr))
  list(base=x,genes=names(expr),detail=data.frame(x[ids,1:3],dens,joint=z,check.names=FALSE))
}
make_plot <- function(folder,reuse=NULL){
  paper <- is.null(reuse)
  if(paper){
    a <- read_input(folder,"overview.csv")
    b <- read_input(folder,"detail.csv")
    stopifnot(!anyDuplicated(a$mark_id),!anyDuplicated(b$mark_id),
       all(a$layer%in%c('Mo','background')),all(b$bar_index%in%0:86),
       all(a$x_px%in%185:975),all(a$y_px%in%762:1220),
       all(b$x_px%in%542:990),all(b$y_px%in%173:700))
    ax <- 11.5+(a$x_px-194)*.078; ay <- 62.7+(a$y_px-771)*.078
    bx <- 28+(b$x_px-549)*.090; by <- 9.6+(b$y_px-180)*.090
    focus <- a$layer=='Mo'; bins <- b$bar_index+1
    tag <- 'Mpo1+Elane+Prtn3+S100a9+' # exact printed label only
  }else{
    a <- reuse$base; b <- reuse$detail
    fit <- function(dat,cx,cy,width,height){
      uv <- as.matrix(dat[,2:3]); r <- apply(uv,2,range)
      s <- min(c(width,height)/(r[2,]-r[1,]))
      sweep(sweep(uv,2,colMeans(r),'-') %*% diag(c(s,-s)),2,c(cx,cy),'+')
    }
    ab <- fit(a,42,77,62,38);bb <- fit(b,38,33,56,47)
    ax <- ab[,1];ay <- ab[,2];bx <- bb[,1];by <- bb[,2]
    focus <- a$focus==1; bins <- 1+round(86*(b$joint-min(b$joint))/diff(range(b$joint)))
    tag <- paste(reuse$genes,collapse=' + ')
    if(nchar(tag)>40)stop('Use short gene names for this panel width.')
  }
  lut <- grDevices::colorRampPalette(c('#1F225A','#494895','#8555A1','#BD638D','#EA896F','#FBB85F','#FFE295'),space='Lab')(87)
  with(page(),{
    dot <- function(x,y,r,cl){
      arc <- 2*pi*(0:19)/20
      put(polygonGrob(X(rep(x,each=20)+r*cos(arc)),Y(rep(y,each=20)+r*sin(arc)),
        id=rep(seq_along(x),each=20),gp=gpar(fill=cl,col=NA)))
    }
    if(paper){
      seg(19.5,47,55,75.3,'#516074',1.22,2)
      seg(70.6,24,63.5,75.3,'#516074',1.22,2)
    }
    txt(if(paper)47 else 40,4.8,tag,if(nchar(tag)>32)7 else axis_pt)
    mo <- '#00847D'
    j <- order(focus)
    dot(ax[j],ay[j],if(paper).427 else min(.87,23/sqrt(nrow(a))),ifelse(focus[j],mo,'#D0D5DB'))
    j <- order(bins)
    dot(bx[j],by[j],if(paper).394 else min(.93,19/sqrt(nrow(b))),lut[bins[j]])
    txt(78.7,26,'Joint density',key_pt)
    for(k in 0:86)box(72.8,29+k*18/87,2.45,18/87+ifelse(k<86,.07,0),lut[87-k])
    txt(77.2,29.8,'High',key_pt,0)
    txt(77.2,46.2,'Low',key_pt,0)
    dot(if(paper)71 else 75.8,82,.87,mo)
    txt(if(paper)73.4 else 78.2,82,if(paper)'Mo' else 'Focus',key_pt,0)
    seg(6.8,101,21,101,ink,.8);seg(6.8,101,6.8,88,ink,.8)
    tri <- function(x,y)put(polygonGrob(X(x),Y(y),gp=gpar(fill=ink,col=NA)))
    tri(c(21,21,24),c(100.25,101.75,101))
    tri(c(6.05,7.55,6.8),c(88,88,85))
    txt(26,101,'UMAP_1',axis_pt,0)
    txt(5.5,77,'UMAP_2',axis_pt,angle=90)
    plot()
  })
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  stopifnot(length(opt) %in% c(0,1,2,3))
  new_data <- if(length(opt)==3) from_cells(opt[3]) else NULL
  p <- make_plot(input,new_data)
  if(!is.null(new_data))write.csv(new_data$detail,file.path(out,"joint_density.csv"),row.names=FALSE)
  if(length(opt)>2)stem <- "Joint_density_new_cells"
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
