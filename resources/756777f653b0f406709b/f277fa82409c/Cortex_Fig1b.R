# Wang et al., Nature (2025) Fig. 1b. https://www.nature.com/articles/s41586-024-08351-7/figures/1
# Coordinates and Type from X_umap and obs in the released CellxGene dataset
# https://cellxgene.cziscience.com/collections/ad2149fc-19c5-41de-8cfe-44710fbada73
# Dataset aa369999-a034-4ad9-b459-8a93c86ea77b, asset a4310202-4dc8-4e1b-a96d-d9675f5b14d1.
# Level order and colour seeds from the authors' 02_snMultiome_data_processing.R lines 136–140 and 171–177
# https://github.com/complexdisease/Human_Cortex_Dev_Multiome/blob/0cf3257c071f64dc1c8fc6cbc9bccb25ba3a9cc5/RScript/02_snMultiome_data_processing.R#L136-L177
# This R adaptation uses the existing coordinates. It reconstructs published labels and modifies colours.
# Run Rscript --vanilla Cortex_Fig1b.R [input_folder] [output_folder]
# Both CSVs must be in the input folder (defaults to this script's directory).
# Use ggplot2, grid, ragg, systemfonts and Arial. The optional third argument reads
# the lightweight CellxGene coordinate extract with UMAP_1, UMAP_2 and Type in original order.
suppressPackageStartupMessages({library(ggplot2); library(grid)})
stem <- "Cortex_Fig1b"
w <- 180
h <- 128
font <- "Arial"
if (!(font %in% systemfonts::system_fonts()$family)) stop("Arial is required.")
read_table <- function(path) read.csv(path,stringsAsFactors=FALSE,check.names=FALSE,fileEncoding="UTF-8")
read_panel <- function(folder,original=NULL) {
  key <- read_table(file.path(folder,paste0(stem,"_labels.csv")))
  key <- key[order(key$group_id),]
  # Keep the original data label alongside the level used in the authors' older R code.
  stopifnot(identical(key$group_id,1:34),!anyDuplicated(key$source_type),
            !anyDuplicated(key$display_group),key$source_type[20]=="IN-Mix-LAMP5",
            key$author_level[20]=="IN-CGE-LAMP5",key$source_type[34]=="Unknown",
            all(key$source_type[-20]==key$author_level[-20]),
            all(grepl("^#[0-9A-Fa-f]{6}$",key$colour)),!anyDuplicated(toupper(key$colour)),
            identical(which(is.finite(key$label_x)&is.finite(key$label_y)),1:33),
            identical(rle(key$lineage)$lengths,c(3L,12L,8L,7L,4L)))
  if(is.null(original)) {
    d <- read_table(file.path(folder,paste0(stem,".csv")))
    d <- d[order(d$source_row),]
  } else {
    d <- read_table(original)
    d$source_row <- seq_len(nrow(d))
    d$group_id <- match(d$Type,key$source_type)
  }
  stopifnot(nrow(d)==232328L,identical(d$source_row,seq_len(nrow(d))),
            all(is.finite(d$UMAP_1)),all(is.finite(d$UMAP_2)),
            all(d$group_id==match(d$Type,key$source_type)),
            all(tabulate(d$group_id,34L)==key$nuclei))
  bounds <- c(-11.5905185090308,12.6434464110131,-15.2754181292393,18.4261981579921)
  if(max(abs(c(range(d$UMAP_1),range(d$UMAP_2))-bounds))>1e-6)
    stop("Review the published window and labels before using another embedding.")
  # One shared view window follows the printed aspect. Label units start at the upper left.
  d$x <- 28+762*(d$UMAP_1-bounds[1])/(bounds[2]-bounds[1])
  d$y <- 838-769*(d$UMAP_2-bounds[3])/(bounds[4]-bounds[3])
  leaders <- which(!is.na(key$anchor_row))
  stopifnot(identical(leaders,c(3L,6L,14L)),all(d$group_id[key$anchor_row[leaders]]==leaders))
  dist <- sqrt((d$x-key$label_x[d$group_id])^2+(d$y-key$label_y[d$group_id])^2)
  if(any(tapply(dist,d$group_id,min)[1:33]>60)) stop("Check the positions of numbered labels.")
  list(d=d,key=key,leaders=leaders)
}

ink_on <- function(colours) {
  z <- col2rgb(colours)/255
  linear <- ifelse(z<=0.04045,z/12.92,((z+0.055)/1.055)^2.4)
  L <- drop(c(.2126,.7152,.0722) %*% linear)
  ifelse(L < .185,"#FFFFFF","#091422")
}
make_plot <- function(folder,original=NULL) {
  obj <- read_panel(folder,original)
  d <- obj$d
  key <- obj$key
  layers <- list()
  add <- function(g) {layers[[length(layers)+1L]] <<- g;invisible(NULL)}
  X <- function(x) unit((x+6)/1368,"npc")
  Y <- function(y) unit(1-y/973,"npc")
  label <- function(x,y,s,pt=7,ink="#18202A",just=0,angle=0) {
    add(textGrob(as.character(s),X(x),Y(y),hjust=just,vjust=.5,rot=angle,
                 gp=gpar(fontfamily=font,fontsize=pt,col=ink,fontface="plain")))
  }
  dots <- function(x,y,colour,r) {
    add(circleGrob(X(x),Y(y),r=unit(r,"mm"),gp=gpar(col=NA,fill=colour)))
  }
  badges <- function(ids,x,y,pt) {
    # The gray category remains deliberately unnumbered in the key.
    dots(x,y,key$colour[ids],if(pt<7.8) 1.83 else 2.02)
    valid <- which(ids!=34L)
    label(rep_len(x,length(ids))[valid],y[valid],ids[valid],pt,ink_on(key$colour[ids[valid]]),.5)
  }
  # One vector mark for every nucleus, including all unassigned nuclei.
  dots(d$x,d$y,paste0(key$colour[d$group_id],"D7"),.119)
  v <- obj$leaders
  add(segmentsGrob(X(key$label_x[v]),Y(key$label_y[v]),
                   X(d$x[key$anchor_row[v]]),Y(d$y[key$anchor_row[v]]),
                   gp=gpar(col="#242D39",lwd=.78,lineend="round")))
  badges(1:33,key$label_x[1:33],key$label_y[1:33],7.8)
  # Orientation axes sit in the unoccupied lower-left region.
  add(segmentsGrob(X(c(76,76)),Y(c(862,862)),X(c(165,76)),Y(c(862,773)),
                   arrow=arrow(length=unit(1.38,"mm"),angle=22,type="closed"),
                   gp=gpar(col="#192430",fill="#192430",lwd=1.09,lineend="square")))
  label(120,888,"UMAP-1",7.8,just=.5)
  label(48,818,"UMAP-2",7.8,just=.5,angle=90)
  # Keep the reference's RG, excitatory and Other keys together. The other
  # column holds inhibitory and macroglial types with space for the long names.
  block <- function(ids,x,head,first,pitch) {
    y <- first+(seq_along(ids)-1)*pitch
    label(x-15,head,unique(key$lineage[ids]),7.5)
    badges(ids,x,y,7)
    label(x+27,y,key$display_group[ids])
  }
  block(1:3,837,32,71,43.5)
  block(4:15,837,204,243,43.5)
  block(31:34,837,768,807,43.5)
  block(16:23,1062,32,71,55)
  block(24:30,1062,568,607.5,55)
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
  p <- make_plot(folder, if(length(args)>2) args[3] else NULL)
  ragg::agg_png(file.path(output,paste0(stem,".png")),width=w,height=h,units="mm",res=600,background="white")
  print(p)
  invisible(dev.off())
  export_pdf(p,file.path(output,paste0(stem,".pdf")))
}
