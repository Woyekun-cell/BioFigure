# Hasenbein et al. | Nature Communications 2024 | Fig. 5b | 10.1038/s41467-024-54673-5
# https://www.nature.com/articles/s41467-024-54673-5/figures/5
# https://github.com/AndergassenLab/DissectX/blob/374ca3a26d2b02ccf8e18aa694b18b68128ee2ed/figure_05/05_03_venn_diagram_org.R#L51
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-024-54673-5/MediaObjects/41467_2024_54673_MOESM6_ESM.xlsx
# https://github.com/AndergassenLab/DissectX/blob/374ca3a26d2b02ccf8e18aa694b18b68128ee2ed/figure_05/05_04_LFC_heatmap_sorted.R#L120
# Source Data Figure 5a,b TKO and Figure 5b agree on all 888 membership cells. Preserve 148 gene IDs and 26 exact combinations. The five groups contain 93, 29, 13, 8 and 5 genes.
# Run ordered intersections from 05_03 and signed order from 05_04. Reverse the transposed gene index as in the published panel. Use TKO flags for all tissues instead of the script loop with a fixed spleen. Omit the mouse illustration.
# Author thresholds FDR <= 0.01 and absolute log2FC >= 1. Use tissue membership for color. Preserve unmodified effects in the CSV, cap the scale at +/-2, separate missing effects from non-DE entries. No new test.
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
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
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

stem <- "Hasenbein_Fig5b"
w <- 182
h <- 100
axis_pt <- 8.1
key_pt <- 6.8
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(17,1,65),y=c(1,1,2),w=c(161,180,58),h=c(98,98,13))

make_plot <- function(folder) {
  a <- read_input(folder,"tissue_effects.csv")
  stopifnot(!anyDuplicated(a$gene), !anyDuplicated(a$ensembl_id),
            identical(sort(a$heat_order),seq_len(nrow(a))))
  a <- a[order(a$heat_order),]
  id <- c("Spleen","Kidney","Lung","Heart","Liver","Brain")
  mask <- as.matrix(a[id])
  eff <- as.matrix(a[paste0(id,"_log2FC_shrunk")])
  adjp <- as.matrix(a[paste0(id,"_padj")])
  stopifnot(all((!is.na(eff)&!is.na(adjp)&abs(eff)>=1&adjp<=.01)==mask),
            all(rowSums(mask)==a$degree),!is.unsorted(a$degree))
  groups <- 2:6
  k <- a$intersection
  n <- max(k); counts <- tabulate(k,n)
  mt <- mask[match(seq_len(n),k),,drop=FALSE]; deg <- rowSums(mt)
  stopifnot(all(counts>0),!anyDuplicated(mt),all(mt[k,]==mask),
            !is.unsorted(deg),setequal(groups,deg))
  # Use the authors' worksheet for the displayed membership calls. Do not
  # paint a non-hit as a measured zero. Original, uncapped values stay in CSV.
  stops <- c("#3C5488","#84A5C4","#FFFFFF","#F19D70","#BC3C29")
  scale <- colorRampPalette(stops)(401)
  fill <- matrix("#FFFFFF",nrow(mask),6)
  fill[is.na(eff)] <- "#CBD4D9"
  fill[mask==1] <- scale[201+round(100*pmax(-2,pmin(2,eff[mask==1])))]
  left <- 17.7; right <- 179; pitch <- (right-left)/n
  x <- left+(seq_len(n)-.5)*pitch
  y0 <- 48.8; ky <- 44.4/max(counts)
  strip <- 76.2; heat_top <- 87.45
  u <- (right-left-4*2.4)/nrow(a)
  hx <- left+(seq_len(nrow(a))-.5)*u+(a$degree-2)*2.4
  tiles <- expand.grid(ix=seq_len(nrow(a)),iy=1:6)
  tiles$xx <- hx[tiles$ix]; tiles$yy <- h-heat_top-(tiles$iy-.5)*u
  tiles$fill <- as.vector(fill)
  heat <- ggplot()+geom_tile(data=tiles,aes(x=xx,y=yy,fill=fill),
           width=u,height=u,colour="#A5AFB7",linewidth=.048)+scale_fill_identity()
  # Locate labels using the gene's actual intersection, not the nearest bar.
  marks <- k[match(c("4933407K13Rik","Firre"),a$gene)]
  stopifnot(!anyNA(marks))
  cc <- ifelse(seq_len(n)%in%marks,"#008280","#24425F")
  with(page(),{
    box(x-.305*pitch,y0-ky*counts,.61*pitch,ky*counts,cc,"#1F3443",.36)
    at <- seq(0,max(counts),by=10)
    seg(left, y0-ky*max(counts),left,y0);seg(left,y0,right,y0)
    seg(left-1,y0-at*ky,left,y0-at*ky)
    txt(left-1.95,y0-at*ky,at,adj=1)
    txt(6.9,y0-ky*max(counts)/2,"DE genes",angle=90)
    txt(28,7,"TKO",adj=0,bold=TRUE)
    txt(x[marks],y0-ky*counts[marks]-1.5,c("Dxz4 (4933407K13Rik)","Firre"),adj=0,angle=90,italic=TRUE)
    # A single compact signed key sits in unused space above short intersections.
    txt(81,6.7,"log2FC",key_pt,adj=1)
    band(83,5.45,24,2.5,stops);box(83,5.45,24,2.5,NA,"#707B85",.32)
    txt(c(83,95,107),10.35,c("−2","0","2"),key_pt)
    box(112,5.45,2.5,2.5,"white","#929FA8",.36)
    box(112,9.4,2.5,2.5,"#CBD4D9","#929FA8",.36)
    txt(116,c(6.7,10.65),c("Not DE","Missing"),key_pt,adj=0)
    ys <- y0+2.5+4.06*(0:5)
    box(left,ys[c(2,4,6)]-2.03,right-left,4.06,"#EFF3F5")
    up_order <- c(6,5,4,2,1,3)
    txt(left-1.4,ys,id[up_order],adj=1)
    for(j in seq_len(n)) {
      yy <- ys[mt[j,up_order]==1]
      seg(x[j],min(yy),x[j],max(yy),cc[j],.82)
      dot(x[j],yy,.835,cc[j],"#172B34",.37)
    }
    # Group by degree before mapping different source and destination widths.
    txt(left-1.35,strip+1.88,"No. of tissues",key_pt,adj=1)
    for(i in groups) {
      v <- range(x[deg==i])+c(-1,1)*.408*pitch
      z <- range(hx[a$degree==i])+c(-1,1)*u/2
      box(v[1],strip,diff(v),3.76,c("#C8D8DF","#A8BBC6","#6688A3","#426780","#24425F")[i-1],"#657784",.4)
      txt(mean(v),strip+1.88,i,col=if(i<=3)ink else "white",bold=TRUE)
      seg(v,strip+3.76,z,heat_top,"#768790",.42)
      box(z[1],heat_top,diff(z),6*u,NA,"#495D68",.48)
    }
    # Fan out the abbreviated row labels without elongating the heat cells.
    yrow <- heat_top+u*(.5+0:5); ya <- mean(yrow)+(-2.5:2.5)*2.95
    txt(9.8,ya,c("Sp","Ki","Lu","He","Li","Br"),key_pt,adj=1)
    seg(10.5,ya,15.5,yrow,"#71818C",.33);seg(15.5,yrow,left-.17,yrow,"#71818C",.33)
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
