# Ton et al., Nature Cell Biology (2023), Fig. 2c, doi:10.1038/s41556-023-01174-0.
# A local R implementation of the authors' grouped UMAP. All coordinates come from Source Data Fig. 2.
# https://www.nature.com/articles/s41556-023-01174-0/figures/2
# https://github.com/MarioniLab/RabbitGastrulation2022/blob/868b34d838851b86461834bd6130f750cc203670/4-annotate_cell_types/assign_cell_types.ipynb#L1907-L1953
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41556-023-01174-0/MediaObjects/41556_2023_1174_MOESM4_ESM.csv
#
# Run: Rscript --vanilla Ton_Fig2c.R [input_folder] [output_folder]
# Keep both CSV files next to this file. Requires ggplot2, systemfonts, ragg and Arial.
# To read the original publication CSV directly, give its path as the optional third argument.
# The two-column coordinate window and the surrounding guide positions follow the printed panel.
# Colours have been adjusted. Label coordinates are design units from the published top-left,
# not UMAP coordinates. They are specific to this embedding and must be reviewed for any new data.
suppressPackageStartupMessages({library(ggplot2); library(grid)})
stem <- "Ton_Fig2c"
w <- 183
h <- 112
font <- "Arial"
if (!(font %in% systemfonts::system_fonts()$family)) stop("Arial is required.")
read_table <- function(path) read.csv(path, stringsAsFactors=FALSE, check.names=FALSE, fileEncoding="UTF-8")

read_panel <- function(folder, original=NULL) {
  key <- read_table(file.path(folder, paste0(stem,"_labels.csv")))
  key <- key[order(key$group_id),]
  stopifnot(identical(key$group_id,1:61), !anyDuplicated(key$display_group),
            all(grepl("^#[0-9A-Fa-f]{6}$",key$colour)),
            !anyDuplicated(toupper(key$colour)), all(is.finite(key$label_x)),all(is.finite(key$label_y)),
            identical(rle(key$lineage)$lengths, c(11L,4L,20L,11L,10L,5L)))
  # Reproduce fig2_annotations, including the two abbreviated SCT names in the journal CSV.
  groups <- strsplit(key$source_types,"|",fixed=TRUE)
  code <- setNames(rep(key$group_id,lengths(groups)),unlist(groups))
  stopifnot(length(code)==67L, !anyDuplicated(names(code)),
            setequal(groups[[56]],c("Early SCT","SCT progenitors","Cytotrophoblast","Trophoblast",
                                    "Amnion 1","Amnion 2","Amnion 3")))
  if (is.null(original)) {
    d <- read_table(file.path(folder, paste0(stem, ".csv")))
    d <- d[order(d$source_row),]
  } else {
    d <- read_table(original)
    d$source_row <- seq_len(nrow(d))
    d$group_id <- unname(code[d$cell_type])
  }
  # Barcodes recur across samples. Use the journal's row order, never unique(barcode).
  stopifnot(nrow(d)==146133L,identical(d$source_row,seq_len(nrow(d))),
            all(is.finite(d$UMAP_1)),all(is.finite(d$UMAP_2)), !anyNA(d$group_id),
            all(unname(code[d$cell_type]) == d$group_id), all(tabulate(d$group_id,61L)==key$cells))
  limits <- c(-8.786440,21.018822,-13.275530,25.898850)
  if (max(abs(c(range(d$UMAP_1),range(d$UMAP_2))-limits))>1e-6)
    stop("A different embedding requires new label anchors and brackets.")
  d$x <- 418 + 971*(d$UMAP_1-limits[1]) / (limits[2]-limits[1])
  d$y <- 1311 - 960*(d$UMAP_2-limits[3]) / (limits[4]-limits[3])
  # If positions change, avoid silently associating numbers with the wrong cell island.
  distances <- sqrt((d$x-key$label_x[d$group_id])^2 + (d$y-key$label_y[d$group_id])^2)
  if(any(tapply(distances,d$group_id,min)>26)) stop("Check the cluster label coordinates.")
  list(d=d,key=key)
}

ink_on <- function(colours) {
  z <- col2rgb(colours)/255
  linear <- ifelse(z<=0.04045,z/12.92,((z+0.055)/1.055)^2.4)
  L <- drop(c(.2126,.7152,.0722) %*% linear)
  ifelse(L < .19,"#FFFFFF","#101820")
}

make_plot <- function(folder, original=NULL) {
  obj <- read_panel(folder, original)
  d <- obj$d
  key <- obj$key
  layers <- list()
  add <- function(g) {layers[[length(layers)+1L]] <<- g; invisible(NULL)}
  X <- function(x) unit((x + 15)/2200,"npc")
  Y <- function(y) unit(1 - (y + 17)/1346,"npc")
  label <- function(x,y,s,pt=6,ink="#18202A",just=0) {
    add(textGrob(as.character(s),X(x),Y(y),hjust=just,vjust=.5,
                 gp=gpar(fontfamily=font,fontsize=pt,col=ink,fontface="plain")))
  }
  dots <- function(x,y,colour,r) {
    add(circleGrob(X(x),Y(y),r=unit(r,"mm"),gp=gpar(col=NA,fill=colour)))
  }
  bracket <- function(x,y,leader=FALSE) {
    add(linesGrob(X(x),Y(y),gp=gpar(col=if(leader)"#65717B" else "#515F69",
                    lwd=if(leader) .47 else 1.02,lty=if(leader)"43" else "solid",
                    linejoin="mitre", lineend="butt")))
  }

  # One vector point per original observation. A single map for all developmental stages.
  dots(d$x,d$y,paste0(key$colour[d$group_id],"D3"),.110)
  # Lineage guides reconstructed from the publication, separate from the cell coordinates.
  bracket(c(416,379,379,416),c(676,676,833,833))
  bracket(c(268,268,379),c(644,755,755),TRUE)
  bracket(c(804,772,669,701),c(338,319,501,519))
  bracket(c(623,623,720),c(247,354,411),TRUE)
  bracket(c(1174,1189,1427,1411),c(421,387,497,531))
  bracket(c(1399,1436,1436,1399),c(652,652,804,804))
  bracket(c(1397,1432,1356,1322),c(844,863,1000,981))
  bracket(c(665,628,628,665),c(987,987,1195,1195))
  bracket(c(493,628),c(1091,1091),TRUE)

  # Use dark ink over the light points or the outside edges, reversed ink over dark cores.
  reverse <- c(1,7,9,19,20,22,30,36,38,39,45,59,60,61)
  # Outline only the thin contours of the numerals, leaving the cell cloud visible.
  # The text itself stays a selectable PDF text object, once per label.
  halo <- function(ids,edge) {
    txt <- textGrob(as.character(ids),X(key$label_x[ids]),Y(key$label_y[ids]),
                    hjust=.5,vjust=.5,gp=gpar(fontfamily=font,fontsize=6.5))
    add(strokeGrob(txt,gp=gpar(col=edge,lwd=.78,linejoin="round")))
  }
  halo(setdiff(1:61,reverse),"#FFFFFFDE")
  halo(reverse,"#192337AA")
  label(key$label_x,key$label_y,key$group_id,6.5,
        ifelse(key$group_id %in% reverse,"#FFFFFF","#111820"),.5)

  # Each range maps to one column of the six surrounding numbered keys.
  block <- function(ids, x, top, step=39.5) {
    y <- top + (seq_along(ids)-1)*step
    colour <- key$colour[ids]
    dots(rep(x,length(ids)),y,colour,1.443)
    label(x,y,ids,6,ink_on(colour),.5)
    label(x+34,y,key$display_group[ids])
  }
  heads <- unique(key$lineage)
  label(c(18,449,1016,1472,1400),c(151,36,36,601,988),heads[1:5],6.5)
  label(238,c(969,1000),strsplit(heads[6]," ")[[1]],6.5,just=.5)
  block(1:11,35,211,39.5)
  block(12:15,466,88,39.5)
  block(16:22,1033,82,39)
  block(23:35,1558,30,39.35)
  block(36:40,1490,650,39.5)
  block(41:46,1750,650,39.5)
  block(47:51,1418,1035,39.5)
  block(52:56,1808,1035,39.5)
  block(57:61,111,1047,40)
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
