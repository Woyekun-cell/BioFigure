# Maximilian Reck et al., Nature Communications 2025, Fig. 1b.
# https://www.nature.com/articles/s41467-025-59997-4/figures/1
# Source code: https://github.com/mreck1/human_kidney_multiomics/blob/main/Figure1.R#L13-L24
# Source data: https://datasets.cellxgene.cziscience.com/0fe5eee4-380d-4bd9-8735-ada5e03021d9.h5ad
# Adapt the DimPlot layer and the level 2 labels in Reck Figure1.R lines 13–24. The script omits the coloured loops and family text. Reconstruct these from the reference, subtype coordinates and concave envelopes with rounded buffers.
# Input is the published embedding. The cell colours here are adapted.
# Run Rscript --vanilla SCRIPT.R [input_dir] [output_dir].
# Keep this script and its CSVs together. No network or expression matrix is needed.
# Dependencies: ggplot2, ragg, systemfonts, and a locally installed Arial family.
suppressPackageStartupMessages({library(ggplot2); library(grid)})
font <- "Arial"
if(!font %in% systemfonts::system_fonts()$family) stop("Install Arial before rendering.")
stem <- "Kidney_Fig1b"
w <- 180
h <- 142
N <- 46957L
group_field <- "celltype_l2"
bounds <- c(-12.668089380197342,13.073622236318773,-16.595785915031893,17.049363315925138)
view <- c(137,820,102,618)   # left, width, top and height of the common embedding
box <- c(-12,1048,0,821)    # page window in layout units, same order
# Compute the stylised outline at the scale of the displayed panel.
# All cells remain on the scatter layer, even when isolated.
kidney_outlines <- function(data,key) {
  group <- key$outline[match(data$celltype_l2,key$celltype_l2)]
  # Radius filter applied WITHIN subtype so that rare populations survive.
  d <- split(seq_len(nrow(data)),data$celltype_l2)
  keep <- unlist(lapply(d,function(i) {
    xy <- as.matrix(data[i,c("x","y")])
    r <- dbscan::kNNdist(xy,k=8L)
    i[r <= max(4,min(10,quantile(r,.99)))]
  }))
  margin <- c(IC=17,TAL=16,DCT=14,TL=8,PT=12,Endo=14,Glom=11,Mast=12,
              T=14,Inter=12,B=13,Myeloid=12)
  shapes <- list()
  for(g in names(margin)) {
    p <- as.matrix(data[keep[group[keep]==g],c("x","y")])
    # A bridge is allowed only within a region explicitly grouped in the paper.
    b <- concaveman::concaveman(p,concavity=1.5,length_threshold=20)
    ring <- sf::st_polygon(list(rbind(b,b[1,])))
    ring <- sf::st_make_valid(ring)
    b <- sf::st_buffer(sf::st_buffer(ring,margin[g]+9,nQuadSegs=12),-9,nQuadSegs=12)
    b <- sf::st_simplify(b,dTolerance=.24)
    ring <- b
    # Accommodate text as well as the cells. The stroke is a visual boundary,
    # not the limit of a confidence region. Use actual Arial Bold advance widths.
    boxes <- lapply(which(key$outline==g),function(i){
      txt <- strsplit(key$display[i],"/",fixed=TRUE)[[1]]
      tw <- max(systemfonts::string_width(txt,family="Arial",weight="bold",
                     size=6.4,res=7200))/100 * 25.4/72 * 1048/180
      a <- tw/2+1.2
      b <- 6.4*length(txt)
      xx <- as.numeric(key$x[i]); yy <- as.numeric(key$y[i])
      pts <- cbind(xx+c(-a,a,a,-a,-a),yy+c(-b,-b,b,b,-b))
      sf::st_polygon(list(pts))
    })
    frame <- sf::st_union(do.call(sf::st_sfc,boxes))
    frame <- sf::st_buffer(frame,8.4)
    shape <- sf::st_union(sf::st_sfc(ring),frame)
    shape <- sf::st_buffer(sf::st_buffer(shape,24),-24)
    ring <- sf::st_simplify(shape[[1]],dTolerance=.23)
    shapes[[g]] <- ring
  }
  # In the printed plate the thin limb and proximal tubule have separate guides.
  # At this scale the expanded envelopes meet. Trim the guide, never the cells.
  shapes$PT <- sf::st_difference(shapes$PT,sf::st_buffer(shapes$TL, 7))
  do.call(rbind,lapply(names(margin),function(g) {
    xy <- sf::st_coordinates(shapes[[g]])
    stopifnot(length(unique(xy[,3]))==1)
    # Equal arc-length samples keep crowded knots from distorting the curve.
    ar <- c(0,cumsum(sqrt(rowSums(diff(xy[,1:2])^2))))
    n <- ceiling(max(ar))
    sig <- min(if(g %in% c("Inter","Mast","Glom","TL")) 8 else 13,n/18)
    wt <- dnorm(-ceiling(3*sig):ceiling(3*sig),sd=sig)
    smooth <- function(x) {
      v <- approx(ar,x,seq(0,max(ar),length.out=n+1),ties=mean)$y[1:n]
      y <- as.numeric(stats::filter(v, wt/sum(wt), circular=TRUE))
      c(y,y[1])
    }
    xy <- cbind(smooth(xy[,1]),smooth(xy[,2]))
    data.frame(outline=g,knot=seq_len(nrow(xy)),x=xy[,1],y=xy[,2])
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
  groups <- numeric_fields(read_table(folder,"_groups"),c("x","y"))
  guides <- read_guides(folder,"_outlines")
  # Optional recomputation from the same cells requires dbscan, sf and concaveman.
  if (Sys.getenv("REBUILD_GUIDES")=="1") guides <- kidney_outlines(d,key)
  stopifnot(nrow(key)==59L, nrow(groups)==12L, !anyDuplicated(groups$outline),
            setequal(groups$outline,guides$outline),setequal(groups$outline,key$outline))
  # Use the same precision for recalculated and CSV-roundtripped vertices.
  guides$x <- round(guides$x,7); guides$y <- round(guides$y,7)
  dots(d$x,d$y,paste0(key$colour[p$idx],"93"),.144)
  for(g in groups$outline) {
    z <- guides[guides$outline==g,]
    add(polygonGrob(X(z$x),Y(z$y),gp=gpar(col=groups$colour[groups$outline==g],
       fill=NA,lwd=1.03,lty="43",linejoin="round",lineend="round")))
  }
  # Headings describe the illustrated compartments, distinct from celltype_l1.
  multiline <- function(x,y,txt,pt,ink,bold) {
    v <- if(txt=="T/NK cells")txt else strsplit(txt,"/",fixed=TRUE)[[1]]
    yy <- y+(seq_along(v)-(length(v)+1)/2)*pt*2.16
    for(j in seq_along(v)) label(x,yy[j],v[j],pt,ink,bold,edge=bold,stroke=1.35)
  }
  for(j in seq_len(nrow(groups))) if(nzchar(groups$title[j]))
    multiline(groups$x[j],groups$y[j],groups$title[j],9.4,groups$colour[j],FALSE)
  for(j in seq_len(nrow(key)))
    multiline(key$x[j],key$y[j],key$display[j],6.4,"#13202A",TRUE)
  label(25,38,"46,957 nuclei",8,just=0)
  label(25,60,"59 clusters",8,just=0)
  axes(56,760,91,16)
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
