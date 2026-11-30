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

id<-'SCICASE-132';sites<-c('KEO','RAMAS','WHOTS','IMOS','MOVE3','Stratus','RAMAN','PRIATA');cols<-setNames(c('#07DDFB','#FB5454','#179DFC','#FC7C1F','#8484FC','#FCBC10','#2E3AFC','#E1D500'),sites)
d <- read.csv(file.path(inputs, "SCICASE-132.csv"), stringsAsFactors = FALSE)
t <- read.csv(file.path(inputs, "SCICASE-132_statistics.csv"), colClasses = "character", stringsAsFactors = FALSE)
d$site <- factor(d$site, levels = sites)
ps<-lapply(1:4,function(k){dd<-d|>mutate(x=.data[[paste0('x',k)]],y=.data[[paste0('y',k)]]);lims<-if(k==1)c(0,3) else if(k==2)c(-3,0) else c(0,80);p<-ggplot(dd,aes(x,y))+geom_abline(slope=1,intercept=0,linetype=2,linewidth=.4)+geom_point(aes(colour=site,size=depth),alpha=.85)+scale_colour_manual(values=cols)+scale_size_area(max_size=5.8,limits=c(0,1000),breaks=c(10,100,1000),labels=c('10 m','100 m','1,000 m'))+coord_cartesian(xlim=lims,ylim=lims,expand=FALSE)+labs(x=c('EHTA mooring (°C)','ELTA mooring (°C)','EHTA–AE mooring (%)','ELTA–CE mooring (%)')[k],y=c('EHTA WOD (°C)','ELTA WOD (°C)','EHTA–AE WOD (%)','ELTA–CE WOD (%)')[k],colour=NULL,size=NULL)+base(9)+theme(aspect.ratio=1,plot.margin=margin(4,4,4,4,'mm'))+guides(colour=guide_legend(nrow=2,order=1,override.aes=list(size=2.4,alpha=1)),size=guide_legend(nrow=1,order=2,override.aes=list(colour='#777777')))
 if(k>2)p<-p+geom_smooth(method='lm',formula=y~x+0,colour='black',fill='#B0B0B0',linewidth=.5)+ggpmisc::stat_poly_eq(aes(label=after_stat(paste(eq.label,adj.rr.label,sep='*", "*'))),formula=y~x+0,parse=TRUE,label.x='left',label.y='top',size=2.6,family='Arial')
 p})
p<-wrap_plots(ps,ncol=2,guides='collect')&theme(legend.position='bottom',legend.box='vertical',legend.text=element_text(family='Arial',size=9))

plot <- p
width_mm <- 180
height_mm <- 202.53

ragg::agg_png(file.path(out_dir, paste0(id, ".png")),
              width = width_mm, height = height_mm, units = "mm",
              res = 240, background = "white")
print(plot)
invisible(grDevices::dev.off())
