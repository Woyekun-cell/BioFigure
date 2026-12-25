# Introgression and disruption of migration routes have shaped the genetic integrity of wildebeest populations.
# https://pmc.ncbi.nlm.nih.gov/articles/PMC11014984/#Fig1
# https://github.com/popgenDK/seqAfrica_wildebeest/blob/72b1b3b8dee96c50813bd50e08c66da6f370e1b0/MainFigure/MainFigure1.R#L46
# https://pmc-oa-opendata.s3.amazonaws.com/PMC11014984.1/41467_2024_47015_MOESM10_ESM.zip
# 111 samples, 144 source rows split into twelve rank slots with twelve repeating colors. 693 within-group pairs after matching both matrix axes to the order file. Correlation color limits -0.25 and 0.25.
# Adapt Liu MainFigure1.R panel C. Reconstruct barplot insertion order and population breaks. Compute unique within-group pairs, rotate cells and draw group means from the upper triangle.
# No new genetic inference. Q column identity follows published plot order because the source Q file is unlabeled. Pair values outside the color scale are saturated only on display.
# Requires Arial, ggplot2, grid, ragg, systemfonts, cowplot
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

stem <- "Wildebeest_Fig1c"
w <- 183
h <- 83
axis_pt <- 8.5
key_pt <- 7.4
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(16,1,17),y=c(3,1,1),w=c(163,181,34),h=c(56,81,14))
make_plot <- function(folder) {
  q <- read_input(folder,"ancestry.csv")
  r <- read_input(folder,"residuals.csv")
  stopifnot(!anyDuplicated(q[c("column","rank")]),!anyDuplicated(q[c("sample","component")]),
            !anyDuplicated(r[c("i","j")]),nrow(q)==1332,nrow(r)==693,all(q$Q>=0),all(abs(r$r)<=1))
  q <- q[order(q$column,q$rank),]
  ids <- q[q$rank==1,]
  stopifnot(identical(ids$column,1:111),!anyDuplicated(ids$sample),all(q$component%in%1:12),
      all(q$rank==rep(1:12,111)),all(q$column==rep(1:111,each=12)),all(q$sample==ids$sample[q$column]),
      all(q$population==ids$population[q$column]),all(abs(tapply(q$Q,q$column,sum)-1)<2e-6),
      all(r$i<r$j),all(r$sample1==ids$sample[r$i]),all(r$sample2==ids$sample[r$j]),
      all(r$population==ids$population[r$i]),all(r$population==ids$population[r$j]))
  groups <- rle(ids$population)
  stopifnot(length(groups$values)==12,!anyDuplicated(groups$values),sum(choose(groups$lengths,2))==nrow(r))
  cols <- c("#184E71","#E86649","#B25D93","#E6AD42","#8962B4","#267AB2","#739AAF","#93CED6","#27A785","#62B9CA","#6462A3","#128A99")
  scale_r <- colorRampPalette(c("#315799","#F3F3EF","#AD4233"))(501)
  tone <- function(v)scale_r[251+round(1000*pmax(-.25,pmin(.25,v)))]
  with(page(),{
    dx <- 1.46; x0 <- 16; upper <- 24; bottom <- 55.5
    Yq <- function(v)bottom-(bottom-upper)*v
    # Underpaint equal contiguous basal colors so PDF viewers cannot introduce white seams.
    runs <- rle(ids$component)
    box(x0+dx*(cumsum(runs$lengths)-runs$lengths),upper,dx*runs$lengths,bottom-upper,cols[runs$values])
    base <- ave(q$Q,q$column,FUN=cumsum)
    box(x0+dx*(q$column-1),Yq(base),dx,(bottom-upper)*q$Q,cols[q$component])
    b <- cumsum(groups$lengths); a <- b-groups$lengths
    seg(x0+dx*b[-12],upper,x0+dx*b[-12],bottom,'#203549',.43,2)
    xx <- x0+dx*(r$i+r$j-1)/2
    yy <- upper-.42-dx*(r$j-r$i)/2
    put(polygonGrob(X(rep(xx,each=4)+rep(c(-1,0,1,0)*dx/2,nrow(r))),
                    Y(rep(yy,each=4)+rep(c(0,-1,0,1)*dx/2,nrow(r))),
                    id=rep(seq_len(nrow(r)),each=4),gp=gpar(fill=tone(r$r),col='white',lwd=.24)))
    for(k in 1:12) {
      x <- x0+dx*(a[k]+b[k])/2; rad <- dx*groups$lengths[k]/2
      seg(x-rad+.25,upper-.67,x,upper-.42-rad,ink,.55)
      seg(x,upper-.42-rad,x+rad-.25,upper-.67,ink,.55)
      box(x-rad+.22,bottom+.82,2*rad-.44,1.2,tone(mean(r$r[r$population==groups$values[k]])))
      seg(x-rad+.22,bottom+2.1,x+rad-.22,bottom+2.1,ink,.42)
      txt(x,bottom+3.7,groups$values[k],angle=90,adj=1)
    }
    seg(14.7,upper,14.7,bottom)
    vv <- c(0,.5,1);seg(13.6,Yq(vv),14.7,Yq(vv))
    txt(12.6,Yq(vv),vv,adj=1)
    txt(4,(bottom+upper)/2,"Ancestry proportion",angle=90)
    txt(x0+111*dx/2,8,"K = 12",bold=TRUE)
    txt(32,3.7,"Residual correlation",key_pt)
    box(18+(0:200)*28/201,6.1,28/201+.19,2.6,tone(seq(-.25,.25,length.out=201)))
    txt(c(18,32,46),11.25,c("−0.25","0","0.25"),key_pt)
    plot()
  })
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  p <- make_plot(input)
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
