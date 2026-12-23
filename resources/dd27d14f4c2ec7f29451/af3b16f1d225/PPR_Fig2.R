# Feng et al. | Nature Communications 2026 | Fig. 2 | 10.1038/s41467-026-77164-1
# https://www.nature.com/articles/s41467-026-77164-1/figures/2
# https://github.com/fionaliii/PPR-siRNA/blob/3a926bb9f519d062710ff8ade95c49e610264a66/Figure%202.ipynb
# https://github.com/fionaliii/PPR-siRNA/blob/3a926bb9f519d062710ff8ade95c49e610264a66/lib/nucl_similarity_matrix.txt
# https://github.com/fionaliii/PPR-siRNA/blob/3a926bb9f519d062710ff8ade95c49e610264a66/lib/ppr_gene_group.txt
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-026-77164-1/MediaObjects/41467_2026_77164_MOESM15_ESM.xlsx
# Apply the notebook rounding, verify the empty diagonal only and restore self identity to 100. Match all 95 IDs to annotations and retain full names in the CSV.
# Use author pheatmap complete-linkage order and row and column trees. Transfer three aligned strips per axis, four diagonal boxes, Col-0 labels and a manual legend to a square ggplot2 tile body.
# The S1-S4 boundaries are visual annotations of G1, not independent estimates. Integer similarity is used without z scoring.
# Requires Arial, ggplot2, grid, ragg, systemfonts, pheatmap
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
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
  line <- function(x,y,col=ink,lwd=.65) put(linesGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))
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

stem <- "PPR_Fig2"
w <- 210
h <- 228
axis_pt <- 6.5
key_pt <- 6.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(21,1,6),y=c(22,3,212),w=c(169.1,208,190),h=c(169.1,207,14))

make_plot <- function(folder) {
  a <- read_input(folder,"annotations.csv")
  d <- read_input(folder,"similarity.csv")
  stopifnot(nrow(a)==95,!anyDuplicated(a$ID),!anyDuplicated(a$short),!anyDuplicated(d$ID),
            nrow(d)==95,setequal(d$ID,a$ID),setequal(names(d)[-1],a$short))
  a <- a[order(a$original_index),]
  M <- as.matrix(d[match(a$ID,d$ID),a$short])
  rownames(M) <- colnames(M)
  stopifnot(all(is.finite(M)),isSymmetric(M),all(diag(M)==100),min(M)>=40,max(M)<=100)
  # The same complete linkage as the authors' pheatmap, retaining ties in original input order.
  p <- pheatmap::pheatmap(M,cluster_rows=TRUE,cluster_cols=TRUE,silent=TRUE)
  o <- p$tree_col$order
  stopifnot(identical(o,p$tree_row$order),all(a$plot_index[o]==1:95))
  a <- a[o,]; M <- M[o,o]
  step <- 1.78; size <- 95*step; x <- 21; y <- 22
  cen <- (1:95-.5)*step
  tab <- expand.grid(x=x+cen,y=h-y-cen)
  # expand.grid varies x first. Each matrix row is one complete horizontal line.
  tab$similarity <- as.vector(t(M))
  cols <- c("#F4F7EE","#D9EDDC","#A2DBCD","#5BB9B5","#228DA0","#1E6586","#174468")
  tile <- ggplot(tab,aes(x=x,y=y)) +
    geom_tile(aes(fill=similarity),width=step,height=step,colour="#FFFFFF38",linewidth=.036) +
    scale_fill_gradientn(colours=cols,limits=c(40,100),guide="none")
  gpcol <- c(G1="#A691C7",G2="#F0B340",G3="#D66E55")
  clcol <- c(hotspot="#26364F",other="#C9D1DA")
  acc <- setNames(c("#276093","#E86443","#119E89","#B78745","#8253A1","#77B8D6","#D377A7","#829C44"),
                  c("An-1","Col-0","Ct-1","Cvi-1","Eri-1","Kyo-1","Ler-0","Sha"))
  with(page(), {
    # Use tree merge heights, never a schematic equal-height layout.
    tree <- function(tr,left=FALSE) {
      height <- 10*tr$height/max(tr$height)
      mid <- numeric(nrow(tr$merge)); tips <- cen[order(tr$order)]
      for(i in seq_along(height)) {
        q <- tr$merge[i,]; px <- ifelse(q<0,tips[abs(q)],mid[abs(q)])
        py <- ifelse(q<0,0,height[abs(q)])
        mid[i] <- mean(px)
        a1 <- c(px[1],px[1],px[2],px[2])
        a2 <- c(py[1],height[i],height[i],py[2])
        if(left) line(x-8.5-a2,y+a1,"#344953",.54) else line(x+a1,y-8.5-a2,"#344953",.54)
      }
    }
    tree(p$tree_col);tree(p$tree_row,TRUE)
    bands <- list(acc[a$Accession],clcol[a$Class],gpcol[a$Group])
    for(j in seq_along(bands)){
      t0 <- 2.55*j
      box(x+cen-step/2,y-t0,step+.01,2.2,bands[[j]])
      box(x-t0,y+cen-step/2,2.2,step+.01,bands[[j]])
      txt(x+size+1,y-t0+1.1,c("Accession","Class","Group")[j],6.1,0)
    }
    for(j in 1:3) {
      i <- which(a$Group==names(gpcol)[j])
      txt(x+mean(cen[i]),y-6.55,names(gpcol)[j],6.25,bold=TRUE)
      txt(x-6.55,y+mean(cen[i]),names(gpcol)[j],6.25,angle=90,bold=TRUE)
    }
    txt(x+size+1,y+cen,a$short,6,0)
    txt(x+cen,y+size+1,a$short,6,0,angle=-90)
    # Nested group bounds read from the source heatmap. Col-0 names are annotation, not measurements.
    ends <- c(0,7,52,59,75)
    for(j in 1:4) {
      q <- ends[j]*step; span <- diff(ends)[j]*step
      box(x+q,y+q,span,span,NA,"#152E42",.85)
      txt(x+q+span/2,y+q+span/2,paste0("S",j),7.5,col="white",bold=TRUE)
    }
    u <- which(a$Accession=="Col-0")
    lab <- paste0("AT",sub(".*-","",a$short[u]))
    yy <- cen[u]
    for(j in 2:length(yy))yy[j] <- max(yy[j],yy[j-1]+2.85)
    xx <- ifelse(u<=75,76.0,63.5)*step
    txt(x+xx,y+yy,lab,6.2,0)
    # One small shared annotation key.
    txt(7,214,"Similarity (%)",6.4,0)
    band(7,217,43,2.8,rev(cols))
    txt(seq(7,50,length.out=7),222,seq(100,40,-10),6)
    key <- function(xp,label,pal,nms=names(pal)) {
      txt(xp,214,label,6.4,0)
      v <- seq_along(nms)-1
      qx <- xp+floor(v/2)*17; qy <- 216.6+v%%2*4.6
      box(qx,qy,3,3,unname(pal),ink,.28)
      txt(qx+4.25,qy+1.5,nms,6.25,0)
    }
    key(63,"Class",clcol,c("Hotspot","Other"))
    key(91,"Group",gpcol)
    key(131,"Accession",acc)
    plot(tile)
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
