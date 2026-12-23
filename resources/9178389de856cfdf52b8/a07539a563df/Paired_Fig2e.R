# Cheng et al. | Nature Communications 2025 | Fig. 2e | 10.1038/s41467-025-62234-7
# https://www.nature.com/articles/s41467-025-62234-7/figures/2
# https://github.com/zhangli-tools/Wilms-tumor/blob/32579ec2c26792cc2c7b1f7382c87571d24c912f/Figure-2/Figure-2.R#L156-L183
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-025-62234-7/MediaObjects/41467_2025_62234_MOESM10_ESM.xlsx
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-025-62234-7/MediaObjects/41467_2025_62234_MOESM4_ESM.xlsx
# Fig. 2e contains 108 row-scaled pathway entries by 99 RNA and 159 protein columns. Join the assay-specific sample ID to Supplementary Table 1 sheet b. Retain RFC1 twice in two pathways.
# Adapt Figure-2.R lines 156-183. Apply the authors Tissue annotation, ordered pathway split and horizontal ComplexHeatmap list to the already scaled and ordered Fig. 2e matrix. Retain -3 to 3 and render every vector cell.
# Use published values without a second transformation. No reanalysis. Match row identities, not sample positions, between assays. Use complete gene symbols in the table.
# Requires Arial, ggplot2, grid, ragg, systemfonts, circlize, ComplexHeatmap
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

stem <- "Paired_Fig2e"
w <- 182
h <- 210
axis_pt <- 8.0
key_pt <- 6.25
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(34,1,44),y=c(12,2,1),w=c(99,180,75),h=c(190,207,10))

suppressPackageStartupMessages({library(ComplexHeatmap);library(circlize)})
# Render the two linked heatmaps to a null device to get their computed
# slice/column order and color assignment. The page below moves those tiles
# into the publication layout without changing their relative geometry.
linked <- function(left,right) {
  grDevices::pdf(NULL,width=10,height=10)
  on.exit(dev.off())
  ht <- draw(left + right, show_heatmap_legend=FALSE, show_annotation_legend=FALSE)
  rows <- lapply(row_order(ht),unname)
  stopifnot(identical(unname(unlist(rows)),seq_len(nrow(left@matrix))))
  tiles <- lapply(ht@ht_list,function(z) {
    co <- unname(unlist(column_order(ht,name=z@name)))
    stopifnot(identical(co,seq_len(ncol(z@matrix))))
    map_to_colors(z@matrix_color_mapping,z@matrix[,co,drop=FALSE])
  })
  list(rows=rows,tiles=unname(tiles))
}
make_plot <- function(folder) {
  a <- read_input(folder,"abundance.csv")
  s <- read_input(folder,"samples.csv")
  stopifnot(!anyDuplicated(s$field),!anyDuplicated(names(a)),!anyDuplicated(paste(a$Path,a$Gene)),
      identical(sort(a$row_index),seq_len(nrow(a))),identical(sort(s$order_index),seq_len(nrow(s))),
      setequal(names(a)[-c(1,2,3)],s$field),all(s$field==paste(s$omics,s$sample_id,sep="_")),
      all(s$tissue %in% c("WT","NAT")),!anyNA(a$Gene),!anyNA(a$Path))
  a <- a[order(a$row_index),]; s <- s[order(s$order_index),]
  assay <- c("RNA","Protein")
  stopifnot(identical(rle(s$omics)$values,assay),
            all(vapply(split(s$tissue,s$omics),function(x)identical(rle(x)$values,c("NAT","WT")),logical(1))))
  M <- as.matrix(a[,s$field])
  stopifnot(all(is.finite(M)),max(abs(M))<=3.000001)
  paths <- factor(a$Path,levels=unique(a$Path))
  stopifnot(!anyDuplicated(rle(a$Path)$values))
  colfn <- colorRamp2(-3:3,c("#00665F","#229B91","#A0D6C7","#F9F9F9","#F1B3B8","#D05879","#982753"))
  tc <- c(NAT="#37678B", WT="#B56033")
  ix <- lapply(assay,function(k)which(s$omics==k))
  block <- function(index,name) {
    header <- HeatmapAnnotation(df=data.frame(Tissue=s$tissue[index]),col=list(Tissue=tc),
                                show_annotation_name=FALSE,border=TRUE)
    Heatmap(M[,index,drop=FALSE],col=colfn,name=name,top_annotation=header,
            cluster_rows=FALSE,cluster_columns=FALSE,cluster_row_slices=FALSE,row_split=paths,
            row_title=NULL,show_row_names=FALSE,show_column_names=FALSE,border=TRUE,use_raster=FALSE)
  }
  z <- linked(block(ix[[1]],"RNA abundance"),block(ix[[2]],"Protein abundance"))
  cols <- do.call(cbind,z$tiles)
  x0 <- 33.8; y0 <- 17.6; gap <- 2.5; gap_y <- 1.22
  dx <- 95.5/ncol(M); dy <- (182.4-(length(z$rows)-1)*gap_y)/nrow(M)
  left <- x0+(seq_len(ncol(M))-1)*dx+ifelse(s$omics=="Protein",gap,0)
  top <- y0+(seq_len(nrow(M))-1)*dy+(as.integer(paths)-1)*gap_y
  tab <- expand.grid(y=h-top-dy/2,x=left+dx/2)
  tab$fill <- c(cols)
  layer <- ggplot(tab,aes(x=x,y=y,fill=fill))+
    geom_tile(width=dx,height=dy,colour="#FFFFFF22",linewidth=.028)+scale_fill_identity()
  with(page(),{
    gene_x <- x0+98+2.5
    gene_pt <- 6.65
    widths <- systemfonts::string_width(a$Gene,family=font,size=gene_pt,res=1440)*25.4/1440
    for(j in seq_along(z$rows)) {
      r <- z$rows[[j]]
      y <- top[r[1]]; span <- dy*length(r)
      for(k in ix) box(left[min(k)],y,length(k)*dx,span,NA,"#233B48",.45)
      name <- a$Path[r[1]]
      if(name=="Cell proliferation") name <- "Cell proliferation\nand cell cycle"
      txt(x0-2.35,y+span/2,name,axis_pt,1)
      # Gene names are independently editable strings. Wrap on gene boundaries.
      # Minimize variation in line lengths while keeping the fewest lines.
      room <- w-1.8-gene_x
      n <- length(r); pad <- 1.56
      cost <- c(0,rep(Inf,n)); previous <- integer(n)
      for(b in seq_len(n)) for(first in seq_len(b)) {
        used <- sum(widths[r[first:b]])+(b-first)*pad
        penalty <- cost[first]+room^2*n+(room-used)^2
        if(used<=room && penalty<cost[b+1]) {
          cost[b+1] <- penalty; previous[b] <- first
        }
      }
      stopifnot(is.finite(cost[n+1]))
      ends <- n; start <- previous[n]
      while(start>1) {ends <- c(start-1,ends); start <- previous[start-1]}
      xp <- yp <- numeric(n); pos <- length(ends)-1
      for(b in seq_along(ends)) {
        rr <- (if(b==1) 1 else ends[b-1]+1):ends[b]
        xp[rr] <- gene_x+c(0,head(cumsum(widths[r[rr]]+pad),-1))
        yp[rr] <- b-1
      }
      lead <- min(3.17,(span-2.75)/max(1,pos))
      if(lead<2.46 || any(xp+widths[r]>w-1.7)) stop("Increase the width of this gene list.")
      txt(xp,y+span/2+(yp-pos/2)*lead,a$Gene[r],gene_pt,0)
    }
    for(j in seq_along(ix)){
      k <- ix[[j]]
      for(gp in names(tc)){
        u <- k[s$tissue[k]==gp]
        box(left[min(u)],11.05,length(u)*dx,5.35,tc[gp])
        txt(mean(left[u])+dx/2,13.72,gp,7.1,col="white",bold=TRUE)
      }
      box(left[min(k)],11.05,length(k)*dx,5.35,NA,"#233B48",.38)
      txt(mean(left[k])+dx/2,204.55,c("Transcriptome","Proteome")[j],8.45)
    }
    txt(gene_x,13.72,"Tissue",7.2,0)
    txt(x0+29,4.25,"Scaled abundance",6.7,0)
    x <- x0+51.4
    box(x+(0:259)*.118,3.13,.134,2.4,colfn(seq(-3,3,length.out=260)))
    txt(x+(0:6)*(.118*260/6),7.78,sub("^-","−",-3:3),key_pt)
    plot(layer)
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
