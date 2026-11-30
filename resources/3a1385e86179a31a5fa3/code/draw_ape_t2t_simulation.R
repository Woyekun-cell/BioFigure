#!/usr/bin/env Rscript
# BioFigure: selected genomic identity and methylation structures, SIMULATED.
# Structure reference: Yoo et al., Nature (2025), Fig. 7b;
# https://doi.org/10.1038/s41586-025-08816-3
# These five tables are the exact seed-20261002 synthetic plotting inputs.
# They contain no author biological measurements or private individual data.
# The eight profiles are simulated curves, not biological replicates.
# Run from any working directory: Rscript draw_ape_t2t_simulation.R
# Optional: Rscript draw_ape_t2t_simulation.R --out-dir=/path/to/output
# Uses the adjacent five CSV files; writes one PDF and one PNG.
# Copyright (c) 2026 BioFigure contributors. MIT License; see LICENSE.txt.

required <- c("ggplot2", "cowplot", "ragg", "systemfonts", "RColorBrewer")
missing <- required[!vapply(required, requireNamespace, logical(1), quietly=TRUE)]
if (length(missing)) stop("Missing R packages: ", paste(missing, collapse=", "), call.=FALSE)
suppressPackageStartupMessages({library(ggplot2); library(cowplot)})
options(warn=2)
args <- commandArgs(trailingOnly=TRUE)
script_arg <- grep("^--file=", commandArgs(trailingOnly=FALSE), value=TRUE)
if (length(script_arg)!=1L) stop("Run this file with Rscript.", call.=FALSE)
script_dir <- dirname(normalizePath(sub("^--file=", "", script_arg), mustWork=TRUE))
if (length(args)>1L || (length(args)==1L && !startsWith(args, "--out-dir=")))
  stop("Usage: Rscript draw_ape_t2t_simulation.R [--out-dir=/path]", call.=FALSE)
out_dir <- if (length(args)) sub("^--out-dir=", "", args) else script_dir
if (!nzchar(out_dir)) stop("Output directory must not be empty.", call.=FALSE)
dir.create(out_dir, recursive=TRUE, showWarnings=FALSE)
out_dir <- normalizePath(out_dir, mustWork=TRUE)
files <- c("identity", "annotation", "spacer_features", "cpg_summary", "cpg_profiles")
paths <- file.path(script_dir, paste0(files, ".csv"))
if (!all(file.exists(paths))) stop("Keep all five CSV files beside this script.", call.=FALSE)
data <- setNames(lapply(paths, read.csv, check.names=FALSE, stringsAsFactors=FALSE), files)
required_columns <- list(identity=c("i","j","query_start","query_end","reference_start","reference_end","identity","aligned"),
  annotation=c("start","end","annotation"), spacer_features=c("start","end","type"),
  cpg_summary=c("position_kb","mean","SD"), cpg_profiles=c("position_kb","profile","percent"))
for (name in files) if (!identical(names(data[[name]]), required_columns[[name]]))
  stop("Unexpected columns in ", name, ".csv", call.=FALSE)
if (!identical(vapply(data, nrow, integer(1)), setNames(c(125250L,3L,75L,601L,4808L), files)))
  stop("This fixed simulation expects the original five table sizes.", call.=FALSE)
id <- data$identity; profiles <- data$cpg_profiles; summary <- data$cpg_summary
if (!is.logical(id$aligned) || anyNA(id$aligned) || any(id$j<id$i) ||
    anyDuplicated(paste(id$i,id$j)) || any(!is.finite(id$identity[id$aligned])) ||
    any(id$identity[id$aligned]<0 | id$identity[id$aligned]>100))
  stop("Invalid triangular identity simulation.", call.=FALSE)
if (length(unique(profiles$profile))!=8L || anyNA(profiles) ||
    any(profiles$percent<0 | profiles$percent>100))
  stop("Invalid synthetic methylation profiles.", call.=FALSE)
check_mean <- aggregate(percent~position_kb, profiles, mean)
check_sd <- aggregate(percent~position_kb, profiles, sd)
if (!isTRUE(all.equal(check_mean$position_kb, summary$position_kb)) ||
    !isTRUE(all.equal(check_mean$percent, summary$mean, tolerance=1e-12)) ||
    !isTRUE(all.equal(check_sd$percent, summary$SD, tolerance=1e-12)))
  stop("CpG summary does not match the eight stored synthetic profiles.", call.=FALSE)

font <- systemfonts::match_fonts("Arial")
font_info <- systemfonts::font_info(path=font$path, index=font$index)
if (font_info$family[[1]]!="Arial") stop("Arial is required; font substitution is not allowed.", call.=FALSE)
font <- list(family="Arial")
# Retain the archived BioFigure theme so this portable replay preserves the view.
base_theme <- theme_classic(base_size=7,base_family="Arial") +
  theme(text=element_text(family="Arial",colour="black",face="plain"),
    axis.text=element_text(size=7,colour="black"),axis.title=element_text(size=7),
    axis.line=element_line(linewidth=.3),axis.ticks=element_line(linewidth=.3),
    axis.ticks.length=grid::unit(1,"mm"),panel.background=element_rect(fill="white",colour=NA),
    plot.background=element_rect(fill="white",colour=NA),legend.background=element_rect(fill="white",colour=NA),
    legend.key=element_rect(fill="white",colour=NA),legend.position="right",legend.text=element_text(size=7),
    legend.title=element_text(size=7,face="plain"),legend.key.size=grid::unit(3,"mm"),
    strip.background=element_blank(),strip.text=element_text(size=7,face="plain"),
    plot.margin=margin(1.5,1.5,1.5,1.5,"mm"))
theme_set(base_theme)
read <- function(name) data[[name]]
width <- 183; height <- 152; dpi <- 300
cowplot::set_null_device("agg")
# The historical assembly measured components on this scratch canvas.
measurement_file <- tempfile(fileext=".png")
ragg::agg_png(measurement_file,width=183,height=168,units="mm",res=dpi,background="white")

blank<-theme_void(base_family='Arial',base_size=7)
label<-function(p,text,x=.02,y=.97,size=8) p+draw_label(text,x=x,y=y,hjust=0,vjust=1,fontfamily='Arial',size=size)
d<-read('identity'); d<-d[d$aligned,];step<-(d$query_end[1]-d$query_start[1])/1e6
midq<-(d$query_start+d$query_end)/2e6;midr<-(d$reference_start+d$reference_end)/2e6
x<-(midq+midr)/2;y<-(midr-midq)/2
pol<-data.frame(x=as.vector(rbind(x-step/2,x,x+step/2,x)),y=as.vector(rbind(y,y+step/2,y,y-step/2)),id=rep(seq_len(nrow(d)),each=4),identity=rep(d$identity,each=4))
pol$y<-pmax(0,pol$y)
breaks<-unique(quantile(d$identity,seq(0,1,length.out=12)));pol$bin<-cut(pol$identity,breaks,include.lowest=TRUE);d$bin<-cut(d$identity,breaks,include.lowest=TRUE)
pal<-rev(RColorBrewer::brewer.pal(length(breaks)-1,'Spectral'));names(pal)<-levels(pol$bin)
tri<-ggplot(pol,aes(x,y,group=id,fill=bin))+geom_polygon(colour=NA)+scale_fill_manual(values=pal,guide='none')+
 scale_x_continuous(limits=c(0,5),breaks=0:5,expand=c(0,0))+scale_y_continuous(limits=c(0,2.5),expand=c(0,0))+
 coord_equal()+labs(x='Synthetic locus (Mb)',y=NULL)+theme(axis.text.y=element_blank(),axis.ticks.y=element_blank(),axis.line.y=element_blank())
hist<-ggplot(d,aes(identity,fill=bin))+geom_histogram(binwidth=.1,colour='#3B3B3B',linewidth=.04)+scale_fill_manual(values=pal,guide='none')+
 scale_x_continuous(breaks=c(80,90,100),expand=c(0,0))+coord_cartesian(xlim=c(80,100))+scale_y_continuous(n.breaks=3,labels=function(x)format(x/1000,trim=TRUE))+
 labs(x='Sequence identity (%)',y='Bin pairs (thousands)')
an<-read('annotation'); strip<-ggplot(an)+geom_rect(aes(xmin=start,xmax=end,ymin=0,ymax=1,fill=annotation),colour='#404047',linewidth=.2)+
 scale_fill_manual(values=c(pChT='#6A51A3',spacer='#D5D5D8'),guide='none')+
 geom_text(data=an[an$annotation=='pChT',],aes(x=(start+end)/2,y=.5,label=annotation),family='Arial',size=6.5/.pt,colour='white')+
 scale_x_continuous(limits=c(0,5),expand=c(0,0))+coord_cartesian(ylim=c(-.02,1.02))+blank
cp<-read('cpg_summary');cp$lo<-pmax(0,cp$mean-cp$SD);cp$hi<-pmin(100,cp$mean+cp$SD)
cg<-ggplot(cp,aes(position_kb,mean))+annotate('rect',xmin=-15,xmax=15,ymin=0,ymax=100,fill='#F2F0F7')+
 geom_ribbon(aes(ymin=lo,ymax=hi),fill='#BED4E5',alpha=.8)+geom_line(colour='#306EA8',linewidth=.25)+
 scale_x_continuous(limits=c(-25,25),breaks=c(-25,0,25),labels=c('-25','0','25'),expand=c(0,0))+
 scale_y_continuous(limits=c(0,100),breaks=c(0,50,100),expand=c(0,0))+labs(x='Spacer (30 kb)',y='CpG methylation (%)')
zoom<-ggplot(data.frame(start=c(-25,-15,15),end=c(-15,15,25),annotation=c('pChT','spacer','pChT')))+geom_rect(aes(xmin=start,xmax=end,ymin=0,ymax=1,fill=annotation),colour='#404047',linewidth=.2)+
 scale_fill_manual(values=c(pChT='#6A51A3',spacer='#D5D5D8'),guide='none')+scale_x_continuous(limits=c(-25,25),expand=c(0,0))+blank
# Right-hand legend shows numeric quantile boundaries rather than pretending equal identity intervals.
ld<-data.frame(k=seq_along(pal),mid=(breaks[-1]+breaks[-length(breaks)])/2,bin=factor(names(pal),levels=names(pal)))
leg<-ggplot(ld,aes(k,1,fill=bin))+geom_tile(colour='#FFFFFF',linewidth=.03)+scale_fill_manual(values=pal,guide='none')+
 scale_x_continuous(breaks=c(1,6,11),labels=sprintf('%.1f',ld$mid[c(1,6,11)]))+scale_y_continuous(breaks=NULL)+labs(x='Identity (%)',y=NULL)+theme(axis.line=element_blank(),axis.ticks=element_blank())
ft<-read('spacer_features');feat<-ggplot(ft)+geom_rect(aes(xmin=start,xmax=end,ymin=0,ymax=1,fill=type),color=NA)+scale_fill_manual(values=c(pChT='#6A51A3',LINE='#F18C08',other='#C42B35'),guide='none')+scale_x_continuous(limits=c(-25,25),expand=c(0,0))+blank
at<-align_plots(tri,strip,align='v',axis='lr'); ac<-align_plots(cg,zoom,feat,align='v',axis='lr')
p<-ggdraw()+draw_plot(at[[1]],x=.005,y=.405,width=.72,height=.525)+draw_plot(hist,x=.75,y=.63,width=.235,height=.28)+
 draw_plot(leg,x=.75,y=.44,width=.235,height=.12)+draw_plot(at[[2]],x=.005,y=.367,width=.72,height=.036)+
 draw_plot(ac[[2]],x=.005,y=.31,width=.72,height=.020)+draw_plot(ac[[3]],x=.005,y=.284,width=.72,height=.022)+draw_plot(ac[[1]],x=.005,y=.035,width=.72,height=.245)
p<-label(p,'a  Self-alignment identity',.025,.988);p<-label(p,'b  CpG methylation',.025,.355)
p<-label(p,'Unaligned cells are blank',.765,.41,6.5);p<-label(p,'Quantile identity bins',.765,.57,6.5);p<-label(p,'Mean +/- SD (8 profiles)',.765,.26,6.5);p<-label(p,'SIMULATED',.765,.075,7)

# Build on the final-size ragg device, then export the same native gtable.
preflight_file <- tempfile(fileext=".png")
ragg::agg_png(preflight_file,width=width,height=height,units="mm",res=dpi,background="white")
g <- ggplotGrob(p)
invisible(dev.off())
png <- file.path(out_dir,"ape-t2t-simulation.png")
pdf <- file.path(out_dir,"ape-t2t-simulation.pdf")
ragg::agg_png(png,width=width,height=height,units="mm",res=dpi,background="white")
grid::grid.newpage(); grid::grid.draw(g)
invisible(dev.off())
if (capabilities("aqua")) {
  grDevices::quartz(type="pdf",file=pdf,width=width/25.4,height=height/25.4,family="Arial")
} else if (capabilities("cairo")) {
  grDevices::cairo_pdf(file=pdf,width=width/25.4,height=height/25.4,family="Arial")
} else stop("Native Quartz or Cairo PDF support is required.", call.=FALSE)
print(p); invisible(dev.off())
invisible(dev.off())
unlink(c(measurement_file,preflight_file))
message("SIMULATED: wrote ", basename(png), " and ", basename(pdf),
        "; 183 x 152 mm, 300 dpi; 125250 identity cells and eight synthetic profiles.")
