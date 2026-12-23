# Liu et al. | Nature Methods 2026 | Fig. 4c | 10.1038/s41592-026-03174-y
# https://www.nature.com/articles/s41592-026-03174-y/figures/4
# https://github.com/wwei-lab/Fullscope/blob/c062f1f0768eb6f0c9f08bd8a056d73e9de4d6e4/analysis_script/Figure_replicate_revise.ipynb
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41592-026-03174-y/MediaObjects/41592_2026_3174_MOESM13_ESM.xlsx
# Source Data Fig.4c supplies 388 rows for the six printed genes. Use the sheet as authoritative for slices, size input and sig. The revision notebook supplies a related scatterpie design, not a final figure renderer.
# Adapt the author two-sector scatterpie convention to the published one-row layout. Encode source column 1 clockwise from noon, use radius proportional to 0.2 plus layerrate with a uniform clearance factor, and outline only the 17 source Y flags.
# Exclude ARPP19, keep IDH3B. No imputed pies. Some printed cell positions differ from the worksheet. Keep the full printed axis including blank MG and PV_CHC rows. The size transform is a fitted visual approximation.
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

stem <- "Liu_Fig4c"
w <- 182
h <- 114
axis_pt <- 7.8
key_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(21,1,45),y=c(17,1,105),w=c(159,180,94),h=c(86,104,8))

make_plot <- function(folder) {
  a <- read_input(folder,"isoform_usage.csv")
  genes <- c("CD47","NTRK2","TPM3","DDRGK1","IDH3B","DBNDD2")
  rows <- c("Total","MG","OPC","OLG","ASC","SST","PVALB","PV_CHC","VIP",
            "VIP_RELN","RELN","LAMP5","L6","L5/6","L4/5/6","L4/5","L4","L3/4/5",
            "L3/4","L2/3/4","L2/3","L2")
  stopifnot(!anyNA(a),!anyDuplicated(a[c("gene_id","layer","subclass")]),
            all(a$gene_id==genes[a$panel]), all(a$subclass==rows[a$display_row]),
            all(a$layerid%in%1:6),all(a$layer==paste0("l",a$layerid)),
            all(a$isoform_1>=0 & a$isoform_2>=0),all(a$layerrate>=0 & a$layerrate<=1),
            all(abs(a$isoform_1+a$isoform_2-1)<1e-9),
            all(a$sig%in%c("Y","N")),all((a$sig=="Y")==(a$alpha>0)))
  a <- a[order(a$panel,a$display_row,a$layerid),]
  # Retain all row positions in the published panel, including empty levels.
  displayed <- ifelse(grepl("^L[0-9]",rows),paste0(rows,"_GLU"),rows)
  lead <- 20.8; stride <- 26.63; span <- 24.75
  start <- lead+stride*(0:5); top <- 17.9; pitch <- 3.78
  bottom <- top+pitch*length(rows)
  cy <- top+pitch*(seq_along(rows)-.5)
  cx <- function(j,l) start[j]+span/2+pitch*(l-3.5)
  cx0 <- cx(a$panel,a$layerid); cy0 <- cy[a$display_row]
  # The notebook example uses a fixed radius. The publication varies size.
  # Approximate it from the source layerrate, shrinking uniformly for clearance.
  r0 <- (.2+a$layerrate)*pitch
  distances <- as.matrix(dist(cbind(cx0,cy0))); diag(distances) <- Inf
  r <- r0*min(.77,min((distances-.22)/outer(r0,r0,"+")))
  stopifnot(min(distances-outer(r,r,"+"))>=.219, min(r)>0)
  colors <- c("#008280","#E18727"); grid_col <- "#DFE6E9"; rim <- "#151719"
  with(page(),{
    for(j in seq_along(genes)) {
      x <- start[j]; xx <- cx(j,1:6)
      box(x,2.15,span,7.4,"#F3F7F8","#50636E",.46)
      txt(x+span/2,5.85,genes[j],italic=TRUE)
      txt(xx+.22,13.35,paste0("L",1:6),col="#405461",angle=45)
      seg(xx,top-1.15,xx,top,ink,.48)
      seg(xx,top,xx,bottom,grid_col,1.02)
      seg(x,cy,x+span,cy,grid_col,1.02)
      box(x,top,span,bottom-top,NA,"#52656B",.48)
    }
    seg(lead-1.3,cy,lead,cy,"#667880",.45)
    txt(lead-1.85,cy[1],displayed[1],adj=1,bold=TRUE,col="#A7531D")
    txt(lead-1.85,cy[-1],displayed[-1],adj=1)
    # Plot clockwise from 12 o'clock. Sector areas use supplied fractions only.
    # Filled base discs avoid a hairline at the seam in vector PDF viewers.
    dot(cx0,cy0,r,colors[2])
    for(k in seq_len(nrow(a))) {
      f <- a$isoform_1[k]
      if(f==0) next
      theta <- seq(0,2*pi*f,length.out=max(6L,ceiling(100*f)+1L))
      poly(cx0[k]+r[k]*c(0,sin(theta)),cy0[k]-r[k]*c(0,cos(theta)),colors[1])
    }
    mark <- a$sig=="Y"
    dot(cx0[mark],cy0[mark],r[mark],NA,rim,.65)
    leg <- c(63.6,89.1,114.6)
    dot(leg,107.8,1.13,c(colors,"white"),c("#395E60","#956126",rim),c(.32,.32,.65))
    txt(leg+2.35,107.8,c("Isoform 1","Isoform 2","|δu| > 0.1"),key_pt,adj=0)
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
