#!/usr/bin/env Rscript
# Historical BioFigure method example. All data are simulated.
# Keep the two CSVs beside this script. Run Rscript --vanilla script.R [output directory].
suppressPackageStartupMessages({library(ggplot2); library(dplyr); library(patchwork)})
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) <= 1L)
out_dir <- if (length(args)) args[[1L]] else "."
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
script_file <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
stopifnot(length(script_file) == 1L)
inputs <- dirname(normalizePath(script_file, mustWork = TRUE))
font <- list(family = "Arial")
if (!"Arial" %in% systemfonts::system_fonts()$family) stop("This figure needs Arial.")
bf_theme <- function(font, size=7) {
  ggplot2::theme_classic(base_size=size,base_family=font$family) +
    ggplot2::theme(text=ggplot2::element_text(family=font$family,colour='black',face='plain'),
      axis.text=ggplot2::element_text(size=size,colour='black'),
      axis.title=ggplot2::element_text(size=size),
      axis.line=ggplot2::element_line(linewidth=.3),
      axis.ticks=ggplot2::element_line(linewidth=.3),
      axis.ticks.length=grid::unit(1,'mm'),
      panel.background=ggplot2::element_rect(fill='white',colour=NA),
      plot.background=ggplot2::element_rect(fill='white',colour=NA),
      legend.background=ggplot2::element_rect(fill='white',colour=NA),
      legend.key=ggplot2::element_rect(fill='white',colour=NA),
      legend.position='right',legend.text=ggplot2::element_text(size=size),
      legend.title=ggplot2::element_text(size=size,face='plain'),
      legend.key.size=grid::unit(3,'mm'),
      strip.background=ggplot2::element_blank(),
      strip.text=ggplot2::element_text(size=size,face='plain'),
      plot.margin=ggplot2::margin(3,3,3,3,unit='mm'))
}

base <- function(size=10) bf_theme(font,size)+theme(axis.line=element_line(colour='black',linewidth=.45),axis.ticks=element_line(colour='black',linewidth=.4),plot.margin=margin(5,5,5,5,'mm'))
pfmt <- function(p)ifelse(p<.001,'P < 0.001',sprintf('P = %.3f',p))
brackets <- function(p,tab,size=3.5){
 p+geom_segment(data=tab,aes(x=x1,xend=x2,y=y,yend=y),inherit.aes=FALSE,linewidth=.4)+geom_text(data=tab,aes(x=(x1+x2)/2,y=y,label=label),vjust=-.5,inherit.aes=FALSE,size=size,family='Arial')
}

id<-'SCICASE-115';panel_names<-c('Genome-wide\n(all ages)','Very ancient\n(>473 mya)','Ancient\n(111–473 mya)','Recent/very recent\n(0–111 mya)');col<-c('#888888','#0EACC9','#A184BC','#E57164');ylim<-c(.5,.4,.4,1.5)
d <- read.csv(file.path(inputs, "SCICASE-115.csv"), stringsAsFactors = FALSE)
t <- read.csv(file.path(inputs, "SCICASE-115_statistics.csv"), colClasses = "character", stringsAsFactors = FALSE)
t$q <- as.numeric(t$q)
ps<-lapply(1:4,function(i){dd<-filter(d,panel==panel_names[i])|>mutate(type=factor(type,levels=c('Reference','Specialized\nfor diapause')));gr<-grid::rasterGrob(matrix(grDevices::colorRampPalette(c('#FFFFFF',c('#C4C4C4','#B1D8E7','#C8B4D7','#F7B78B')[i]))(256),ncol=1),width=grid::unit(1,'npc'),height=grid::unit(1,'npc'),interpolate=TRUE)
 ggplot(dd,aes(type,value,fill=type))+annotation_custom(gr,xmin=-Inf,xmax=Inf,ymin=-Inf,ymax=Inf)+geom_boxplot(width=.62,outlier.shape=NA,linewidth=.45)+annotate('text',x=1.5,y=ylim[i]*.91,label=sub('P','q',pfmt(t$q[i])),family='Arial',size=3.3)+scale_fill_manual(values=c('#969696',if(i==1)'#427BAC' else col[i]))+scale_y_continuous(expand=c(0,0),breaks=seq(0,ylim[i],by=if(i==1).1 else if(i==4).5 else .1))+coord_cartesian(ylim=c(0,ylim[i]))+labs(x=NULL,y='dN/dS between paralogs',title=gsub('\n','<br>',panel_names[i]))+base(10)+theme(legend.position='none',axis.text.x=element_text(angle=45,hjust=1),plot.title=ggtext::element_textbox_simple(fill=col[i],colour='white',halign=.5,size=10,family='Arial',padding=margin(3,2,3,2)),plot.margin=margin(3,2,3,2,'mm'))})

plot <- wrap_plots(ps,nrow=1)
width_mm <- 220
height_mm <- 135.3

ragg::agg_png(file.path(out_dir, paste0(id, ".png")),
              width = width_mm, height = height_mm, units = "mm",
              res = 240, background = "white")
print(plot)
invisible(grDevices::dev.off())
