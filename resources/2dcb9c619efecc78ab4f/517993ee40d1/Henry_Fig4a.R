# Henry et al. | Nature Genetics 2026 | Fig. 4a | 10.1038/s41588-026-02876-5
# https://www.nature.com/articles/s41588-026-02876-5/figures/4
# https://github.com/powellgenomicslab/tenk10k-effector-genes/blob/0afaa7f0ed1d70afadcc36e899c86a09ce0f414c/scripts/6-polygenic/scDRS/plot_scdrs_overall.R#L92-L161
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41588-026-02876-5/MediaObjects/41588_2026_2876_MOESM4_ESM.xlsx
# Supplementary Tables 9, 2 and 1 contain 2800 cell-type summaries and the trait and cell keys. Keep PCOS in the result field pheno_label and PMOS in the published panel_label as linked by trait ID pcos.
# Adapt plot_scdrs_overall.R lines 91-161 starting at the published tallies. Divide n by the sum of n_cell_ct for selected types of that trait. Confirm each prop, then order within each family by increasing unrounded total. Preserve the common scale and print the source panel labels.
# The authors select cell types with assoc_mcp < 0.05. Five traits with no selected cell type are retained in the CSV and omitted in the chart. No cell scores or tests were run here.
# Requires Arial, ggplot2, grid, ragg, systemfonts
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
  plot <- function(p=NULL) {
    if(is.null(p)) p <- ggplot()
    p + annotation_custom(gTree(children=do.call(gList,g)),xmin=0,xmax=w,ymin=0,ymax=h) +
      coord_cartesian(xlim=c(0,w),ylim=c(0,h),expand=FALSE,clip="on") +
      theme_void(base_family=font) + theme(plot.margin=unit(rep(0,4),"mm"),
        plot.background=element_rect(fill="white",colour=NA),legend.position="none")
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Henry_Fig4a"
w <- 182
h <- 170
axis_pt <- 6.45
key_pt <- 6.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(8,1,96),y=c(5,1,136),w=c(141,180,84),h=c(155,168,33))

# Supplementary Table 9 gives two different proportions. Use the across-type fraction
# and keep the within-type fraction solely for provenance. All 100 traits are in the CSV.
make_plot <- function(folder) {
  a <- read_input(folder,"trait_cells.csv")
  a <- a[order(a$source_row),]
  key <- unique(a[c("cell_order","cell_label")])
  key <- key[order(key$cell_order),]
  stopifnot(!anyDuplicated(a[c("trait_id","cell_label")]),!anyDuplicated(a$source_row),
            all(table(a$trait_id,a$cell_label)==1),all(key$cell_order==1:28),
            all(a$ct_sig==(a$assoc_mcp<.05)))
  # Adapted from plot_scdrs_overall.R, starting with published counts instead of single cells.
  d <- a[a$ct_sig,]
  denom <- ave(d$n_cell_ct,d$trait_id,FUN=sum)
  stopifnot(all(d$n>=0 & d$n<=d$n_cell_ct),all(abs(d$prop-d$n/denom)<1e-8),
            all(abs(ave(d$prop,d$trait_id,FUN=sum)-d$n_prop)<1e-8))
  rows <- unique(d[c("trait_id","panel_label","pheno_cat","n_prop","percent_label")])
  blocks <- list(c("Blood","Skeletal","Cancer"),
                 c("Immune","Viral infection","Cardiometabolic","Respiratory","Neurologic","Psychiatric","Other"))
  stopifnot(!anyDuplicated(rows$trait_id),setequal(unlist(blocks),rows$pheno_cat),
            all(rows$percent_label==paste0(round(100*rows$n_prop),"%")),max(rows$n_prop)<=.8)
  # The 28 stable swatches follow Table 1. Related cell types share a hue family.
  colors <- c("#314C7B","#506FA9","#338DBA","#78C1D4","#8B98C3","#C3D6EA",
              "#701849","#AD426A","#DD7093","#F1A5B6",
              "#45347E","#7661AB","#9981CC","#CBB9E6",
              "#00695F","#29A497","#89D9C2",
              "#B9720B","#EDA228","#F5D953","#F9E8A4",
              "#BE4836","#EE9068","#42583A","#779343","#78A598","#BED09B","#9B9B9E")
  # Match the descending contributions in the printed panel. Ties retain source order.
  d <- d[order(d$trait_id,-d$prop,d$source_row),]
  d$end <- ave(d$prop,d$trait_id,FUN=cumsum)
  d$start <- d$end-d$prop
  # Both columns use the same physical proportion scale and independent line spacing.
  x0 <- c(8.55,99.4)
  pitch <- c(2.47,2.38)
  gap <- c(5.7,5.16)
  scale <- 63.9
  with(page(),{
    for(j in seq_along(blocks)){
      x <- x0[j]
      cursor <- 5.92
      dy <- pitch[j]
      for(k in seq_along(blocks[[j]])){
        category <- blocks[[j]][k]
        s <- rows[rows$pheno_cat==category,]
        s <- s[order(s$n_prop,s$trait_id),]
        yy <- cursor+(seq_len(nrow(s))-1)*dy
        txt(x-.15,cursor-3.39,category,7.6,adj=0,bold=TRUE)
        sub <- d[d$pheno_cat==category,]
        ym <- yy[match(sub$trait_id,s$trait_id)]
        bh <- .831*dy
        # A single neutral outline keeps narrow contributions at their true widths.
        box(x+scale*sub$start,ym-bh/2,scale*sub$prop,bh,colors[sub$cell_order])
        box(x,yy-bh/2,scale*s$n_prop,bh,NA,"#34434A",.42)
        txt(x-.94,yy,s$percent_label,6.3,adj=1,col="#304654")
        txt(x+scale*s$n_prop+.89,yy,s$panel_label,axis_pt,adj=0)
        cursor <- max(yy)+dy+gap[j]
      }
      y0 <- max(yy)+2.36
      at <- seq(0,.8,.2)
      seg(x,y0,x+scale*.8+1.14,y0,lwd=.75)
      poly(x+scale*.8+c(.70,.70,1.93),y0+c(-.49,.49,0),ink)
      seg(x+scale*at,y0,x+scale*at,y0+.87)
      txt(x+scale*at,y0+2.94,paste0(round(at*100),"%"),6.45)
      txt(x+.40*scale,y0+6.68,"Average proportion of phenotype-enriched cells",7.05)
    }
    xx <- x0[2]+((key$cell_order-1)%/%10)*27.9
    yy <- 137.3+((key$cell_order-1)%%10)*3.23
    box(xx,yy-1.025,2.05,2.05,colors,"#47525C",.36)
    txt(xx+3.18,yy,key$cell_label,key_pt,adj=0)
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
