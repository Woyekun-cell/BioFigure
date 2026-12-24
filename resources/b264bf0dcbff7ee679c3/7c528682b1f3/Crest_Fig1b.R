# Ingrid M. Saldana-Guerrero et al., Nature Communications 2024, Fig. 1b.
# https://www.nature.com/articles/s41467-024-47945-7/figures/1
# Source code: https://github.com/cancerbits/saldana_montano2024_ncnb/blob/main/Rmd/scrna/03_WT_marker_analysis.Rmd#L396-L418
# Source data: https://ftp.ncbi.nlm.nih.gov/geo/series/GSE221nnn/GSE221853/suppl/GSE221853_ncnb_seurat_wt.h5ad
# Adapt the authors’ ggumap stage branch plus polys2 in 03_WT_marker_analysis.Rmd, lines 396–418. The clusterhull3 loop in scutils.R uses concaveman on the two raw coordinates of each cluster with default concavity 2. Keep the input order and compute each polygon before scaling.
# Input is the published embedding. The cell colours here are adapted.
# Run Rscript --vanilla SCRIPT.R [input_dir] [output_dir].
# Keep this script and its CSVs together. No network or expression matrix is needed.
# Dependencies: ggplot2, ragg, systemfonts, and a locally installed Arial family.
suppressPackageStartupMessages({library(ggplot2); library(grid)})
font <- "Arial"
if(!font %in% systemfonts::system_fonts()$family) stop("Install Arial before rendering.")
stem <- "Crest_Fig1b"
w <- 120
h <- 96
N <- 29857L
group_field <- "WT.clusters"
bounds <- c(-13.66172934,11.79634618,-14.77484056,13.31376723)
view <- c(64.04,516.47,4.19,517.18)   # left, width, top and height of the common embedding
box <- c(9,710,-14,567)    # page window in layout units, same order
# WT.clusters defines the partitions, independent of stage, following clusterhull3.
crest_outlines <- function(data,key) {
  do.call(rbind,lapply(key$cluster,function(g) {
    xy <- as.matrix(data[data$WT.clusters==g,c("UMAP_1","UMAP_2")])
    hull <- concaveman::concaveman(xy,concavity=2)
    data.frame(outline=g,knot=seq_len(nrow(hull)),x=hull[,1],y=hull[,2])
  }))
}
read_table <- function(folder,suffix="") {
  read.csv(file.path(folder,paste0(stem,suffix,".csv")),check.names=FALSE,
           stringsAsFactors=FALSE,fileEncoding="UTF-8",colClasses="character")
}
numeric_fields <- function(x,cols) {
  for(k in cols) {
    x[[k]] <- as.numeric(x[[k]])
    stopifnot(all(is.finite(x[[k]])))
  }
  x
}
read_panel <- function(folder) {
  d <- numeric_fields(read_table(folder), c("UMAP_1","UMAP_2","source_row"))
  d <- d[order(d$source_row),]
  key <- numeric_fields(read_table(folder,"_labels"),c("x","y","n"))
  stopifnot(nrow(d)==N,all(d$source_row==seq_len(N)),!anyDuplicated(key[[1]]))
  idx <- match(d[[group_field]],key[[1]])
  stopifnot(!anyNA(idx),all(tabulate(idx,nrow(key))==key$n))
  # One common map for all cells. No jitter, cluster-wise recentering or refitting.
  limits <- c(range(d$UMAP_1),range(d$UMAP_2))
  if(max(abs(limits - bounds))>1e-5)
    stop("The coordinate window has changed. Rebuild the guides and reset the label anchors.")
  d$x <- project_x(d$UMAP_1)
  d$y <- project_y(d$UMAP_2)
  list(data=d,key=key,idx=idx)
}
project_x <- function(x) view[1]+view[2]*(x-bounds[1])/(bounds[2]-bounds[1])
project_y <- function(y) view[3]+view[4]*(bounds[4]-y)/(bounds[4]-bounds[3])
read_guides <- function(folder,suffix) {
  g <- numeric_fields(read_table(folder,suffix),c("knot","x","y"))
  stopifnot(!anyDuplicated(g[c("outline","knot")]))
  g[order(g$outline,g$knot),]
}
# A white keyline underneath one editable text object. No opaque label box.
letter_edge <- function(s,x,y,pt,bold,just,stroke) {
  face <- systemfonts::match_fonts(font,weight=if(bold)"bold" else "normal")
  sh <- systemfonts::shape_string(s,path=face$path,index=face$index,size=pt,res=7200)
  path <- systemfonts::glyph_outline(sh$shape$index,face$path,face$index,size=pt*10,tolerance=.23)
  g <- path$glyph
  dx <- path$x/10 + sh$shape$x_offset[g] - just*sh$metrics$width/100
  dy <- path$y/10 - pt*.358
  pathGrob(x+unit(dx,"bigpts"),y+unit(dy,"bigpts"),
    id=as.integer(interaction(g,path$contour,drop=TRUE)),rule="winding",
    gp=gpar(fill="white",col="white",lwd=stroke,linejoin="round"))
}
make_plot <- function(folder) {
  p <- read_panel(folder)
  d <- p$data; key <- p$key
  layers <- list()
  add <- function(g) {layers[[length(layers)+1L]] <<- g; invisible(NULL)}
  X <- function(x) unit((x-box[1])/box[2],"npc")
  Y <- function(y) unit(1-(y-box[3])/box[4],"npc")
  dots <- function(x,y,col,r) add(circleGrob(X(x),Y(y),r=unit(r,"mm"),gp=gpar(col=NA,fill=col)))
  label <- function(x,y,s,pt=8,ink="#172431",bold=FALSE,edge=FALSE,just=.5,rot=0,stroke=1.45) {
    if(edge) add(letter_edge(s,X(x),Y(y),pt,bold,just,stroke))
    add(textGrob(s,X(x),Y(y),hjust=just,vjust=.5,rot=rot,
                 gp=gpar(fontfamily=font,fontsize=pt,col=ink,fontface=if(bold)"bold" else "plain")))
  }
  axes <- function(x,y,len,off) {
    add(segmentsGrob(X(c(x,x)),Y(c(y,y)),X(c(x+len,x)),Y(c(y,y-len)),
        arrow=arrow(length=unit(1.25,"mm"),angle=21,type="closed"),
        gp=gpar(col="#182734",fill="#182734",lwd=.97,lineend="square")))
    label(x+len*.52,y+off,"UMAP1")
    label(x-off,y-len*.52,"UMAP2",rot=90)
  }
  # Keep crossing hairlines in the same paint order even after a CSV sort.
  key <- key[order(as.integer(sub("^C","",key$cluster))),]
  days <- numeric_fields(read_table(folder,"_days"),c("day","n"))
  days <- days[order(days$day),]
  stage <- match(d$stage,days$stage)
  stopifnot(nrow(key)==14L,!anyNA(stage),nrow(days)==9L,
            all(sub("_.*","",d$dayds)==d$stage),all(days$stage==paste0("D",days$day)),
            all(tabulate(stage,9)==days$n))
  guides <- read_guides(folder,"_outlines")
  # Optional: regenerate the original hull method from coordinates (requires concaveman).
  if(Sys.getenv("REBUILD_GUIDES")=="1") guides <- crest_outlines(d,key)
  stopifnot(setequal(guides$outline,key$cluster))
  # Use the same precision for recalculated and CSV-roundtripped vertices.
  guides$x <- round(guides$x,7); guides$y <- round(guides$y,7)
  dots(d$x,d$y,paste0(days$colour[stage],"DB"),.132)
  for(g in key$cluster) {
    v <- guides[guides$outline==g,]
    add(polygonGrob(X(project_x(v$x)),Y(project_y(v$y)),
        gp=gpar(col="#222631",fill=NA,lwd=.64,linejoin="round",lineend="round")))
  }
  for(j in seq_len(nrow(key))) label(key$x[j],key$y[j],key$cluster[j],8,edge=TRUE)
  label(33,22,"29,857 cells",8,just=0)
  axes(77,514,85,17)
  yy <- 267+21*(-4:4)
  label(618,267,"Harvest day",7,rot=90)
  dots(648,yy,days$colour,1.17)
  for(j in 1:9) label(665,yy[j],as.character(days$day[j]),7,just=0)
  ggplot() + annotation_custom(gTree(children=do.call(gList,layers)),xmin=0,xmax=1,ymin=0,ymax=1) +
    coord_cartesian(xlim=0:1,ylim=0:1,expand=FALSE) +
    theme_void(base_family=font) +
    theme(plot.margin=unit(rep(0,4),"mm"),plot.background=element_rect(fill="white",colour=NA))
}

export_pdf <- function(p,path) {
  if (capabilities("aqua")) {
    quartz(type="pdf",file=path,width=w/25.4,height=h/25.4,family=font,bg="white")
  } else {
    cairo_pdf(filename=path,width=w/25.4,height=h/25.4,family=font,bg="white")
  }
  on.exit(dev.off())
  print(p)
}
if (sys.nframe()==0L) {
  args <- commandArgs(TRUE)
  script <- sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE)[1])
  folder <- if(length(args)) args[1] else dirname(normalizePath(script))
  output <- if(length(args)>1) args[2] else folder
  if(!dir.exists(output)) dir.create(output,recursive=TRUE)
  p <- make_plot(folder)
  ragg::agg_png(file.path(output,paste0(stem,".png")),width=w,height=h,units="mm",res=600,background="white")
  print(p)
  invisible(dev.off())
  export_pdf(p,file.path(output,paste0(stem,".pdf")))
}
