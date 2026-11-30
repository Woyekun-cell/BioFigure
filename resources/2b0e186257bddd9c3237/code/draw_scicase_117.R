#!/usr/bin/env Rscript
# SCICASE-117: exact archived simulated plotting values, independent BioFigure recipe.
# All values are SIMULATED; labels denote teaching examples, not study observations.
# No private or individual research data and no author source code are included.
# Run from any working directory: Rscript draw_scicase_117.R
# Optional output folder: --out-dir=/path/to/output
# Copyright (c) 2026 BioFigure contributors. MIT License; see LICENSE.txt.
required <- c('ggplot2','dplyr','ragg','systemfonts','ggpubr','ggh4x')
missing <- required[!vapply(required, requireNamespace, logical(1), quietly=TRUE)]
if (length(missing)) stop('Missing R packages: ', paste(missing,collapse=', '),call.=FALSE)
args <- commandArgs(trailingOnly=TRUE)
script_arg <- grep('^--file=',commandArgs(trailingOnly=FALSE),value=TRUE)
if (length(script_arg)!=1L) stop('Run this file with Rscript.',call.=FALSE)
script_dir <- dirname(normalizePath(sub('^--file=','',script_arg),mustWork=TRUE))
if (length(args)>1L || (length(args)==1L && !startsWith(args,'--out-dir=')))
  stop('Usage: Rscript draw_scicase_117.R [--out-dir=/path]',call.=FALSE)
out <- if (length(args)) sub('^--out-dir=','',args) else script_dir
if (!nzchar(out)) stop('Output directory must not be empty.',call.=FALSE)
dir.create(out,recursive=TRUE,showWarnings=FALSE)
out <- normalizePath(out,mustWork=TRUE)
d <- read.csv(file.path(script_dir,'SCICASE-117.csv'),check.names=FALSE,stringsAsFactors=FALSE)
png <- file.path(out,'SCICASE-117.png')
suppressPackageStartupMessages({library(ggplot2);library(dplyr)})
ct<-c('Exc','Inh','Ast','Oli','OPC','C/Immune','Vasc')
if (!identical(names(d),c('CellType','Compartment','rep','AT_content')) || nrow(d)!=630L ||
    anyNA(d) || any(!is.finite(d$AT_content)) || any(d$AT_content<0 | d$AT_content>1) ||
    !setequal(d$CellType,ct) || !setequal(d$Compartment,c('Active','Repressive')) ||
    any(table(d$CellType,d$Compartment)!=45L))
  stop('Expected 630 simulated records, 45 per compartment/cell-type combination.',call.=FALSE)
d$CellType<-factor(d$CellType,levels=ct)
resolved<-systemfonts::match_fonts('Arial')
if (systemfonts::font_info(path=resolved$path,index=resolved$index)$family[[1]]!='Arial')
  stop('Arial is required; font substitution is not allowed.',call.=FALSE)
font<-list(family='Arial')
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

base<-function(s=10)bf_theme(font,s)+theme(axis.line=element_line(colour='#333333',linewidth=.4),axis.ticks=element_line(colour='#333333',linewidth=.35),plot.margin=margin(3,4,3,4,'mm'))
p<-ggplot(d,aes(Compartment,AT_content,fill=Compartment))+geom_violin(width=.78,trim=FALSE,colour=NA)+stat_summary(fun.data=function(z)data.frame(y=median(z),ymin=quantile(z,.25),ymax=quantile(z,.75)),geom='linerange',colour='white',linewidth=.6)+stat_summary(fun=median,geom='point',colour='white',size=3)+ggpubr::stat_compare_means(comparisons=list(c('Active','Repressive')),method='wilcox.test',label='p.format',label.y=.715,size=2)+ggh4x::facet_wrap2(~CellType,nrow=1,scales='free_x',strip=ggh4x::strip_themed(background_x=ggh4x::elem_list_rect(fill=c('#159C37','#80C95D','#DF312B','#F5A143','#A5531A','#7D5684','#E5A4C0'))))+scale_fill_manual(values=c(Active='#EF9AC0',Repressive='#3154BA'))+coord_cartesian(ylim=c(.4,.73))+labs(x=NULL,y='AT content')+base(9)+theme(legend.position='bottom',strip.background=element_rect(fill='#F0F0F0',colour=NA),strip.text=element_text(size=7),axis.text.x=element_blank(),axis.ticks.x=element_blank(),panel.spacing=grid::unit(1.2,'mm'))
ragg::agg_png(png,width=210,height=100,units='mm',res=240,background='white')
print(p);invisible(dev.off())
message('SIMULATED: wrote ',basename(png),'; 210 x 100 mm, 240 dpi; Wilcoxon labels describe simulated values only.')
