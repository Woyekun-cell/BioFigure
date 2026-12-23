# Oliva et al. | Nature Communications 2025 | Fig. 5a | 10.1038/s41467-025-58310-7
# https://www.nature.com/articles/s41467-025-58310-7/figures/5
# https://github.com/AbbVie-ComputationalGenomics/AtDermQTLGWAS_manuscript/blob/5707d2e01cd461677871645c8981b334419b4bb4/Figures/fig.novel_prioritized_genes/code/fig.novel_loci_priority_plot.R#L94-L139
# https://github.com/AbbVie-ComputationalGenomics/AtDermQTLGWAS_manuscript/blob/5707d2e01cd461677871645c8981b334419b4bb4/Figures/fig.novel_prioritized_genes/data_/combined_long.txt
# combined_long.txt from the authors. The published panel includes locus 18 at 2q13. Restore its four genes in addition to the 32 in the script. Retain nine displayed evidence fields, including Coding_LD as the only coding column.
# Use author selection and evidence-group logic with the publication row and column corrections. Place outlined positive dots and a zero-based row-sum bar on the same ordered gene index.
# The 36 by 9 published subset contains 80 positive cells. Exclude FLVCR2, Novel_loci, Coding_CS and Coding_Lit. Scores count displayed evidence, not causal probabilities.
# Requires Arial, ggplot2, grid, ragg, systemfonts, cowplot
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

stem <- "Oliva_Fig5a"
w <- 136
h <- 155
axis_pt <- 8.4
key_pt <- 7.1
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(64,1,2),y=c(2,1,132),w=c(70,133,53),h=c(128,152,21))

make_plot <- function(folder) {
  tab <- read_input(folder,"gene_evidence.csv")
  stopifnot(!anyNA(tab),!anyDuplicated(tab[c("Gene","name")]),
            !anyDuplicated(tab[c("row_id","col_id")]),all(tab$value%in%0:1),
            all(table(tab$row_id,tab$col_id)==1))
  tab <- tab[order(tab$row_id,tab$col_id),]
  a <- tab[!duplicated(tab$row_id),];b <- tab[!duplicated(tab$col_id),]
  stopifnot(all(tab$Gene==a$Gene[tab$row_id]), all(tab$Lead_SNP==a$Lead_SNP[tab$row_id]),
            all(tab$Cytoband==a$Cytoband[tab$row_id]),all(tab$name==b$name[tab$col_id]),
            all(tab$evidence_group==b$evidence_group[tab$col_id]),
            !anyDuplicated(rle(a$GWAS_locus)$values))
  score <- as.numeric(rowsum(tab$value,tab$row_id,reorder=FALSE))
  pal <- c("Variant-to-Gene"="#3C5488",QTL="#00A087","Coding Variant"="#E64B35","AD phenotype"="#E6AB02")
  stopifnot(all(b$evidence_group %in% names(pal)))
  x0 <- 63.7; y0 <- 2.6; nr <- nrow(a); nc <- nrow(b)
  u <- min(126/nr,32/nc); end <- y0+nr*u
  y <- y0+(seq_len(nr)-.5)*u; x <- x0+(seq_len(nc)-.5)*u
  sx <- x0+u*nc+2; step <- (w-4-sx)/max(6,max(score))
  with(page(),{
    # One row center for the nested label, evidence and total.
    for (locus in unique(a$GWAS_locus)) {
      idx <- which(a$GWAS_locus==locus); lo <- min(y[idx])-.5*u; hi <- max(y[idx])+.5*u
      stopifnot(length(unique(a$Cytoband[idx]))==1,length(unique(a$Lead_SNP[idx]))==1)
      seg(c(18.8,42.8),lo+.52,c(18.8,42.8),hi-.52,"#536673",.74)
      txt(17.5,mean(y[idx]),a$Cytoband[idx[1]],adj=1)
      txt(41.5,mean(y[idx]),a$Lead_SNP[idx[1]],adj=1)
    }
    txt(x0-2,y,a$Gene,adj=1)
    seg(x0-1.2,y,x0-.24,y,ink,.52)
    v <- x0+(0:nc)*u; z <- y0+(0:nr)*u
    seg(v,y0,v,end,"#87969E",.38)
    seg(x0,z,x0+nc*u,z,"#87969E",.38)
    box(x0,y0,u*nc,nr*u,NA,"#43525C",.6)
    hits <- tab[tab$value==1,]
    dot(x[hits$col_id],y[hits$row_id],u*.332,pal[hits$evidence_group],"#1C2731",.62)
    box(sx,y-.407*u,step*score,.814*u,"#A8BBC6","#354F61",.54)
    seg(sx,y0,sx,end,ink,.55);seg(sx,end,sx+step*max(6,max(score))+.55,end,ink,.65)
    at <- seq(0,max(6,max(score)),2)
    seg(sx+step*at,end,sx+step*at,end+.9)
    txt(sx+step*at,end+3.1,at)
    txt(sx+step*max(6,max(score))/2,end+7.7,"Score",bold=TRUE)
    seg(x,end,x,end+.9)
    txt(x,end+1.7,b$name,adj=1,angle=90)
    # Compact shared key below the nested axis.
    txt(7,end+4,"Prioritization approach",key_pt,adj=0)
    ky <- end+c(8.0,12.1,16.2,20.3)
    dot(8,ky,.95,unname(pal),"#1C2731",.52)
    txt(10.4,ky,c("Variant-to-gene","QTL","Coding sequence","AD phenotype"),key_pt,adj=0)
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill="white",colour=NA),plot.margin=unit(rep(0,4),"mm"))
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
