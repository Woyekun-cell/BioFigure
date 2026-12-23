# Wälchli et al., Nature 2024, Fig. 2a (left), doi:10.1038/s41586-024-07493-y.
# Run Rscript --vanilla Vascular_Fig2a.R [input_folder] [output_folder]
# Keep Vascular_Fig2a.csv with the script. Packages: ggplot2, ragg, systemfonts.
# Public coordinates, cell IDs and EC_clusters are from the UCSC Cell Browser:
# https://cells.ucsc.edu/brain-vasc/facs/all-brain-endothelial/
# Seurat DimPlot grouping and colour semantics adapted from the authors' Rmd:
# https://github.com/Waelchli-lab/Single-cell-atlas-of-the-human-brain-vasculature-accross-development-adulthood-and-disease/blob/6e7faf8f90c4906e9abbfdcb98d6364202d4046e/umap%20and%20compositional%20bargraph%20plotting%20sorted%20endothelial%20cells.Rmd#L22-L23
# Each input row represents one cell. No model fitting, clustering or subsampling.
# Colour keys use exact UCSC cell-state names. Boundary and text guides follow
# the published panel and must be checked again for a different embedding.
suppressPackageStartupMessages({library(ggplot2); library(grid)})
stem <- "Vascular_Fig2a"
w <- 128; h <- 104
font <- "Arial"
if (!font %in% systemfonts::system_fonts()$family) stop("Install Arial before running.")
palette_ec <- c(
  "Large artery" = "#981D3C",
  "Artery" = "#DD3643",
  "Arteriole" = "#CA461E",
  "Capillary" = "#EB4E9C",
  "Angiogenic capillary" = "#9E38C8",
  "Large vein" = "#3047A7",
  "Vein" = "#23B9C0",
  "Venule" = "#68B7EB",
  "EndoMT" = "#42B36B",
  "Stem-to-EC" = "#109978",
  "Proliferating Stem-to-EC" = "#96C948",
  "Mitochondrial" = "#F2AE69",
  "Proliferating EndoMT" = "#C8DA36",
  "Proliferating cell" = "#F4CF33")
counts <- c(5082L, 11175L, 27981L, 83145L, 58377L, 8525L, 13939L, 16939L, 5832L, 3646L, 659L, 5816L, 108L, 2297L)

read_panel <- function(folder) {
  d <- read.csv(file.path(folder,paste0(stem,".csv")), stringsAsFactors=FALSE, check.names=FALSE)
  d <- d[order(d$source_row),]
  e <- match(d$EC_clusters, names(palette_ec))
  stopifnot(nrow(d)==243521L, identical(d$source_row, seq_len(nrow(d))),
            !anyDuplicated(d$cell_id), all(nzchar(d$cell_id)), !anyNA(d$cell_id),
            all(is.finite(d$UMAP_1)), all(is.finite(d$UMAP_2)),
            !anyNA(e), identical(tabulate(e,14L),counts))
  limits <- c(-8.099430,13.156335,-10.341240,6.049250)
  if (any(abs(c(range(d$UMAP_1),range(d$UMAP_2))-limits)>1e-6))
    stop("The label and guide positions must be reviewed for a new embedding.")
  # One display window for the entire atlas. Screen coordinates run from the top left.
  d$x <- 271 + 26*d$UMAP_1
  d$y <- 244 - 29.5*d$UMAP_2
  d
}

make_plot <- function(folder) {
  d <- read_panel(folder)
  layers <- list()
  add <- function(g) {layers[[length(layers)+1L]] <<- g; invisible(NULL)}
  X <- function(x) unit((x+39)/720,"npc")
  Y <- function(y) unit(1-(y-28)/585,"npc")
  ink <- "#18202C"
  dots <- function(x,y,colour,r) {
    add(circleGrob(X(x),Y(y),r=unit(r,"mm"),gp=gpar(col=NA,fill=colour)))
  }
  label <- function(x,y,s,col=ink,pt=7.5,just=.5,angle=0) {
    add(textGrob(s,X(x),Y(y),hjust=just,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface="plain")))
  }
  # Manual dashed guides reflect the article's visual partitions. They never
  # determine the data labels and are not inferred statistical boundaries.
  border <- function(...) {
    v <- matrix(c(...),ncol=2,byrow=TRUE)
    add(xsplineGrob(X(v[,1]),Y(v[,2]),shape=.28,open=TRUE,
       gp=gpar(col="#192131ED",lwd=.72,lty="32",linejoin="round",lineend="butt")))
  }
  lead <- function(group,sx,sy,tx,ty) {
    # Snap the endpoint to a real cell from the indicated population.
    q <- which(d$EC_clusters==group)
    dsq <- (d$x[q]-tx)^2+(d$y[q]-ty)^2
    j <- q[which.min(dsq)]
    if (min(dsq) > 11^2) stop("Check leader position for ",group)
    add(segmentsGrob(X(sx),Y(sy),X(d$x[j]),Y(d$y[j]),
                     gp=gpar(col="#253142",lwd=.78,lineend="round")))
  }
  dots(d$x,d$y,paste0(unname(palette_ec[d$EC_clusters]),"E3"),.151)
  # Upper capillary lobe and the boundaries shared with adjacent populations.
  border(132,175,143,145,159,113,180,84,207,67,231,65,270,76,303,75,335,79,351,104,365,126,383,151,399,178,403,190)
  border(132,175,147,186,155,206,166,216,186,201,208,192,223,204,242,210,259,201,276,210,295,172,316,215,331,191,350,184)
  border(212,192,217,161,227,157,239,179,239,201)
  # Arterial fan.
  border(132,175,111,203,98,217,78,234,60,248,67,270,89,288,102,289,115,269,112,250,98,242,102,216)
  border(115,257,144,246,157,241,164,216)
  border(100,289,125,305,147,314,168,326,183,328,177,303,157,289,139,282,114,272)
  border(177,303,191,288,205,292,223,279,236,251,226,207)
  # Venous transition and the large-vein branch.
  border(346,186,364,158,389,169,405,183,418,205,425,232,418,249,405,261,387,248,379,225,367,207,347,197)
  border(348,186,341,221,331,243,315,254,318,279,340,306,361,299,382,301,396,260,373,244,366,219,351,203)
  border(424,247,431,273,426,293,409,310,389,316,365,331,349,341,341,307)
  # Lower capillary lobe and the small separated pockets below it.
  border(340,306,349,326,341,346,342,369,328,378,311,371,288,383,267,386,252,397,213,401,202,394,197,368,186,341,182,327)
  border(250,397,258,409,281,414,300,421,310,404,320,392,327,378)
  border(300,421,317,428,339,421,350,400,360,375,354,364,329,379)
  border(164,325,156,369,127,382,113,404,114,418,128,434,163,411,198,367)
  border(128,434,146,459,184,489,201,493,207,467,185,445,176,421,196,388,197,369)
  border(184,489,198,518,224,516,243,501,230,480,243,444,228,418,235,399)
  border(215,400,205,430,206,464)
  border(228,511,246,534,255,547,267,550,277,539,258,529,240,512,228,511)
  # Right-hand connection and terminal EndoMT island.
  border(403,185,422,187,447,173,469,170,486,179,509,170,527,169,550,157,573,138,591,157,599,174,598,197)
  border(413,208,446,193,467,191,493,185,511,183,548,169,560,182,551,213,573,229,588,223,598,197)
  border(598,197,610,205,615,222,602,216,590,224)

  # Internal names on large regions. Duplicate labels indicate discontinuous islands.
  label(258,130,"Angiogenic capillary","#FFFFFF")
  label(176,257,"Arteriole","#FFFFFF")
  label(268,290,"Capillary","#131825")
  label(355,271,"Venule")
  label(120,119,"Venule",just=1); lead("Venule",127,121,224,177)
  label(97,162,"Artery",just=1); lead("Artery",102,168,126,220)
  label(22,197,"Large"); label(22,214,"artery"); lead("Large artery",39,222,83,252)
  label(76,328,"Artery"); lead("Artery",104,320,137,298)
  label(56,366,"Proliferating"); label(56,383,"cell"); lead("Proliferating cell",78,383,143,399)
  label(72,472,"Proliferating"); label(72,489,"stem-to-EC"); lead("Proliferating Stem-to-EC",123,469,152,452)
  label(314,464,"Mitochondrial"); lead("Mitochondrial",305,450,291,402)
  label(267,505,"Stem-to-EC",just=0); lead("Stem-to-EC",259,502,217,477)
  label(296,543,"EndoMT",just=0); lead("EndoMT",288,541,266,542)
  label(419,124,"Large"); label(419,141,"vein"); lead("Large vein",416,154,401,219)
  label(445,294,"Vein",just=0); lead("Vein",439,295,399,296)
  label(419,355,"Angiogenic"); label(419,372,"capillary"); lead("Angiogenic capillary",373,376,334,397)
  label(542,121,"EndoMT"); lead("EndoMT",546,133,575,169)
  label(582,253,"Proliferating"); label(582,270,"EndoMT"); lead("Proliferating EndoMT",589,239,608,213)
  # Single compact key, separate from the sparse bridge of endothelial cells.
  ky <- 331+(0:13)*18.2
  dots(rep(487,14),ky,unname(palette_ec),1.04)
  label(499,ky,names(palette_ec),pt=6.5,just=0)
  # Orientation is identical for all populations. No physical units are implied.
  add(linesGrob(X(c(-3,-3,78)),Y(c(477,558,558)),arrow=arrow(angle=19,length=unit(1.7,"mm"),ends="both",type="closed"),
        gp=gpar(col=ink,fill=ink,lwd=.78,linejoin="mitre",lineend="butt")))
  label(37.5,576,"UMAP 1"); label(-20,517.5,"UMAP 2",angle=90)
  ggplot()+annotation_custom(gTree(children=do.call(gList,layers)),xmin=0,xmax=1,ymin=0,ymax=1)+
    coord_cartesian(xlim=0:1,ylim=0:1,expand=FALSE)+theme_void(base_family=font)+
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
