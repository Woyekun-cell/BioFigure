# An adaptive teosinte mexicana introgression modulates phosphatidylcholine levels and is associated with maize flowering time.
# https://pmc.ncbi.nlm.nih.gov/articles/PMC9271162/#fig06
# https://github.com/sawers-rellan-labs/High-PC1-paper/blob/001409b137f713c39414325b5bd9b2a806940199/data_code/Fig_6.Rmd#L133
# https://github.com/sawers-rellan-labs/High-PC1-paper/blob/001409b137f713c39414325b5bd9b2a806940199/data_code/data/fig_2/GWAS_ID.tab
# https://github.com/sawers-rellan-labs/High-PC1-paper/blob/001409b137f713c39414325b5bd9b2a806940199/data_code/data/fig_2/SEED_GWAS_GID.tab
# https://github.com/sawers-rellan-labs/High-PC1-paper/blob/001409b137f713c39414325b5bd9b2a806940199/data_code/data/fig_2/germinate_SEED_GWAS_GBS_4022.tab
# https://github.com/sawers-rellan-labs/High-PC1-paper/blob/001409b137f713c39414325b5bd9b2a806940199/data_code/data/fig_6/zmpla12_merged_het0_AGPv3_phased.vcf
# 916 selected columns including 19 wild accessions, 815 assigned to the nine haplotypes below cumulative frequency 0.90, 801 with altitude. Distances checked on 11 SNPs.
# Adapt Barnes Fig_6.Rmd. Select by cumulative frequency, cut elevation into three classes, preserve frequency-scaled diameter and reuse the published topology with step counts checked by Hamming distance.
# Scoped visual reconstruction. The paper caption gives 1060, the code subset gives 916. Elevation uses the published accession table in place of the absent traits object. The tree is one of tied minimum networks.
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
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "HPC1_Fig6c"
w <- 136
h <- 64
axis_pt <- 8.4
key_pt <- 7.2
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,1,103),y=c(12,1,1),w=c(128,134,31),h=c(50,62,19))
make_plot <- function(folder) {
  n <- read_input(folder,"haplotypes.csv"); e <- read_input(folder,"links.csv")
  stopifnot(!anyDuplicated(n$id),!anyDuplicated(n$alleles), !anyDuplicated(e[c('start','end')]),
            nrow(n)==9,nrow(e)==8,all(n$id==as.character(as.roman(1:9))),all(n$count==rowSums(n[4:7])),
            all(n[4:7]>=0),all(n$count>n$unclassified),all(grepl("^s[01]{11}$",n$alleles)))
  z <- do.call(rbind,strsplit(n$alleles,""))
  from <- match(e$start,n$id); to <- match(e$end,n$id)
  stopifnot(all(rowSums(z[from,]!=z[to,])==e$steps),all(e$steps>0))
  pal <- c("#CF6170","#A8CF9A","#579EC9")
  with(page(),{
    x <- c(40,40,12.5,91,38,110,83,95,132)
    y <- c(14,38,36,46.5,59,38,38,57,48)
    rad <- n$count*.064
    for (k in seq_len(nrow(e))) {
      u <- from[k]; v <- to[k]; vx <- x[v]-x[u]; vy <- y[v]-y[u]
      length_mm <- sqrt(vx^2+vy^2); stopifnot(length_mm>rad[u]+rad[v]+1)
      seg(x[u],y[u],x[v],y[v],ink,.75)
      f <- (rad[u]+(length_mm-rad[u]-rad[v])*seq_len(e$steps[k])/(e$steps[k]+1))/length_mm
      put(circleGrob(X(x[u]+vx*f),Y(y[u]+vy*f),unit(.37,'mm'),gp=gpar(fill=ink,col=NA)))
    }
    for(k in seq_len(9)) {
      freq <- unlist(n[k,4:6]); cuts <- 2*pi*c(0,cumsum(freq)/sum(freq))
      for(j in which(freq>0)) {
        angle <- seq(cuts[j],cuts[j+1],length.out=201)
        put(polygonGrob(X(x[k]+rad[k]*c(0,sin(angle))),Y(y[k]+rad[k]*c(0,cos(angle))),
          gp=gpar(fill=pal[j],col=ink,lwd=.5,linejoin="round")))
      }
      put(circleGrob(X(x[k]),Y(y[k]),unit(rad[k],'mm'),gp=gpar(fill=NA,col=ink,lwd=.68)))
    }
    txt(c(46.1,54.3,22.4,87.6,41.2,126.8,77.1,87.9,132),
        c(11,28.8,29.9,47.4,59.1,28.9,33.8,57.3,52),n$id)
    txt(106,4.2,"Elevation (m)",key_pt,adj=0)
    gy <- c(8.5,12.8,17.1)
    box(106,gy-1.45,3.7,2.9,pal,ink,.4)
    txt(111.4,gy,c("0–1,000","1,000–2,000",">2,000"),key_pt,adj=0)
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
