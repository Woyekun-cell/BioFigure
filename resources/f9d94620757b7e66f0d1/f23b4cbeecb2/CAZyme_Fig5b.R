# Raja-Kumar et al., Nature Microbiology (2026), Fig. 5b. DOI 10.1038/s41564-026-02492-3
# Rscript CAZyme_Fig5b.R    |    ggplot2 >= 3.5, igraph >= 2.0, systemfonts, ragg, Arial
# https://github.com/arpankbasak/Plecuc1_Repo/blob/619a6954a6bb8be65f3da96ccec854f87ef98bb9/Transcriptome_analysis/post_processing/scripts/Network_analysis_comprehensive.R
# ATB = authors' "all" group. Inputs derived by running author sections 9-182,
# 197-287, 352-373, 402-415, 432-487, 495-512 and 685-941 with renamed igraph calls.
# Family step: all column in LFC_CAZyname_table. Source bins each of the three
# host means (round, floor and cap per lines 356-364), averages and rounds.
# It is a display class, distinct from the unbinned family mean. No new tests.
# Substrate step is the rounded author class. Grey denotes context.
# Edges are putative annotation links, not measured activity. The original
# suffix rule (line 229) maps GH5_16 to GH56. Kept for figure fidelity only.
# source_family_key records that mapping. Check parent IDs before any reuse.
# Author points in network_all_2.pdf are retained in author_x_pt / author_y_pt.
# Plot coordinates in mm from upper left allow local separation of crowded hubs.
# All 19 isolates remain in nodes.csv but do not occur in the published crop.
# The journal labels GH55_2 as GH55. Labels are not join keys.

# Run with Rscript from any directory. Optional arguments: data directory, output directory.
suppressPackageStartupMessages(library(ggplot2))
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

stem <- "CAZyme_Fig5b"
w <- 180
h <- 170

# Both plot and legend use circles with physical radii and true squares.
glyphs <- function(x, y, r, square, fill, border, stroke) {
  do.call(rbind, lapply(seq_along(x), function(i) {
    theta <- if (square[i]) (1:4-.5)*pi/2 else (1:64)*pi/32
    z <- if (square[i]) r[i]*sqrt(2) else r[i]
    data.frame(g=i, x=x[i]+cos(theta)*z, y=y[i]+sin(theta)*z,
               fill=fill[i], edge=border[i], lw=stroke[i])
  }))
}

make_plot <- function(input) {
  n <- read_input(input, "nodes.csv")
  e <- read_input(input, "edges.csv")
  n <- n[order(n$id,method="radix"),]
  e <- e[order(e$family,e$substrate,method="radix"),]
  fam <- n$role=="family"
  stopifnot(!anyNA(n$id),!anyDuplicated(n$id),all(n$role %in% c("family","substrate")),
            !anyDuplicated(e[c("family","substrate")]),all(e$family %in% n$id[fam]),
            all(e$substrate %in% n$id[!fam]),all(n$in_panel==(n$degree>0)),
            all(n$size_igraph==ifelse(fam,ifelse(n$atb_focus,n$family_step+1,1),8)))
  # Same biadjacency construction, unweighted betweenness and width as the source.
  links <- matrix(0, sum(fam), sum(!fam), dimnames=list(n$id[fam],n$id[!fam]))
  links[cbind(match(e$family,rownames(links)), match(e$substrate,colnames(links)))] <- 1
  net <- igraph::graph_from_biadjacency_matrix(links,directed=FALSE,mode="total")
  ends <- igraph::ends(net,igraph::E(net))
  edge_key <- function(x,y) paste(x,y,sep=":")
  ix <- match(edge_key(e$family,e$substrate),edge_key(ends[,1],ends[,2]))
  b <- igraph::edge_betweenness(net,directed=FALSE,weights=NA)[ix]
  stopifnot(all(igraph::degree(net)[n$id]==n$degree),all(abs(e$betweenness-b)<1e-6),
            all(e$width_igraph==round(b/160)+1))
  n <- n[n$in_panel,]
  sub <- n$role=="substrate"
  lab <- n[!is.na(n$label),]
  stopifnot(!anyNA(n[c("x_mm","y_mm")]),!anyNA(lab[c("label_x_mm","label_y_mm","hjust")]),
            all(n$size_igraph %in% 1:8),all(n$substrate_step[sub & n$atb_focus] %in% 3:4))
  # Tints between NPG-inspired green and Marine Stress navy, NPG coral squares.
  sea <- grDevices::colorRampPalette(c("#BFDDD9","#00A087","#244C66"),space="Lab")(8)
  coral <- c("#F39B7F","#E64B35")
  grey <- "#D4DEDF"
  fill <- ifelse(!n$atb_focus,grey,ifelse(sub,coral[match(n$substrate_step, c(3,4))],sea[n$size_igraph]))
  stopifnot(!anyNA(fill),all(fill[sub & n$atb_focus & n$substrate_step==3]==coral[1]),
            all(fill[sub & n$atb_focus & n$substrate_step==4]==coral[2]))
  r <- ifelse(sub,3.22,n$size_igraph*.425)
  border <- ifelse(n$atb_focus,ifelse(sub,"#67392E","#233C48"),"#9AAEB2")
  stroke <- ifelse(sub,.15,ifelse(n$atb_focus,.10+.13*n$atb_ratio,.05))
  pts <- glyphs(n$x_mm,n$y_mm,r,sub,fill,border,stroke)

  # The source uses edge.curved=.125. Keep that arc where possible.
  # bend_mm stores the signed mid-arc offset to clear neighboring marks.
  a <- match(e$family,n$id); z <- match(e$substrate,n$id)
  dx <- n$x_mm[z]-n$x_mm[a]; dy <- n$y_mm[z]-n$y_mm[a]
  len <- sqrt(dx^2+dy^2)
  stopifnot(all(len>r[a]+r[z]))
  x0 <- n$x_mm[a]+dx*r[a]/len; y0 <- n$y_mm[a]+dy*r[a]/len
  x1 <- n$x_mm[z]-dx*r[z]/pmax(abs(dx),abs(dy))
  y1 <- n$y_mm[z]-dy*r[z]/pmax(abs(dx),abs(dy))
  path <- do.call(rbind,lapply(order(n$size_igraph[a]),function(j) {
    t <- seq(0,1,length.out=32)
    turn <- 4*e$bend_mm[j]*t*(1-t)/sqrt((x1[j]-x0[j])^2+(y1[j]-y0[j])^2)
    data.frame(g=j,x=x0[j]+(x1[j]-x0[j])*t-(y1[j]-y0[j])*turn,
               y=y0[j]+(y1[j]-y0[j])*t+(x1[j]-x0[j])*turn,
               col=fill[a[j]],lw=.29*e$width_igraph[j],
               opacity=if (n$atb_focus[a[j]]) .68 else .62)
  }))
  # Single key in the unoccupied upper left. Values denote plotted bins.
  k <- glyphs(c(32,43,54,32,43,54),c(16,16,16,27,27,27),
              c(.425*c(3,5,8),1.5,1.5,1.5),rep(c(FALSE,TRUE),each=3),
              c(sea[c(3,5,8)],coral,grey),c(rep("#233C48",3),rep("#67392E",2),"#9AAEB2"),rep(.15,6))
  key <- data.frame(x=c(7,43,7,7,32,43,54,32,43,54),
                    y=c(8,8,16,27,21.4,21.4,21.4,31,31,31),
                    text=c("ATB","log2FC class","CAZy family","Substrate","2","4","7","3","4","Other"),
                    hj=c(0,.5,0,0,rep(.5,6)))
  lab$label[lab$id=="arabinogalactan.protein"] <- "Arabinogalactan\nprotein"
  lab$face <- ifelse(lab$role=="substrate","bold","plain")
  # Measure each label in the target face. Leave narrow breaks where lines meet text.
  dims <- do.call(rbind,lapply(seq_len(nrow(lab)),function(i) {
    lines <- strsplit(lab$label[i],"\n",fixed=TRUE)[[1]]
    width <- max(systemfonts::string_width(lines,family=font,
                 weight=if(lab$face[i]=="bold") "bold" else "normal",size=8,res=720))*25.4/720
    x <- lab$label_x_mm[i]-lab$hjust[i]*width
    y <- lab$label_y_mm[i]
    data.frame(l=x-.23,u=x+width+.23,t=y-length(lines)*1.45,b=y+length(lines)*1.45)
  }))
  for (i in seq_len(nrow(dims))) {
    d <- dims[i,]
    stopifnot(d$l>0,d$u<w,d$t>0,d$b<h,
      sum(dims$l<d$u & dims$u>d$l & dims$t<d$b & dims$b>d$t)==1,
      all(pmax(0,d$l-n$x_mm,n$x_mm-d$u)^2+pmax(0,d$t-n$y_mm,n$y_mm-d$b)^2>r^2))
  }
  # Split the two-line clearance, so paths remain visible next to "protein".
  j <- which(lab$id=="arabinogalactan.protein")
  if (length(j)==1L) {
    bottom <- dims[j,]
    bottom$t <- dims$b[j] <- lab$label_y_mm[j]
    half <- systemfonts::string_width("protein",family=font,weight="bold",size=8,res=720)*25.4/1440+.23
    bottom$l <- lab$label_x_mm[j]-half
    bottom$u <- lab$label_x_mm[j]+half
    dims <- rbind(dims,bottom)
  }
  layer <- function(x) geom_polygon(data=x,aes(x=x,y=y,group=g,fill=fill,colour=edge,
                                         linewidth=lw),linejoin="round")
  ggplot() +
    geom_path(data=path,aes(x=x,y=y,group=g,colour=col,alpha=opacity,linewidth=lw),
              lineend="round",linejoin="round") +
    geom_rect(data=dims,aes(xmin=l,xmax=u,ymin=t,ymax=b),fill="white",colour=NA) +
    layer(pts) + layer(k) +
    geom_text(data=lab,aes(x=label_x_mm,y=label_y_mm,label=label,hjust=hjust,fontface=face),
              family=font,size=8,size.unit="pt",lineheight=.96,colour=ink) +
    geom_text(data=key,aes(x=x,y=y,label=text,hjust=hj),family=font,size=7,size.unit="pt",colour=ink) +
    scale_x_continuous(limits=c(0,w),expand=c(0,0)) +
    scale_y_reverse(limits=c(h,0),expand=c(0,0)) +
    scale_colour_identity()+scale_fill_identity()+scale_linewidth_identity()+scale_alpha_identity()+
    theme_void(base_family=font,base_size=8) +
    theme(plot.margin=margin(0,0,0,0,"mm"),plot.background=element_rect(fill="white",colour=NA))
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
