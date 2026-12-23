# Dauban et al. | Nature Structural & Molecular Biology 2025 | Fig. 7f | 10.1038/s41594-025-01655-w
# https://www.nature.com/articles/s41594-025-01655-w/figures/7
# https://github.com/lisedauban/LAD_scrambling/blob/1c63dd942e5359e14d04f5fa410a0831d234c36b/Figures/Figures_7_ED10_RNA-seq.Rmd#L1537-L1642
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41594-025-01655-w/MediaObjects/41594_2025_1655_MOESM6_ESM.xlsx
# Figure7F has 78 rows for 38 gene pairs and two loxP dividers. Read the published log2, sig and notegh fields. As in the author overlay, the second allele is visible on the top expression strip.
# Reuse the author ggplot2 shared gene axis and three geom_tile layers. Read the inversion-adjusted start without reversing twice. Preserve log2 fold changes, dashed reference levels and the two signed source limits.
# Use existing author flags. Crosses mask estimates for low parental counts. The loxP columns are blank. No statistical recomputation or aggregation across alleles.
# Requires Arial, ggplot2, grid, ragg, systemfonts, circlize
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
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(bold)"bold" else "plain",lineheight=.96)))
  }
  band <- function(x,y,dx,dy,cols,n=160) box(x+dx*(0:(n-1))/n,y,dx/n+.02,dy,grDevices::colorRampPalette(cols)(n))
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

stem <- "Alleles_Fig7f"
w <- 136
h <- 116
axis_pt <- 7.6
key_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(14,1,12),y=c(6,1,1),w=c(120,134,121),h=c(83,104,114))

make_plot <- function(folder) {
  x <- read_input(folder,"allele_profiles.csv")
  stopifnot(!anyDuplicated(x[c("gene_name","allele")]), !anyDuplicated(x$source_order),
            all(x$allele %in% c("129S1","CAST")))
  x <- x[order(x$source_order),]
  by_gene <- x[order(x$start),]
  ids <- unique(by_gene$gene_name)
  cut <- grepl("^loxP",ids)
  a <- x[!grepl("^loxP",x$gene_name),]
  stopifnot(sum(cut)==2L,identical(ids[cut],c("loxP1","loxP2")),all(table(a$gene_name,a$allele)==1),
            all(match(x$gene_name,ids)==x$plot_order),all(is.finite(a$log2)),
            all(is.finite(a$Par)),all(a$Par>0),all(a$Par_tot>0),
            all((a$Par_corr<5)==(a$notegh %in% "x")),!anyNA(a$sig))
  # Preserve the supplied classifications. The source's adjusted pvalue column
  # is an uncapped product and may be > 1. It is not displayed as a probability.
  a$masked <- a$notegh %in% "x"
  n <- length(ids); u <- 118/n; x0 <- 15.2
  ctr <- x0+(seq_len(n)-.5)*u
  stopifnot(u>=2.8, all(abs(a$log2[!a$masked])<=6.1),max(a$log2[!a$masked])<2.45)
  # The two expression tiles for each gene in the original code overprint.
  # Keep the final visible source occurrence (129S1). The delta rows agree.
  v <- x[!duplicated(x$gene_name,fromLast=TRUE),]
  v <- v[match(ids,v$gene_name),]
  stopifnot(all(v$allele[!cut]=="129S1"),all(vapply(split(a,a$gene_name),
    function(b) length(unique(b$LB1_diff))==1 && length(unique(b$K9me3_diff))==1,logical(1))))
  exp0 <- log10(v$Par/v$Par_tot*1e6)
  map <- circlize::colorRamp2
  lim <- range(log10(a$Par/a$Par_tot*1e6))
  abundance <- map(seq(lim[1],lim[2],length.out=4),c("#F5F8F9","#A5D7D6","#478BA6","#263D77"))
  lamin <- map(c(-1.2,-.6,0,.6,1.2),c("#3C5488","#88AED1","#F9F9F9","#E99073","#BC3C29"))
  histone <- map(c(-1.5,-.75,0,.75,1.5),c("#95542F","#E8B766","#FAF9F5","#5CBDB1","#006A69"))
  stopifnot(max(abs(v$LB1_diff),na.rm=TRUE)<=1.2, max(abs(v$K9me3_diff),na.rm=TRUE)<=1.5)
  y0 <- 74.3; y1 <- y0+3*u
  tiles <- expand.grid(col=seq_len(n),row=1:3)
  tiles$x <- ctr[tiles$col]; tiles$y <- h-y0-(tiles$row-.5)*u
  tiles$fill <- c(abundance(exp0),lamin(v$LB1_diff),histone(v$K9me3_diff))
  tiles$fill[cut[tiles$col]|is.na(tiles$fill)] <- "white"
  heat <- ggplot()+geom_tile(data=tiles,aes(x=x,y=y,fill=fill),width=u,height=u,
                             colour="white",linewidth=.115)+scale_fill_identity()
  cols <- c("FALSE"="#A8BBC6","TRUE"="#0072B5")
  with(page(),{
    # One shared key, dashed reference lines at log2(FC) = +1 and -1.
    txt(x0,4.5,"i7",axis_pt,0,bold=TRUE)
    box(c(38,67),3.2,2.6,2.6,cols[c(2,1)],"#656565",.35)
    txt(c(42,71),4.55,c("Significant","Other"),key_pt,0)
    txt(88.5,4.55,"×",axis_pt)
    txt(91.6,4.55,"Control below detection",key_pt,0)
    txt(3.5,40.0,"mRNA log2 fold change",axis_pt,angle=90)
    for(j in 1:2) {
      allele <- c("129S1","CAST")[j]
      b <- a[a$allele==allele,]
      top <- c(12.5,45.5)[j]; bottom <- top+26.8
      yy <- function(v) top+(2.45-v)/(2.45+6.35)*(bottom-top)
      box(x0,top-4.6,118,4.6,"#E8EFF3","#636D75",.4)
      txt(x0+59,top-2.22,allele,axis_pt,bold=TRUE)
      seg(x0,yy(c(1,-1)),x0+118,yy(c(1,-1)),"#9FA7AC",.45,"31")
      ticks <- seq(-6,2,by=2)
      seg(x0-1.25,yy(ticks),x0,yy(ticks),ink,.48)
      txt(x0-2.1,yy(ticks),gsub("-","−",as.character(ticks)),axis_pt,1)
      # ggplot2 computes each signed column from the same 0 baseline.
      ydat <- ggplot_build(ggplot(b[!b$masked,],aes(plot_order,log2,fill=sig))+
                geom_col(width=.84)+scale_fill_manual(values=cols))$data[[1]]
      box(ctr[round(ydat$xmin+.42)]-.42*u,yy(ydat$ymax),.84*u,
          yy(ydat$ymin)-yy(ydat$ymax),ydat$fill,"#656A6F",.25)
      seg(x0,yy(0),x0+118,yy(0),"#73828A",.36)
      xm <- ctr[b$plot_order[b$masked]]
      box(xm-.92,yy(0)-.72,1.84,1.44,"white")
      txt(xm,yy(0),"×",axis_pt)
      box(x0,top,118,bottom-top,NA,"#4D5962",.53)
      seg(ctr[cut],top,ctr[cut],bottom,"#273947",.64)
    }
    for(j in 0:2)box(x0,y0+j*u,118,u,NA,"#5D686E",.32)
    seg(ctr[cut],y0,ctr[cut],y1,ink,.57)
    seg(ctr[!cut],y1,ctr[!cut],y1+.8,ink,.35)
    put(textGrob(ids[!cut],X(ctr[!cut]),Y(y1+1.65),rot=90,hjust=1,vjust=.5,
          gp=gpar(fontfamily=font,fontface="italic",fontsize=axis_pt,col=ink)))
    key <- function(cx,label,fn,lim,at) {
      txt(cx,101.5,label,key_pt)
      xx <- cx-12.5
      box(xx+25*(0:149)/150,104.5,25/150+.015,2.8,fn(seq(lim[1],lim[2],length.out=150)))
      box(xx,104.5,25,2.8,NA,"#65737B",.28)
      k <- xx+25*(at-lim[1])/diff(lim)
      seg(k,107.3,k,108.15,ink,.44)
      txt(k,110.45,gsub("-","−",as.character(at)),key_pt)
    }
    key(33.5,"log10(CPM)",abundance,lim,c(-1,1,3))
    key(74.2,"ΔLamin B1",lamin,c(-1.2,1.2),c(-1,0,1))
    key(114.9,"ΔH3K9me3",histone,c(-1.5,1.5),c(-1,0,1))
    plot(heat)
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
