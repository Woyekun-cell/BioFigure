# Arzamasov et al. | Nature Microbiology 2025 | Extended Data 5a | 10.1038/s41564-025-02056-x
# https://www.nature.com/articles/s41564-025-02056-x/figures/10
# https://github.com/Arzamasov/compendium_manuscript/blob/63b5216d891cdfd7a4a0fc8a3419bc6a92e61fab/Sup_code_file.Rmd
# https://github.com/Arzamasov/compendium_manuscript/blob/63b5216d891cdfd7a4a0fc8a3419bc6a92e61fab/data/tables/BPM_28_Blongum_genomes_carbs.txt
# Author tables BPM_28_Blongum_genomes_carbs, phenotype_metadata_carbs, and BPM_263_NR_genomes_carbs. Match 15 reference strains by exact suffix. Check both leaf orders.
# Run the author ComplexHeatmap block with Manhattan distances and average linkage. Reuse the original orders and dendrograms, then adapt annotation spacing and square body in R.
# Predicted utilization only, not measured growth or gene presence. Uncoloured second taxonomy strips follow author coding.
# Requires Arial, ggplot2, grid, ragg, systemfonts, ComplexHeatmap, data.table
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

stem <- "Arzamasov_ED5a"
w <- 183
h <- 110
axis_pt <- 6.25
key_pt <- 6.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(9,1,4),y=c(9,1,86),w=c(143,181,175),h=c(59,108,23))

make_plot <- function(folder) {
  # ComplexHeatmap can request device metrics during preparation.
  if (dev.cur()==1L) {
    grDevices::pdf(NULL)
    on.exit(dev.off(),add=TRUE)
  }
  a <- read_input(folder,'phenotypes.csv')
  meta <- read_input(folder,'glycans.csv')
  # The order of the 68 traits and 28 genomes in the original workbook breaks clustering ties.
  fields <- names(a)[4:71]
  stopifnot(!anyDuplicated(a$genome_ID),!anyDuplicated(meta$phenotype),setequal(fields,meta$phenotype),
            sum(a$reference)==15,nrow(a)==28)
  m <- as.matrix(a[,fields]);rownames(m) <- a$genome_ID
  stopifnot(!anyNA(m),all(m%in%0:1))
  meta <- meta[match(fields,meta$phenotype),]
  # Run both clusterings with the same metric, linkage and default dendrogram
  # reordering as in the authors' heatmap_Blon_carb block.
  hp <- ComplexHeatmap::Heatmap(m, name="Predicted phenotype",
        col=c("0"="#FFFFFF","1"="#006D73"),
        clustering_distance_rows=function(m) dist(m,method="manhattan"),
        clustering_distance_columns=function(m) dist(m,method="manhattan"),
        clustering_method_rows="average", clustering_method_columns="average",
        show_heatmap_legend=FALSE,show_column_names=FALSE,show_row_names=FALSE)
  hp <- ComplexHeatmap::prepare(hp)
  ir <- ComplexHeatmap::row_order(hp); ic <- ComplexHeatmap::column_order(hp)
  tr <- ComplexHeatmap::row_dend(hp); tc <- ComplexHeatmap::column_dend(hp)
  a <- a[ir,]; meta <- meta[ic,]; m <- m[ir,ic]
  stopifnot(identical(labels(tr),rownames(m)),identical(labels(tc),colnames(m)),
            identical(rownames(m),a$genome_ID),identical(colnames(m),meta$phenotype))
  p <- 2.10; x0 <- 8.45; y0 <- 9.4
  nr <- nrow(m); nc <- ncol(m); x1 <- x0+p*nc; y1 <- y0+p*nr
  xx <- x0+(seq_len(nc)-.5)*p; yy <- y0+(seq_len(nr)-.5)*p
  vals <- expand.grid(r=seq_len(nr),c=seq_len(nc))
  vals$x <- xx[vals$c]; vals$y <- h-yy[vals$r]; vals$fill <- ifelse(as.vector(m)==1,"#006D73","#FFFFFF")
  mat <- ggplot()+geom_tile(data=vals,aes(x=x,y=y,fill=fill),width=p,height=p,colour="#AEBDBE",linewidth=.045)+scale_fill_identity()
  taxA <- c(longum_infantis="#E1AA4D",longum_longum="#3C5488",longum_nov="#794F80",longum_suis="#77BDA0")
  taxB <- c(iuvenis="#4B91B9",spp="#E77952",suillum="#A3385E",suis="#ECC76A",
            longum="#FFFFFF",infantis="#FFFFFF",nov="#FFFFFF")
  ty <- c(monosaccharides_and_derivatives="#E5EBF0",di_and_oligosaccharides="#A7B8C6",polysaccharides="#53677B")
  origin <- c(plant="#52A676","host (animal)"="#9E8DC9",universal="#E1C07A",bacterial="#BB6D54",fungal="#447C99")
  stopifnot(!anyNA(c(taxA[a$group],taxB[a$add_tax],ty[meta$type_group],origin[meta$origin])))
  with(page(),{
    # Leaf positions are always those used to index the phenotype matrix.
    dendro <- function(tree,labels_order,axispos,baseline,span,vertical=TRUE) {
      at <- function(d) baseline-span*attr(d,"height")/attr(tree,"height")
      drawnode <- function(d) {
        if(is.leaf(d))return(axispos[match(attr(d,"label"),labels_order)])
        children <- vapply(d,drawnode,numeric(1)); heights <- vapply(d,at,numeric(1))
        A <- c(children,min(children)); B <- c(heights,at(d))
        C <- c(children,max(children)); D <- rep(at(d),length(C))
        if(vertical) seg(A,B,C,D,ink,.42) else seg(B,A,D,C,ink,.42)
        mean(children)
      }
      drawnode(tree)
    }
    dendro(tc,colnames(m),xx,y0-.29,7.45)
    dendro(tr,rownames(m),yy,x0-.29,6.9,FALSE)
    strip <- function(x,y,dx,dy,col)box(x,y,dx,dy,unname(col),"#7B8B97",.19)
    strip(x1+.52,yy-p/2,1.83,p,taxA[a$group]);strip(x1+2.40,yy-p/2,1.83,p,taxB[a$add_tax])
    strip(xx-p/2,y1+.5,p,1.85,ty[meta$type_group]);strip(xx-p/2,y1+2.44,p,1.85,origin[meta$origin])
    for(isref in c(T,F)) {
      at <- which(a$reference==isref)
      txt(x1+5.10,yy[at],a$genome_ID[at],adj=0,bold=isref)
    }
    txt(xx,y1+5.13,meta$phenotype,adj=1,angle=72)
    key <- function(left,title,cols,labels,ital=FALSE) {
      yk <- 88.3+seq_along(cols)*3.54
      txt(left,87.7,title,key_pt,0)
      box(left,yk-1.1,2.2,2.2,unname(cols),"#46525B",.3)
      txt(left+3.5,yk,labels,key_pt,0,italic=ital)
    }
    key(8.45,"Arzamasov et al.",taxA,c("infantis","longum","candidate subsp.","suis"),TRUE)
    key(42,"Modesto et al.",taxB[1:4],c("iuvenis","spp.","suillum","suis"),TRUE)
    key(72,"Predicted utilization",c("#FFFFFF","#006D73"),c("No (0)","Yes (1)"))
    key(101.5,"Glycan type",ty,c("Monosaccharides & derivatives","Di- & oligosaccharides","Polysaccharides"))
    key(151,"Glycan origin",origin,c("Plant","Host (animal)","Universal","Bacterial","Fungal"))
    plot(mat)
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
