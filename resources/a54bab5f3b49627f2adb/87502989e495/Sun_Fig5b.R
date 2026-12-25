# Sun et al. | Nature 2025 | 5b | 10.1038/s41586-025-08843-0
# https://www.nature.com/articles/s41586-025-08843-0/figures/5
# https://github.com/schneebergerlab/pantohap/blob/be0f3c4fc50d7da9ebdda588cc2e5f0a01585890/plot_hap_graph_2.py
# https://static-content.springer-cdn.net/esm/art%3A10.1038%2Fs41586-025-08843-0/MediaObjects/41586_2025_8843_MOESM10_ESM.xlsx
# Excel Fig5a-b graph (5142 nodes) and Fig5b 445 pseudocontigs. Source Python readthreads keeps 285 paths. Paper PDF supplies lane order and local path highlights. All 7035 directed endpoints verified.
# Use author hapobject, readthreads and Counter logic. Build links through successive membership and draw cubic curves with a half-gap control distance. Render the same node positions in R grid.
# Target is the right Fig. 5b excerpt (24–59.1 Mb overview). Published counts exactly equal counts with first 78-node contig omitted. Keep both, without attributing a cause. H1–H3 are display keys.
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
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Sun_Fig5b"
w <- 182
h <- 131
axis_pt <- 8.3
key_pt <- 7.2
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(4,1,156),y=c(2,1,51),w=c(174,180,25),h=c(118,129,63))

make_plot <- function(folder, use_all_threads=FALSE) {
  a <- read_input(folder,"nodes.csv")
  e <- read_input(folder,"links.csv")
  a <- a[order(a$node_id),]; e <- e[order(e$source,e$target),]
  stopifnot(!anyDuplicated(a$node_id), !anyDuplicated(e[c("source","target")]),
            all(c(e$source,e$target) %in% a$node_id), all(a$end_bp>a$start_bp),
            !anyDuplicated(a[c("start_bp","lane")]))
  # Paper and complete-table versions are kept separate, including connectors.
  a$copy <- if(use_all_threads) a$cn_all_threads else a$cn_published
  e$hit <- if(use_all_threads) e$thread_all else e$thread_published
  counts <- c("#008280","#E18727","#BC3C29")
  real <- c(H1="#0072B5",H2="#7C50A1",H3x2="#C04767")
  overview <- a[a$start_bp>24e6,]; loc <- a[a$zoom==1,]
  stopifnot(nrow(loc)==231,all(overview$copy %in% 0:3),
      all((a$start_bp>45e6 & a$end_bp<=47500001)==(a$zoom==1)),
      all(tapply(ifelse(is.na(loc$observed_path),0,ifelse(loc$observed_path=="H3x2",2,1)),loc$start_bp,sum)==4))
  ox <- function(bp) 4+(bp/1e6-24)*174/35.1
  zx <- function(bp) 5+(bp/1e6-45)*146/2.5
  with(page(),{
    # Same 10 kb inset and midpoint cubic control points as plot_hap_graph_2.py.
    draw_graph <- function(m,fx,mid,pitch,obs=FALSE,mini=FALSE) {
      l <- fx(m$start_bp+10000); r <- fx(m$end_bp-10000); yc <- mid-pitch*m$lane
      ix <- match(e$source,m$node_id); jx <- match(e$target,m$node_id)
      ok <- !is.na(ix)&!is.na(jx)
      i <- ix[ok]; j <- jx[ok]; fg <- e$hit[ok]==1 & !obs
      stopifnot(all(r[i]<l[j]))
      curves <- function(use,stroke,width) {
        if(!any(use)) return(NULL)
        x1 <- r[i[use]];x2 <- l[j[use]];y1 <- yc[i[use]];y2 <- yc[j[use]]
        # Evaluate the author cubic on a fixed grid of parameters.
        u <- seq(0,1,length.out=if(mini) 8 else 23)
        xx <- outer(x1,1-u*1.5+1.5*u^2-u^3)+outer(x2,1.5*u-1.5*u^2+u^3)
        yy <- outer(y1,1-3*u^2+2*u^3)+outer(y2,3*u^2-2*u^3)
        put(polylineGrob(X(as.vector(t(xx))),Y(as.vector(t(yy))),
            id.lengths=rep(length(u),length(x1)),gp=gpar(col=stroke,lwd=width,linejoin="round",lineend="butt")))
      }
      curves(!fg,if(mini)"#C1CED5" else "#AEBEC8",if(mini).28 else .36)
      curves(fg,"#546C76",if(mini).40 else .71)
      seg(l,yc,r,yc,if(mini)"#BDCBD1" else "#ACBDC8",if(mini).47 else .74)
      active <- if(obs)!is.na(m$observed_path) else m$copy>0
      fill <- if(obs) unname(real[m$observed_path[active]]) else counts[m$copy[active]]
      bh <- if(mini) .67 else if(obs) ifelse(m$observed_path[active]=="H3x2",1.31,.72) else .75
      box(l[active],yc[active]-bh/2,r[active]-l[active],bh,fill,
          if(mini)NA else "#25394880",.22)
    }
    from <- ox(45e6);to <- ox(47.5e6)
    box(from,2.1,to-from,33.2,"#E5EEF1")
    # Keep the callout behind the axis, with no opaque overlay on any node.
    poly(c(from,to,to,151,5,from),c(35.45,35.45,38.5,50.8,50.8,38.5),
         linearGradient(c("#CBDCE3","#FDFEFE"),x1=.5,y1=1,x2=.5,y2=0))
    draw_graph(overview,ox,17.9,1.34,mini=TRUE)
    seg(c(from,to),2.1,c(from,to),35.4,"#668797",.51)
    axisrow <- function(fx,y,lo,hi,ticks,lab) {
      x <- fx(ticks*1e6)
      seg(fx(lo*1e6),y,fx(hi*1e6),y)
      seg(x,y,x,y+1.14);txt(x,y+3.48,lab)
    }
    axisrow(ox,35.4,24,59.1,seq(25,55,5),seq(25,55,5))
    txt(41,42.65,"Chr. 6 position (Mb)")
    draw_graph(loc,zx,65.2,2.05)
    draw_graph(loc,zx,103.9,2.05,obs=TRUE)
    axisrow(zx,82,45,47.5,seq(45,47.5,.5),sprintf("%.1f",seq(45,47.5,.5)))
    axisrow(zx,120.5,45,47.5,seq(45,47.5,.5),sprintf("%.1f",seq(45,47.5,.5)))
    txt(78,128.25,"Chr. 6 position (Mb)")
    cn <- ifelse(is.na(loc$observed_path),0,ifelse(loc$observed_path=="H3x2",2,1))
    dif <- loc[cn!=loc$copy,]; stopifnot(setequal(dif$node_id,c(3795,3914,3917)))
    dx <- zx((dif$start_bp+dif$end_bp)/2);dy <- 65.2-2.05*dif$lane
    sign <- c(1,1,-1); sg <- c(-1,1,-1)
    put(segmentsGrob(X(dx+sign*5.2),Y(dy+sg*3.8),X(dx+sign*.35),Y(dy+sg*.36),
        arrow=arrow(length=unit(1.57,"mm"),angle=22,type="closed"),
        gp=gpar(col=ink,fill=ink,lwd=.82)))
    key <- function(ym,nm,lab,cl) {
      txt(156,ym+c(0,3.10),nm,pt=key_pt,adj=0)
      yy <- ym+7.75+4.55*(0:2)
      box(156,yy-1.21,2.68,2.42,cl,"#344753",.28)
      txt(160.5,yy,lab,key_pt,0)
    }
    key(56.6,c("Predicted","copy number"),1:3,counts)
    key(95.4,c("Observed","haplotypes"),c("H1","H2","H3 (×2)"),unname(real))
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
