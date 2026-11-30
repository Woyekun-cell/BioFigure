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

id <- 'SCICASE-133'
d <- read.csv(file.path(inputs, "SCICASE-133.csv"), stringsAsFactors = FALSE)
t <- read.csv(file.path(inputs, "SCICASE-133_statistics.csv"), colClasses = "character", stringsAsFactors = FALSE)
n <- nrow(d)
ct <- list(estimate = as.numeric(t$r), p.value = as.numeric(t$p))
p<-ggplot(d,aes(x,y))+geom_smooth(method='lm',formula=y~x,colour='black',fill='#A5A5A5',linewidth=.45)+geom_hline(yintercept=0,linetype=2,linewidth=.3)+geom_vline(xintercept=0,linetype=2,linewidth=.3)+geom_point(aes(colour=cell),size=2.3)+ggrepel::geom_text_repel(aes(label=label),family='Arial',size=3,seed=133,max.overlaps=Inf,force=2,box.padding=.65,point.padding=.5,min.segment.length=0,segment.size=.3,xlim=c(-98,85),ylim=c(-.47,.53))+annotate('text',x=-94,y=.53,label=sprintf('r = %.2f\nP = %.2g',ct$estimate,ct$p.value),family='Arial',size=3.5,hjust=0,vjust=1)+scale_colour_manual(values=setNames(grDevices::hcl.colors(n,'Dynamic'),sort(d$cell)))+scale_x_continuous(breaks=c(-50,0,50))+scale_y_continuous(breaks=seq(-.5,.5,.25))+coord_cartesian(xlim=c(-102,90),ylim=c(-.52,.56),expand=FALSE,clip='off')+labs(x='Tumor enrichment',y='Indicates better response (Ti)')+base(11)+theme(legend.position='none',plot.margin=margin(7,7,22,24,'mm'),axis.title.x=element_text(margin=margin(t=46)),axis.title.y=element_text(margin=margin(r=44)))
p<-p+annotate('segment',x=0,xend=-102,y=-.6,yend=-.6,colour='#43AAE8',linewidth=.45,arrow=grid::arrow(length=grid::unit(1.7,'mm'),type='closed'))+annotate('segment',x=0,xend=90,y=-.6,yend=-.6,colour='#7827A1',linewidth=.45,arrow=grid::arrow(length=grid::unit(1.7,'mm'),type='closed'))+annotate('text',x=c(-53,47),y=-.66,label=c('Enriched in normal','Enriched in tumor'),family='Arial',size=3.2)+annotate('segment',x=-125,xend=-125,y=0,yend=.54,colour='#7827A1',linewidth=.45,arrow=grid::arrow(length=grid::unit(1.7,'mm'),type='closed'))+annotate('segment',x=-125,xend=-125,y=0,yend=-.5,colour='#43AAE8',linewidth=.45,arrow=grid::arrow(length=grid::unit(1.7,'mm'),type='closed'))+annotate('text',x=-134,y=c(.27,-.25),label=c('Greater increase','Greater decrease'),family='Arial',angle=90,size=3.2)

plot <- p
width_mm <- 180
height_mm <- 167

ragg::agg_png(file.path(out_dir, paste0(id, ".png")),
              width = width_mm, height = height_mm, units = "mm",
              res = 240, background = "white")
print(plot)
invisible(grDevices::dev.off())
