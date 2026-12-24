# Luz Garcia-Alonso et al., Nature 2022, Fig. 1c human female scRNA-seq.
# https://www.nature.com/articles/s41586-022-04918-4/figures/1
# Source code: https://github.com/Ventolab/HGDA/blob/main/human/scRNAseq/main_analysis/rna4_plot_human_female.ipynb
# Source data: https://datasets.cellxgene.cziscience.com/002a804c-cced-43ff-80d0-9a72969fe26c.h5ad
# Port the author Scanpy on-data labels from the rna4 female notebook to R. Preserve the lineageSomatic mapping with the two LHX9 subgroups combined as 2b. The notebook swaps Gi and Oi compared with the published key. Use Gi 6a and Oi 6b. Rebuild the omitted dashed guides from printed annotations, not an inferred tissue assignment.
# Input is the published embedding. The cell colours here are adapted.
# Run Rscript --vanilla SCRIPT.R [input_dir] [output_dir].
# Keep this script and its CSVs together. No network or expression matrix is needed.
# Dependencies: ggplot2, ragg, systemfonts, and a locally installed Arial family.
suppressPackageStartupMessages({library(ggplot2); library(grid)})
font <- "Arial"
if(!font %in% systemfonts::system_fonts()$family) stop("Install Arial before rendering.")
stem <- "Ovary_Fig1c"
w <- 120
h <- 105
N <- 213898L
group_field <- "lineageSomatic"
bounds <- c(-8.028929,13.274115,-12.2378845,13.029748)
view <- c(131.48,726.87,213.78,670.62)   # left, width, top and height of the common embedding
box <- c(-12,906,142,782)    # page window in layout units, same order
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
  guides <- read_guides(folder,"_regions")
  # The paper's shared legend gives Gi = 6a, Oi = 6b. The notebook reverses them.
  stopifnot(nrow(key)==22L,length(unique(key$figure_label))==21L,
            key$figure_label[key$lineageSomatic=="Gi"]=="6a",
            key$figure_label[key$lineageSomatic=="Oi"]=="6b",
            all(key$figure_label[grepl("^CoelEpi_LHX9",key$lineageSomatic)]=="2b"),
            setequal(guides$outline,setdiff(key$outline,"")),length(unique(guides$outline))==5L)
  dots(d$x,d$y,paste0(key$colour[p$idx],"78"),.101)
  # The five annotations are measured from the published female panel and
  # cannot be transferred to a different embedding as biological boundaries.
  dashed <- gpar(fill=NA,col="#28313C",lwd=1.04,lty="53",lineend="round",linejoin="round")
  for(g in unique(guides$outline)) {
    a <- guides[guides$outline==g,]
    add(xsplineGrob(X(a$x),Y(a$y),shape=.35,open=FALSE,gp=dashed))
  }
  labs <- unique(key[c("figure_label","x","y","colour")])
  stopifnot(nrow(labs)==21L)
  for(j in seq_len(nrow(labs))) label(labs$x[j],labs$y[j],labs$figure_label[j],
          8.5,ink="#131D29",edge=TRUE,stroke=1.85)
  label(708,227,"Germ cells",9)
  label(287,257,"Granulosa",9)
  label(549,374,"Coel Epi",9)
  label(94,561,"Supporting",9)
  label(213,643,"Mesen GATA4",9,edge=TRUE)
  label(42,181,"213,898 cells",8,just=0)
  add(segmentsGrob(X(42),Y(217),X(93),Y(217),gp=dashed))
  label(108,217,"Cells unique to gonads",7,just=0)
  axes(60,854,107,21)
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
