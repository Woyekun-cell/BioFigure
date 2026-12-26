# Qiu et al., Nature Genetics 54 (2022), Fig. 2c. doi:10.1038/s41588-022-01018-x
# Rscript --vanilla Qiu_Fig2c.R [directory_with_csv_files] [output_directory]
# Input is the author's D3 graph, with repeated copies of a state collapsed.
# Spacing represents successive sampling stages, not elapsed time.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
if(!font %in% systemfonts::system_fonts()$family) stop("Install Arial before plotting.")
ink <- "#232C35"
# BioFigure: AAAS inspired 5 and 8, NEJM inspired 2 and 3, Dark2 7, JAMA 1.
pal <- c("Neuroectoderm"="#008280","Surface ectoderm"="#A20056",
         "Mesoderm"="#0072B5","Endoderm"="#A6761D","Extraembryonic"="#E18727","Other"="#374E55")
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

stem <- "Qiu_Fig2c"
w <- 210; h <- 197; axis_pt <- 6.65
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,2,18),y=c(2,1,5),
                           w=c(168,207,66),h=c(185,195,44))
read_graph <- function(input) {
  read <- function(file) read.csv(file.path(input,file),stringsAsFactors=FALSE,na.strings="")
  n <- read("nodes.csv"); e <- read("edges.csv")
  stopifnot(all(c('state_id','stage_order','stage','row','annotation','group') %in% names(n)),
            all(c('source','target','weight') %in% names(e)),!anyNA(n),!anyNA(e))
  a <- match(e$source,n$state_id); b <- match(e$target,n$state_id)
  labs <- unique(n[c("row","annotation","group")]); labs <- labs[order(labs$row),]
  stages <- unique(n[c("stage_order","stage")]); stages <- stages[order(stages$stage_order),]
  stopifnot(!anyNA(c(a,b)),!anyDuplicated(n$state_id),!anyDuplicated(n[c("row","stage_order")]),
            all(n$state_id==paste(n$stage,n$annotation,sep=":")),
            !anyDuplicated(e[c("source","target")]),all(e$weight>.2 & e$weight<=1),
            all(n$stage_order[b]-n$stage_order[a]==1),
            all(n$group %in% names(pal)),nrow(labs)==96,nrow(stages)==21,
            all(labs$row==seq_len(nrow(labs))),all(stages$stage_order==seq_len(nrow(stages))),
            !anyDuplicated(labs$annotation),!anyDuplicated(stages$stage),
            stages$stage[1]=='E3',all(stages$stage[15:16]==c('E8.5a','E8.5b')))
  list(n=n,e=e,a=a,b=b,labs=labs,stages=stages)
}
make_plot <- function(input) {
  graph <- read_graph(input); n <- graph$n; e <- graph$e
  with(page(),{
    cols <- seq(4.3,168.5,length.out=21)
    rows <- seq(4,185,length.out=96)
    xx <- cols[n$stage_order]; yy <- rows[n$row]
    a <- graph$a; b <- graph$b
    edge_col <- function(z) rgb(38,42,50,alpha=round(z*255),maxColorValue=255)
    # Cubic links with both controls on the mid-column. Sampled to retain
    # one identifiable vector path for every directed edge in the PDF.
    t <- seq(0,1,length.out=65)
    tx <- 1.5*t-1.5*t*t+t^3; ty <- 3*t*t-2*t^3
    for(j in order(e$weight)) {
      x <- xx[a[j]] + (xx[b[j]]-xx[a[j]])*tx
      y <- yy[a[j]] + (yy[b[j]]-yy[a[j]])*ty
      put(polylineGrob(X(x),Y(y),gp=gpar(col=edge_col(e$weight[j]),lwd=2.34,lineend="round",linejoin="round")))
    }
    dot <- function(x,y,col,diam=1.64) {
      put(circleGrob(X(x),Y(y),r=unit(diam/2,"mm"),
                     gp=gpar(fill=col,col="#FFFFFF",lwd=.24)))
    }
    dot(xx,yy,unname(pal[n$group]))
    txt(170.8,rows,graph$labs$annotation,5.4,0)
    # The E3 root is auxiliary. The visible day scale begins at E3.5.
    tx <- cols[-1]
    seg(tx,187.25,tx,188.35,"#606973",.55)
    txt(tx,190.6,sub("^E","",graph$stages$stage[-1]),6.65)
    txt(174.4,190.6,"Embryonic day",6.65,0)
    y <- seq(13.5,38.5,by=5)
    dot(rep(26,6),y,unname(pal),2.22)
    txt(29,y,names(pal),6.15,0)
    txt(63.8,11.7,"Edge weight",6.25)
    # The same alpha law is used for the key and every link.
    z <- seq(1,.2,length.out=160)
    # Composite over white first to prevent seams in overlapping vector strips.
    ramp <- rgb(round(255-217*z),round(255-213*z),round(255-205*z),maxColorValue=255)
    box(61,seq(15.8,38,length.out=160),3.1,.36,ramp)
    at <- c(1,.75,.50,.25)
    y <- 15.8+22.2*(1-at)/.8
    seg(64.45,y,65.45,y,ink,.44)
    txt(66.3,y,sprintf("%.2f",at),6.15,0)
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
