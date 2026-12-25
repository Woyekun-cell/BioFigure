# Chen et al. | Nature Genetics 2023 | 4a | 10.1038/s41588-023-01571-z
# https://www.nature.com/articles/s41588-023-01571-z/figures/4
# https://github.com/WWz33/Broomcorn-millet-pangenome-scripts/blob/afc54aba60dda775ed525da297ead202843201c4/5.Selective_sweep/whole_genome_plot.R
# https://pmc.ncbi.nlm.nih.gov/articles/PMC10703678/
# https://static-content.springer-cdn.net/esm/art%3A10.1038%2Fs41588-023-01571-z/MediaObjects/41588_2023_1571_MOESM3_ESM.xlsx
# https://github.com/WWz33/Broomcorn-millet-pangenome-scripts/blob/afc54aba60dda775ed525da297ead202843201c4/5.Selective_sweep/input.zip
# PDF vector coordinates for 1866 bars, reference guides and 524 highlighted regions, each region repeated on three axes. The two source S15 totals check the counts.
# Use the six Chen bar layers, chromosome order and axis limits. Reflect B. Carry the positions, heights and overlays read from the paper vector paths directly into separate grid layers.
# Display-scale recovery only. No inverse recovery of 20 kb windows, missing bars, genomic interval endpoints or tests. In crowded annotations gene-guide pairings are by published display order.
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

stem <- "Millet_Fig4a"
w <- 183
h <- 105
axis_pt <- 7.15
key_pt <- 6.1
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(14,1,2),y=c(17,1,19),w=c(165,180,11),h=c(71,103,67))

# Spread only the outside label anchors. The bar and guide coordinates stay fixed.
slots <- function(x, gap=3.02, lo=15, hi=174) {
  step <- gap*(seq_along(x)-1L)
  if (max(step) > hi-lo) stop("Need a wider annotation lane.")
  pmin(hi-max(step),pmax(lo,stats::isoreg(x-step)$yf))+step
}
make_plot <- function(folder) {
  a <- read_input(folder,"signals.csv")
  marks <- read_input(folder,"annotations.csv")
  cap <- c(XPCLR=40, PiRatio=16, FST=1)
  colors <- c(XPCLR="#295F94", PiRatio="#008479", FST="#84467C")
  stopifnot(!anyDuplicated(a[c("metric","subgenome","left_fraction","right_fraction")]),
     all(a$metric %in% names(cap)),all(a$subgenome %in% c("A","B")),
     all(a$value_from_pdf>=0 & a$value_from_pdf<=cap[a$metric]),
     all(a$left_fraction>=0 & a$right_fraction<=1 & a$left_fraction<a$right_fraction),
     all(marks$feature %in% c("guide","chromosome","sweep")))
  L <- 14.4; R <- 179.6; half <- 10.36
  Xpos <- function(x) L+(R-L)*x
  mid <- c(29.5,52.5,75.5)
  with(page(), {
    for (i in seq_along(cap)) {
      method <- names(cap)[i]; y <- mid[i]
      for (grp in c("A","B")) {
        direction <- if(grp=="A") -1 else 1
        zero <- y + direction*.095
        upper <- min(zero,zero+half*direction)
        data <- a[a$metric==method & a$subgenome==grp,]
        z <- marks[marks$metric==method & marks$subgenome==grp,]
        chr <- z[z$feature=="chromosome",]
        stops <- z[z$feature=="sweep",]
        genes <- z[z$feature=="guide",]
        stopifnot(nrow(chr)>0, all(diff(chr$left_fraction)>0), nrow(data)>0)
        height <- data$value_from_pdf*half/cap[i]
        box(Xpos(data$left_fraction),if(grp=="A") zero-height else zero,
            (data$right_fraction-data$left_fraction)*(R-L),height,colors[i])
        # The original red bands can be narrower than a printer dot. Use a centred hairline floor.
        span <- pmax(.046,(stops$right_fraction-stops$left_fraction)*(R-L))
        box(Xpos((stops$left_fraction+stops$right_fraction)/2)-span/2,upper,span,half,"#E14C3647")
        xx <- Xpos(genes$left_fraction)
        seg(xx,upper,xx,upper+half,"#243543BB",.31,"22")
        edges <- Xpos(chr$left_fraction[-1])
        seg(edges,upper,edges,upper+half,"#435261",.47)
        box(L,upper,R-L,half,NA,"#364552",.49)
        edge <- zero+half*direction
        txt(L-1.25,edge-.53*direction,as.character(cap[i]),axis_pt,1)
        if ((i==1 && grp=="A") || (i==3 && grp=="B")) {
          # Dedicated chromosome row between the fan of leaders and the graph.
          points <- genes[!is.na(genes$label),]
          points <- points[order(points$left_fraction),]
          start <- Xpos(points$left_fraction)
          anchor <- if (grp=="A") slots(start,3.01,L+1,R-7) else slots(start,3.08,L+2,R-1)
          ylab <- edge+direction*7.7
          seg(start,edge,start,edge+direction*3.83,"#465667",.42)
          seg(start,edge+direction*3.83,anchor,ylab-direction*1,"#5A6877",.36)
          txt(anchor,ylab,points$label,pt=key_pt,adj=if(grp=="A") 0 else 1,angle=54,italic=TRUE)
          centres <- Xpos((chr$left_fraction+chr$right_fraction)/2)
          # Move the chromosome name within its own interval if a guide passes nearby.
          for (j in seq_along(centres)) {
            room <- seq(Xpos(chr$left_fraction[j])+3.86,Xpos(chr$right_fraction[j])-3.86,length.out=64)
            opts <- room[vapply(room,function(x)min(abs(x-start))>=3.72,logical(1))]
            if (length(opts)) centres[j] <- opts[which.min(abs(opts-centres[j]))]
          }
          box(centres-3.76,edge+direction*2.20-1.25,7.52,2.50,"white")
          txt(centres,edge+direction*2.20,chr$label,6.85)
        }
      }
      txt(L-1.25,y,"0",axis_pt,1)
      txt(7.7,y+c(-5.45,5.45),c("A","B"),6.6,bold=TRUE,col="#526472")
      if (i<3) txt(3.1,y,c("XP-CLR","π (wild/cultivar)")[i],7.75,angle=90)
      else {
        txt(2.95,y+1.49,"F",8.15,angle=90,italic=TRUE)
        txt(3.65,y-.87,"ST",key_pt,angle=90)
      }
    }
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
