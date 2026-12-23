# Schweiger et al. Nature (2026), Fig. 2a. DOI 10.1038/s41586-026-10901-0
# Run: Rscript chromosomes.R   (optional arguments: data_folder output_folder)
# R packages: ggplot2, grid, ragg, systemfonts. Install Arial before running.
# Table 3, Data: TwinsUK and SL, CO and NCO. T2T_reference_start is the
# alignment start of a read, not a breakpoint. Keep repeated positions.
# Author code: github.com/regevs/recombination/blob/main/notebooks/01_recombination_landscape_and_co_nco.ipynb
# tracks.csv stores the vector coordinates from figures/all_chroms.pdf.
# The original 1 Mb TRF/sdust mask was capped at 0.7 and quantized.
# pdf_gray is the actual fill (1 = white). No raw fraction is inferred.
# Only portions inside each T2T chromosome are drawn. Uncovered tails
# have no measured value. Two touching half-centromeres are preserved.
suppressPackageStartupMessages(library(ggplot2))
library(grid)
folder <- function() {
  opt <- grep("^--file=", commandArgs(FALSE), value=TRUE)
  if (length(opt)) dirname(normalizePath(sub("^--file=", "", opt[1]))) else getwd()
}
plot_tracks <- function(input=folder(), output=input) {
  w <- 136; h <- 100
  font <- "Arial"
  if (!any(systemfonts::system_fonts()$family == font)) stop("Install Arial to keep the original spacing.")
  e <- read.csv(file.path(input,"events.csv"), stringsAsFactors=FALSE)
  a <- read.csv(file.path(input,"tracks.csv"), stringsAsFactors=FALSE)
  # Fix layer order so shared anti-aliased borders are reproducible after sorting a CSV.
  a <- a[order(a$chr,a$layer,a$start_bp),]
  e <- e[order(e$chr,e$T2T_reference_start,e$event_type),]
  outline <- unique(a[c("chr","length_bp")])
  outline <- outline[order(outline$chr),]
  stopifnot(!anyDuplicated(outline$chr), identical(outline$chr,1:22),
            all(a$layer %in% c("mask","centromere","uncovered")),
            all(a$start_bp >= 0 & a$end_bp > a$start_bp & a$end_bp <= a$length_bp),
            all(e$chr %in% outline$chr), all(e$event_type %in% c("CO","NCO")),
            all(e$T2T_reference_start >= 0 & e$T2T_reference_start <= outline$length_bp[e$chr]))
  mask <- subset(a, layer=="mask")
  cent <- subset(a, layer=="centromere")
  stopifnot(all(is.finite(mask$pdf_gray)), all(mask$pdf_gray >= 0 & mask$pdf_gray <= 1),
            all(is.na(a$pdf_gray[a$layer!="mask"])))
  for (j in outline$chr) {
    b <- subset(a, chr==j & layer!="centromere")
    b <- b[order(b$start_bp),]
    stopifnot(b$start_bp[1]==0,tail(b$end_bp,1)==outline$length_bp[j],
              all(tail(b$start_bp,-1)==head(b$end_bp,-1)))
  }
  # Recolored categorical marks. Mask lightness is independent of these hues.
  ink <- "#182832"; key <- "#34404B"
  co <- "#007B83"; nco <- "#D54A35"; centro <- "#E1AB37"
  left <- 14; scale <- (w-left-3.5)/max(outline$length_bp)
  pitch <- (h-4.7)/22; half <- pitch*7/18
  mid <- function(i) h-2.35-(i-.5)*pitch
  stripe <- function(d) transform(d, x0=left+start_bp*scale, x1=left+end_bp*scale,
                                    y0=mid(chr)-half, y1=mid(chr)+half)
  mask <- stripe(mask); cent <- stripe(cent)
  mask$shade <- grey(mask$pdf_gray)
  # Half-millimetre rounded ends outside the linear genomic coordinate interval.
  path <- do.call(rbind,lapply(outline$chr,function(j) {
    u <- seq(0,1,length.out=21)
    right <- left+outline$length_bp[j]*scale
    x <- c(left,right+2.12*u*(1-u),left-2.12*u*(1-u))
    y <- c(1,1-2*u,2*u-1)*half+mid(j)
    data.frame(chr=j,x=x,y=y)
  }))
  e$x <- left + e$T2T_reference_start*scale
  e$edge <- mid(e$chr)+ifelse(e$event_type=="CO",half,-half)
  e$inner <- mid(e$chr)+ifelse(e$event_type=="CO",half/7,-half/7)
  tick <- function(k,colour,lw) geom_segment(data=e[e$event_type==k,],
    aes(x=x,xend=x,y=edge,yend=inner),colour=colour,linewidth=lw,lineend="butt",alpha=.98)
  p <- ggplot() +
    geom_rect(data=mask, aes(xmin=x0,xmax=x1,ymin=y0,ymax=y1,fill=shade),colour=NA) +
    scale_fill_identity() +
    geom_rect(data=cent,aes(xmin=x0,xmax=x1,ymin=y0,ymax=y1),
              fill=centro,colour=NA,alpha=.72) +
    tick("CO",co,.13) + tick("NCO",nco,.145) +
    geom_path(data=path,aes(x=x,y=y,group=chr),colour="#464F54",linewidth=.14,linejoin="round") +
    coord_cartesian(xlim=c(0,w),ylim=c(0,h),expand=FALSE) +
    theme_void() + theme(plot.margin=margin(0,0,0,0,"mm"), plot.background=element_rect(fill="white",colour=NA))
  # Reproduce Greys sampled over 0..0.7 and TwoSlopeNorm with midpoint 0.2.
  grey_key <- function(f) {
    u <- ifelse(f <= .2, f/.4, .5+(f-.2)/1.6)
    k <- floor(floor(u*256)*.7/255*256)
    grey(approx(seq(0,255,length.out=9),c(255,240,217,189,150,115,82,37,0),xout=k)$y/255)
  }
  mm <- function(x) unit(x,"mm")
  txt <- function(x,y,label,sz=7,just="left",col=key) grid.text(label,mm(x),mm(h-y),
    just=c(just,"centre"),gp=gpar(fontfamily=font,fontsize=sz,col=col))
  draw <- function() {
    print(p)
    txt(left-1.9,h-mid(1:22),paste("Chr.",1:22),8,"right",ink)
    x <- 105.2; y <- 24.4
    swatch <- function(x,y,c,label) {
      grid.segments(mm(x),mm(h-y),mm(x+3.6),mm(h-y),gp=gpar(col=c,lwd=1.4,lineend="butt"))
      txt(x+4.8,y,label)
    }
    swatch(x,y,co,"CO"); swatch(x+11.1,y,nco,"NCO")
    grid.rect(mm(x+1.8),mm(h-y-4.1),mm(3.6),mm(1.85),gp=gpar(fill=centro,col="#727579",lwd=.35))
    txt(x+4.8,y+4.1,"Centromere")
    x2 <- x+21.5; top <- y+11.8
    txt(x,y+9.2,"Fraction masked")
    # Same piecewise scale as the windows, stopping at the saturation limit.
    q <- seq(0,.8125,length.out=195)
    f <- ifelse(q<=.5,q*.4,.2+(q-.5)*1.6)
    xx <- x+(x2-x)*q/.8125
    grid.rect(mm(xx[-length(xx)]),mm(h-top),mm(diff(xx)+.01),mm(1.8),
              just=c("left","top"),gp=gpar(fill=grey_key(head(f,-1)),col=NA))
    grid.rect(mm(x),mm(h-top),mm(x2-x),mm(1.8),just=c("left","top"),
              gp=gpar(fill=NA,col="#73797C",lwd=.33))
    at <- x+(x2-x)*c(0,.5,.8125)/.8125
    grid.segments(mm(at),mm(h-top-1.8),mm(at),mm(h-top-2.45),gp=gpar(col=key,lwd=.45))
    txt(at,top+4.2,c("0","0.2","\u22650.7"),7,"centre")
  }
  dir.create(output,showWarnings=FALSE,recursive=TRUE)
  for (ext in c("png","pdf")) {
    file <- file.path(output,paste0("chromosomes.",ext))
    if(ext=="png") ragg::agg_png(file,width=w,height=h,units="mm",res=600,background="white")
    else if (capabilities("aqua")) quartz(type="pdf",file=file,width=w/25.4,height=h/25.4,family=font,bg="white")
    else cairo_pdf(file,width=w/25.4,height=h/25.4,family=font,bg="white")
    tryCatch(draw(),finally=dev.off())
  }
}
if (sys.nframe()==0) {
  args <- commandArgs(TRUE)
  do.call(plot_tracks,as.list(args))
}
