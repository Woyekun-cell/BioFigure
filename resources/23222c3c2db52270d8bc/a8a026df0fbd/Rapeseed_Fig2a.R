# Li et al. | Nature Plants 2026 | Fig. 2a | 10.1038/s41477-025-02210-7
# https://www.nature.com/articles/s41477-025-02210-7/figures/2
# https://github.com/Ligl0226/proj_rapeseed/blob/496c770fd64819f026ff50d82142c1bfaeef8fed/Plot_Figures_Data_Code/Figure2a_data_code_plot/R82.CirclePlot.R#L180-L237
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41477-025-02210-7/MediaObjects/41477_2025_2210_MOESM5_ESM.xlsx
# R82.CirclePlot.R lines 21-185 read the chromosome sizes and six interval tables. KF and YL have 99 and 317 GWAS, 317 and 380 eQTL, 140 and 156 TWAS records after source filters.
# Keep circlize genomic initialization and stacked genomicRect calls for each pair. Move sector text and the paired site key to grid and align by the measured circlize angles.
# Intervals on the 19 assembled chromosomes only. Follow author exclusion of random TWAS scaffolds. Overlaps persist. No weighting or new association test.
# Requires Arial, ggplot2, grid, ragg, systemfonts, circlize, gridGraphics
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

stem <- "Rapeseed_Fig2a"
w <- 180
h <- 180
axis_pt <- 8.6
key_pt <- 7.2
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(12,1,59),y=c(12,1,63),w=c(156,178,62),h=c(156,178,54))

suppressPackageStartupMessages(library(circlize))
make_plot <- function(folder) {
  genome <- read_input(folder,"chromosomes.csv")
  hits <- read_input(folder,"intervals.csv")
  stopifnot(!anyDuplicated(genome$chr), !anyDuplicated(genome$display_order),
    !anyDuplicated(hits[c("track","site","source_index")]),
    all(hits$chr %in% genome$chr), all(hits$start <= hits$end),
    all(hits$start >= 1), all(hits$end <= genome$end[match(hits$chr,genome$chr)]))
  genome <- genome[order(genome$display_order),]
  n <- nrow(genome); ids <- genome$chr
  # BioFigure NPG-inspired colors for field sites, Marine Stress gold and Contrast teal for chromosomes.
  sites <- c(KF="#E64B35",YL="#3C5488")
  subgenome <- c(A="#E1C07A",C="#11A7A2")
  sg <- substr(ids,1,1)
  tracks <- c("GWAS","eQTL","TWAS")
  stopifnot(all(sg %in% names(subgenome)),setequal(hits$track,tracks),
            setequal(hits$site,names(sites)),all(table(hits$track,hits$site)>0))
  hits <- hits[order(hits$track,hits$site,hits$source_index),]
  geo <- new.env(parent=emptyenv())
  draw_tracks <- function(){
    par(mar=c(0,0,0,0),xaxs="i",yaxs="i",xpd=NA,lend="butt")
    circos.clear()
    on.exit(circos.clear())
    gaps <- rep(.67,n)
    # A slightly wider seam holds the three track numbers without masking a hit.
    seam <- match("C05",ids,nomatch=n)
    gaps[seam] <- 4.6
    gaps[sg != c(sg[-1],sg[1])] <- 1.65
    circos.par(start.degree=-gaps[n]/2, gap.after=gaps,
               cell.padding=c(0,0,0,0),track.margin=c(.006,.006),
               canvas.xlim=c(-1.15,1.15),canvas.ylim=c(-1.15,1.15))
    coord <- genome[,c("chr","start","end")]
    coord$chr <- factor(coord$chr,levels=ids)
    circos.genomicInitialize(coord,plotType=NULL)
    circos.genomicTrackPlotRegion(coord,ylim=c(0,1),track.height=.046,
        bg.col=unname(subgenome[sg]),bg.border="#58616A",bg.lwd=.36)
    for (k in rev(tracks)) {
      paired <- lapply(names(sites),function(s) {
        a <- hits[hits$track==k & hits$site==s,c("chr","start","end","source_index")]
        a
      })
      # Same stacked sub-tracks and data extents as R82.CirclePlot.R.
      circos.genomicTrack(paired,stack=TRUE,track.height=.139,
        bg.border="#78828B",bg.lwd=.36,
        panel.fun=function(region,value,...){
          i <- getI(...)
          circos.genomicRect(region,value,ytop=i+.5,ybottom=i-.5,
            col=sites[i],border=sites[i],lwd=.58,...)
        })
    }
    stopifnot(identical(as.character(get.all.sector.index()),ids))
    meta <- function(s,field,t=1) get.cell.meta.data(field,sector.index=s,track.index=t)
    geo$deg <- t(vapply(ids,meta,numeric(2),field="xplot"))
    geo$label <- mean(geo$deg[seam,2]-gaps[seam]/2)
    geo$cx <- grconvertX(0,"user","ndc")*w
    geo$cy <- (1-grconvertY(0,"user","ndc"))*h
    geo$r <- grconvertX(1,"user","ndc")*w-geo$cx
    geo$centers <- sapply(4:2,function(j)
      mean(c(meta(ids[1],"cell.top.radius",j),meta(ids[1],"cell.bottom.radius",j))))*geo$r
  }
  artwork <- grid.grabExpr({grid.newpage();gridGraphics::grid.echo(draw_tracks,newpage=FALSE)},
                           width=w/25.4,height=h/25.4)
  cx <- geo$cx; cy <- geo$cy; radius <- geo$r
  with(page(),{
    put(artwork)
    # Tangential labels are kept upright. Ticks are in Mb, with no repeated unit on each tick.
    polar <- function(deg,r,lab,pt,bold=FALSE,fg=ink){
      a <- deg*pi/180
      txt(cx+r*cos(a),cy-r*sin(a),lab,pt,angle=(deg%%180)-90,bold=bold,col=fg)
    }
    for (j in seq_along(ids)) {
      theta <- geo$deg[j,]
      polar(mean(theta),radius+7.1,ids[j],axis_pt,TRUE)
      len <- genome$end[j]/1e6
      ticks <- seq(0,len,by=5)
      degrees <- theta[1]+diff(theta)*ticks/len
      major <- ticks%%20==0
      ang <- degrees*pi/180; r0 <- radius
      r1 <- r0+ifelse(major,1.2,.62)
      seg(cx+r0*cos(ang),cy-r0*sin(ang),cx+r1*cos(ang),cy-r1*sin(ang),"#53616A",.4)
      use <- which(major & (len-ticks>2.7))
      for(z in use) polar(degrees[z],radius+3.0,ticks[z],key_pt,FALSE,"#495462")
    }
    for (j in 1:3)
      txt(cx+geo$centers[j]*cos(geo$label*pi/180),cy-geo$centers[j]*sin(geo$label*pi/180),
          j,axis_pt,bold=TRUE)
    # Compact center legend, with no chords.
    pair <- function(y,cols,labs){
      x <- cx+c(-22,2)
      box(x,y-1.4,3.8,2.8,unname(cols),"#666666",.24)
      txt(x+5.3,y,labs,key_pt,0)
    }
    pair(cy-17,sites,c("Kaifeng (KF)","Yangling (YL)"))
    for (j in 1:3) {
      yy <- cy+(j-2)*6.1
      txt(cx-13,yy,j,key_pt,bold=TRUE)
      txt(cx-9.2,yy,c("GWAS loci","eQTL hotspots","TWAS genes")[j],key_pt,0)
    }
    pair(cy+16,subgenome,c("A subgenome","C subgenome"))
    txt(cx,cy+23,"Position (Mb)",key_pt,col="#52606C")
    plot()
  })
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  # Use an in-memory device for circular layout measurements.
  grDevices::pdf(NULL)
  p <- tryCatch(make_plot(input), finally = invisible(grDevices::dev.off()))
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
