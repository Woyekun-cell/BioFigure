# Lomakin et al. Nature (2022), Fig. 4b, 10.1038/s41586-022-05425-2
# Rscript --vanilla Lomakin_Fig4b.R [input_dir] [output_dir]
# Input: fig 4be proportions plus the published tree display. No sequence data.
# Clone colours drawn from BioFigure, named to keep every layer in sync.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1D2331"
pal <- c("P1-purple"="#A998C8","P1-blue"="#599EC2","P1-green"="#009E73",
         "P1-grey"="#91A3A8","P1-orange"="#E18727","P1-red"="#D97C8B",
         "Wildtype"="#1B1919")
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
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.90)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Lomakin_Fig4b"
w <- 180; h <- 41; axis_pt <- 7.15
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(8,1,155),y=c(7,1,1),
                           w=c(146,153,24),h=c(27,39,39))
# Linear fraction against white, with no row normalisation.
tone <- function(color,s) {
  rgb0 <- as.numeric(col2rgb(color))
  stopifnot(all(is.finite(s)),min(s)>=0,max(s)<=1)
  v <- round(255-(255-rgb0)%o%s)
  rgb(v[1,],v[2,],v[3,],maxColorValue=255)
}
load_tables <- function(folder) {
  r <- read_input(folder,"regions.csv"); a <- read_input(folder,"tree.csv")
  a <- a[order(a$display_row),]
  stopifnot(identical(a$clone,names(pal)), identical(a$display_row,1:7),
            all(a$highlight %in% 0:1),all(is.finite(a$paper_x_pt[1:6])),
            all(a$parent[1:6] %in% c("root",a$clone[1:6])),
            !anyDuplicated(r[c("sample","region")]), !anyDuplicated(r[c("sample","display_order")]),
            !anyNA(r$region), all(r$sample %in% c("P1-D1","P1-D2")))
  frac <- as.matrix(r[names(pal)])
  stopifnot(all(is.finite(frac)),min(frac)>=0,max(frac)<=1,max(abs(rowSums(frac)-1))<1e-6)
  # BaSISS sort_ids uses the original clone order (not the final vertical order).
  cancer <- frac[,c(4,3,1,2,6,5),drop=FALSE]
  ix <- order(r$sample,!(rowSums(cancer)>.4),max.col(cancer,ties.method="first"),
              -apply(cancer,1,max),r$display_order)
  r <- r[ix,]
  d <- split(r,r$sample)
  stopifnot(length(d)==2L,all(lengths(lapply(d,function(x)x$region))==c(114L,40L)),
            all(vapply(d,function(x)all(x$display_order==seq_len(nrow(x))),logical(1))))
  list(tree=a,samples=d)
}
make_plot <- function(input) {
  tab <- load_tables(input); tr <- tab$tree
  with(page(),{
    top <- 7.4; rh <- 3.74; edge <- top+7*rh; cy <- top+(1:7-.5)*rh
    # Retain horizontal distances from the published tree and align to clone rows.
    root <- 9.3
    xx <- root+(tr$paper_x_pt-72.48)*.455
    names(xx) <- names(cy) <- tr$clone
    cols <- unname(pal[tr$clone])
    muted <- "#DFE3E7"
    node <- ifelse(tr$highlight==1,cols,muted)
    txt(2,3.46,"P1 tree",adj=0)
    txt(41.45,3.46,"Clone")
    for(k in 1:6) {
      pa <- tr$parent[k]
      px <- if(pa=="root")root else xx[[pa]]
      py <- if(pa=="root")cy[k] else cy[[pa]]
      seg(px,py,px,cy[k],node[k],.7)
      seg(px,cy[k],xx[k],cy[k],node[k],.7)
      # Leave the space immediately to the right of the trunk for the count.
      seg(if(k==4) 24.65 else xx[k]+1.65,cy[k],39.74,cy[k],node[k],.63,"22")
    }
    put(circleGrob(X(xx[1:6]),Y(cy[1:6]),r=unit(1.48,"mm"),gp=gpar(col=NA,fill=node[1:6])))
    box(40.06,top+(0:6)*rh,3.39,rh,c(node[1:6],cols[7]))
    txt(16.37,cy[2:3],tr$gene[2:3],6.85,1,italic=TRUE)
    txt(20.8,cy[6],tr$gene[5],6.85,0,italic=TRUE)
    txt(c(xx[2]-2.43,21.88,12.95,24.35),c(cy[1]+.34,cy[4],cy[4]+2.38,cy[5]-1.56),
        tr$mutations[2:5],6.15,col="#626B73")
    seg(root,cy[7],38.63,cy[7],ink,.68)
    put(polygonGrob(X(c(38.1,39.35,38.1,38.38)),Y(c(cy[7]-.58,cy[7],cy[7]+.58,cy[7])),gp=gpar(fill=ink,col=NA)))
    txt(c(root,37.62),cy[7]+2.26,c("0","37"),6.35)
    txt(23.6,37.67,"Time (years)",6.65)
    # One vertical mark for each microregion in each track, as in the paper.
    # Both sample tracks share pitch and use exact fractions from Source Data.
    pitch <- .697
    for(j in 1:2){
      d <- tab$samples[[j]]
      x0 <- c(44.55,44.55+114*pitch+1.78)[j]
      x <- x0+(d$display_order-.5)*pitch
      x1 <- x0+nrow(d)*pitch
      txt((x0+x1)/2,3.46,paste(names(tab$samples)[j],"microregions"))
      for(k in 1:7){
        value <- d[[tr$clone[k]]]
        box(x-pitch*.466,cy[k]-rh*.494,pitch*.932,rh*.988,tone(cols[k],value))
      }
      seg(x0,top,x0,edge,lwd=.58); seg(x0,edge,x1,edge,lwd=.58)
      seg(x,edge,x,edge+.33,lwd=.29)
      ix <- which(!is.na(d$callout))
      seg(x[ix],edge,x[ix],edge+1.43,lwd=.64)
      txt(x[ix],37.16,d$callout[ix],6.6)
    }
    # Label every key, in actual track order rather than notebook legend order.
    txt(167.1,3.46,"Region composition (%)",6.25)
    keyx <- 166.42; keyw <- 11.6
    txt(keyx-1.15,cy,c(tr$clone[1:6],"WT"),6.12,1)
    for(k in 1:7) {
      steps <- seq(0,1,length.out=11L)
      box(keyx+(0:10)*keyw/11,cy[k]-1.34,keyw/11,2.68,tone(cols[k],steps))
      box(keyx,cy[k]-1.34,keyw,2.68,NA,"#68737F",.37)
    }
    at <- keyx+keyw*c(.5,5.5,10.5)/11
    seg(at,cy[7]+1.34,at,cy[7]+2.29,lwd=.5)
    txt(at,36.51,c(0,50,100),6.12)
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
