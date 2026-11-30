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

id<-'SCICASE-120';groups<-c('SARS-CoV-2','SARS-CoV-2 Delta','SARS-CoV-2 Beta','SARS-CoV-2 Mu','SARS-CoV-2 Omicron BA.1','SARS-CoV-2 Omicron BA.2','Bat CoV BANAL-52','Pangolin CoV GD-1','Bat CoV RaTG13','Pangolin CoV GX-P5L','SARS-CoV-1');means<-c(2.6,2.5,2.4,2.5,1.8,1.9,2.55,2.5,2.35,2.1,1.4)
d <- read.csv(file.path(inputs, "SCICASE-120.csv"), stringsAsFactors = FALSE)
t <- read.csv(file.path(inputs, "SCICASE-120_statistics.csv"), colClasses = "character", stringsAsFactors = FALSE)
d$group <- factor(d$group, levels = groups)
for (column in c("x1", "x2", "y")) t[[column]] <- as.numeric(t[[column]])
cols<-c('#B09AC9','#2AC4F4','#7ACED6','#B09AC9','#F9AF8B','#F48D8E','#2C165A','#3364AF','#ED1D23','#007C8A','#F16221');edges<-c('#2C165A','#3364AF','#007C8A','#2C165A','#F16221','#EB1C22','#B09AC9','#2AC4F4','#F58E8F','#7ACED6','#F8AB85')
s<-d|>group_by(group)|>summarise(arithmetic_mean=mean(value),top=max(log_value),.groups='drop')
p<-ggplot(d,aes(group,log_value))+geom_boxplot(aes(colour=group),width=.4,linewidth=.3,outlier.shape=NA)+ggbeeswarm::geom_quasirandom(aes(fill=group,colour=group),width=.16,shape=21,size=.8,stroke=.2)+geom_text(data=s,aes(y=top+.12,label=sprintf('%.1f',arithmetic_mean)),size=3,family='Arial')+scale_fill_manual(values=setNames(cols,groups))+scale_colour_manual(values=setNames(edges,groups))+scale_y_continuous(limits=c(0,5.3),breaks=0:5,expand=c(0,0))+labs(x=NULL,y='sVNT (log10 NT50)')+base(10)+theme(legend.position='none',axis.text.x=element_text(angle=90,hjust=1,vjust=.5))

plot <- brackets(p,t,3)
width_mm <- 180
height_mm <- 195.12

ragg::agg_png(file.path(out_dir, paste0(id, ".png")),
              width = width_mm, height = height_mm, units = "mm",
              res = 240, background = "white")
print(plot)
invisible(grDevices::dev.off())
