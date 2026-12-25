# Williams et al. | Nature Communications 2022 | 2a | 10.1038/s41467-022-32929-2
# https://www.nature.com/articles/s41467-022-32929-2/figures/2
# https://github.com/djw533/Serratia_genus_paper/blob/4e672b921f22f189db49d46d547d082b2efab383/figure_scripts/figure_2/plot_fig_2.R
# https://doi.org/10.6084/m9.figshare.18051824
# Read author tree, ANI, fastBAPS, gene_presence_absence.Rtab and Twilight with original R clauses. Right ladderized midpoint tree, all 31701352 cells, 3159303 positive.
# Execute author R import, rooting and class definitions. Replace retired micro.gen.extra labels with rank-ordered leaders. Draw one dense native raster and the vector tree from the original tip coordinates.
# Descriptive gene presence only. Dense raster overview, no claim of individual pixel legibility. Tree and matrix share strain order. No new clustering.
# Requires Arial, ggplot2, grid, ragg, systemfonts, ComplexHeatmap, data.table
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

stem <- "Williams_Fig2a"
w <- 182
h <- 118
axis_pt <- 7.45
key_pt <- 6.55
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(2,1,4),y=c(6,1,99),w=c(178,180,174),h=c(82,116,18))

# Quartz PDF paints raster scanlines bottom-up. Reverse the scanlines only
# in the PDF copy on macOS. Leave the tree, input and ragg PNG untouched.
export_plot_pdf <- export_pdf
export_pdf <- function(p, path) {
  if (capabilities("aqua")) {
    layer <- p$layers[[1]]$geom_params$grob
    for (i in seq_along(layer$children)) {
      r <- layer$children[[i]]$raster
      if (!inherits(r,"nativeRaster")) next
      buf <- matrix(as.integer(r), nrow=ncol(r))
      layer$children[[i]]$raster <- structure(
        as.integer(buf[,rev(seq_len(nrow(r))),drop=FALSE]),dim=dim(r),class="nativeRaster")
    }
    p$layers[[1]]$geom_params$grob <- layer
  }
  export_plot_pdf(p,path)
}

make_plot <- function(folder) {
  # ComplexHeatmap can request device metrics during preparation.
  if (dev.cur()==1L) {
    grDevices::pdf(NULL)
    on.exit(dev.off(),add=TRUE)
  }
  a <- read_input(folder,"strains.csv")
  tree <- read_input(folder,"tree.csv")
  data <- data.table::fread(file.path(folder,"presence.csv"),check.names=FALSE,nThread=2)
  ids <- names(data)[-(1:2)]
  stopifnot(nrow(data)==47743, !anyDuplicated(data$gene),length(ids)==664,
            !anyDuplicated(ids), !anyDuplicated(a$strain),setequal(ids,a$strain),
            !anyDuplicated(tree$node),setequal(tree$node[tree$isTip],a$tip))
  a <- a[order(tree$y[match(a$tip,tree$node)]),]
  # Keep Twilight classes contiguous and preserve author gene order within each class.
  classes <- c("Collection core","Multi-lineage core","Lineage specific core",
     "Multi-lineage intermediate","Lineage specific intermediate","Multi-lineage rare",
     "Lineage specific rare","Core and intermediate","Core and rare",
     "Core, intermediate and rare","Intermediate and rare")
  stopifnot(setequal(classes,data$gene_class))
  gi <- match(data$gene_class,classes)
  counts <- tabulate(gi,11L); o <- order(gi,method="radix")
  lin <- rle(a$lineage);stopifnot(length(lin$values)==23L,!anyDuplicated(lin$values))
  classes_col <- c("#243E65","#427DA4","#83BDD0","#B35A28","#E59441","#D65C56",
                   "#EBA393","#096F70","#19A491","#75C5AF","#BCDED4")
  ani_col <- c("#718592","#008280","#C04767","#417DA4","#9471A7","#E18727",
               "#4A9A71","#9A7F58","#A96F78","#5B6BAC","#AE6151","#709D6B","#417481")
  top <- 7.55; height <- 78.7; left <- 53.1; right <- 179; bottom <- top+height
  nr <- nrow(a); nc <- nrow(data); scale_x <- (right-left)/nc
  xp <- function(k) left+k*scale_x
  yp <- function(i) top+(i-.5)*height/nr
  tx <- function(dist) 2.75+dist*(38.8/max(tree$x))
  # A full raster per class keeps every call in the PDF while avoiding a long-format
  # expansion to 31.7 million ggplot rows. The dense image is not a resampled table.
  pix <- function(cl) as.integer(c(1,256,65536)%*%col2rgb(cl)-16777216)
  rowband <- rep(seq_along(lin$values)%%2+1L,lin$lengths)
  blanks <- c(pix("#FAFBFC"),pix("#EAF1F4"))[rowband]
  dense <- function(index,k) {
    m <- t(as.matrix(data[index,a$strain,with=FALSE]))
    stopifnot(!anyNA(m), all(m==1L|m==0L))
    ht <- ComplexHeatmap::Heatmap(m,name="PAV",cluster_rows=FALSE,cluster_columns=FALSE,
       show_row_names=FALSE,show_column_names=FALSE,show_heatmap_legend=FALSE,
       col=c("0"="#FFFFFF","1"="#244C66"),use_raster=TRUE,raster_by_magick=FALSE)
    ht <- ComplexHeatmap::prepare(ht)
    ii <- ComplexHeatmap::row_order(ht); jj <- ComplexHeatmap::column_order(ht)
    stopifnot(identical(ii,seq_len(nr)),identical(jj,seq_along(index)))
    im <- matrix(blanks,nr,length(jj)); im[m==1L] <- pix("#244C66")
    # nativeRaster storage is row-major even though an R matrix is column-major.
    im <- structure(as.integer(t(im)),dim=dim(im),class="nativeRaster")
    im
  }
  with(page(),{
    end <- cumsum(counts);start <- end-counts
    for(k in seq_along(classes)) {
      im <- dense(o[seq.int(start[k]+1,end[k])],k)
      vp <- viewport(x=X(xp(start[k])),y=Y(top),width=X(scale_x*counts[k]),height=unit(height/h,'npc'),
                     just=c('left','top'), name=paste0("pav-body-",k))
      put(rasterGrob(im,width=unit(1,"npc"),height=unit(1,"npc"),vp=vp,interpolate=TRUE,name=paste0("calls-",k)))
    }
    # All tip centres are exactly one half-row from their two boundaries.
    ix <- match(tree$parent,tree$node);tt <- tree[tree$isTip,];tt <- tt[match(a$tip,tt$node),]
    stopifnot(!anyNA(ix),all(tt$y==seq_len(nr)),all(tree$x>=tree$x[ix]-1e-7))
    colors <- c("#263A4B",ani_col)[1+tree$ani95]
    seg(tx(tt$x),yp(tt$y),42.1,yp(tt$y),ifelse(rowband==1,"#E6ECEF","#D9E4E9"),.24)
    seg(tx(tree$x[ix]),yp(tree$y[ix]),tx(tree$x[ix]),yp(tree$y),colors,.42)
    seg(tx(tree$x[ix]),yp(tree$y),tx(tree$x),yp(tree$y),colors,.42)
    # Place ordered labels by the least-squares monotone solution subject to a minimum separation.
    edge <- cumsum(lin$lengths); delta <- lin$lengths*height/nr
    mid <- top+height*edge/nr-delta/2
    gap <- 2.34; shift <- (seq_along(mid)-1)*gap
    label_y <- pmax(top+.53,pmin(bottom-.53-max(shift),isoreg(mid-shift)$yf))+shift
    colstrip <- ani_col[a$ani95]
    box(42.25,top+(seq_len(nr)-1)*height/nr,1.18,height/nr+.01,colstrip)
    seg(42.25,top+height*head(edge,-1)/nr,43.43,top+height*head(edge,-1)/nr,"#FFFFFF",.28)
    seg(43.84,mid,48.46,label_y,"#788690",.34)
    txt(49.1,label_y,lin$values,key_pt,0)
    txt(22,3.95,"Tree");txt(47.6,3.95,"Lineage",key_pt)
    txt((left+right)/2,3.95,"Gene presence / absence")
    seg(tx(0),bottom-1,tx(.1),bottom-1,ink,.68)
    txt(mean(tx(c(0,.1))),bottom-3.23,"0.1",key_pt)
    box(xp(start),bottom+.65,counts*scale_x,2.45,classes_col,"#FFFFFF",.2)
    txt(left-1.7,bottom+1.875,"Gene class",axis_pt,1)
    axis <- c(0,1:4*10000,47743)
    seg(left,bottom+4.2,right,bottom+4.2); seg(xp(axis),bottom+4.2,xp(axis),bottom+5.25)
    txt(xp(axis[-6]),bottom+7.54,format(axis[-6],trim=TRUE,big.mark=","),key_pt)
    txt(right,bottom+7.54,"47,743",key_pt,1)
    txt((left+right)/2,bottom+11.5,"Gene groups")
    box(c(3.1,21.4),91.8,2.55,2.55,c("#244C66","#F7FAFB"),"#506771",.35)
    txt(c(6.96,25.25),93.09,c("Present","Absent"),key_pt,0)
    # Class names run in the same order as the eleven stripes.
    keys <- gsub("Lineage specific","Lineage-specific",classes)
    keys[8:11] <- c("Core + intermediate","Core + rare","Core + intermediate + rare","Intermediate + rare")
    xk <- rep(c(3.1,44.6,92,135.5),c(3,2,2,4))
    yk <- 102.4+3.83*c(0:2,0:1,0:1,0:3)
    box(xk,yk-1.17,2.34,2.34,classes_col,"#374E55",.26)
    txt(xk+3.9,yk,keys,key_pt,0)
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
