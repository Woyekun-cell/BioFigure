#!/usr/bin/env Rscript
# SCICASE-108: exact archived simulated plotting values, independent BioFigure recipe.
# All values are SIMULATED; labels denote teaching examples, not study observations.
# No private or individual research data and no author source code are included.
# Run from any working directory: Rscript draw_scicase_108.R
# Optional output folder: --out-dir=/path/to/output
# Copyright (c) 2026 BioFigure contributors. MIT License; see LICENSE.txt.
required <- c('circlize','ragg')
missing <- required[!vapply(required, requireNamespace, logical(1), quietly=TRUE)]
if (length(missing)) stop('Missing R packages: ', paste(missing,collapse=', '),call.=FALSE)
args <- commandArgs(trailingOnly=TRUE)
script_arg <- grep('^--file=',commandArgs(trailingOnly=FALSE),value=TRUE)
if (length(script_arg)!=1L) stop('Run this file with Rscript.',call.=FALSE)
script_dir <- dirname(normalizePath(sub('^--file=','',script_arg),mustWork=TRUE))
if (length(args)>1L || (length(args)==1L && !startsWith(args,'--out-dir=')))
  stop('Usage: Rscript draw_scicase_108.R [--out-dir=/path]',call.=FALSE)
out <- if (length(args)) sub('^--out-dir=','',args) else script_dir
if (!nzchar(out)) stop('Output directory must not be empty.',call.=FALSE)
dir.create(out,recursive=TRUE,showWarnings=FALSE)
out <- normalizePath(out,mustWork=TRUE)
d <- read.csv(file.path(script_dir,'SCICASE-108.csv'),check.names=FALSE,stringsAsFactors=FALSE)
png <- file.path(out,'SCICASE-108.png')
if (!identical(names(d),c('label','group','value')) || nrow(d)!=68L ||
    anyDuplicated(d$label) || anyNA(d) || any(!is.finite(d$value)) ||
    !identical(as.integer(table(d$group)),c(34L,34L)))
  stop('Expected the archived 68-row two-group simulation table.',call.=FALSE)
draw_ring<-function(d){
 f<-png;ragg::agg_png(f,width=180,height=180,units='mm',res=240,bg='white');graphics::par(mar=rep(1,4));circlize::circos.clear();gaps<-if('group'%in%names(d))c(rep(.15,sum(d$group==unique(d$group)[1])-1),10,rep(.15,sum(d$group==unique(d$group)[2])-1),10) else rep(.18,nrow(d));circlize::circos.par(start.degree=90,track.margin=c(.01,.01),cell.padding=c(0,0,0,0),canvas.xlim=c(-1.1,1.1),canvas.ylim=c(-1.1,1.1),gap.after=gaps); circlize::circos.initialize(d$label,xlim=cbind(rep(0,nrow(d)),rep(1,nrow(d))),sector.width=rep(1,nrow(d)))
lim<-range(c(0,d$value));yr<-range(0,d$value)+c(-1,1)*diff(lim)*.20;circlize::circos.trackPlotRegion(ylim=yr,track.height=.78,bg.border=NA,panel.fun=function(x,y){sec<-circlize::CELL_META$sector.index;i<-match(sec,d$label);cl<-c('#4798ac','#b5333b')[match(d$group[i],unique(d$group))];circlize::circos.rect(0,0,1,d$value[i],col=cl,border='white',lwd=.45);circlize::circos.text(.5,if(d$value[i]>=0)d$value[i]+diff(lim)*.035 else d$value[i]-diff(lim)*.035,d$label[i],facing='clockwise',niceFacing=TRUE,adj=c(0,.5),cex=if(nrow(d)>45).33 else .42);circlize::circos.lines(c(0,1),c(0,0),col='#777777',lwd=.45);if('group'%in%names(d)){g<-d$group[i];within<-sum(d$group[seq_len(i)]==g);group_n<-sum(d$group==g);if(within==ceiling(group_n/2))circlize::circos.text(.5,-29,g,facing='bending',niceFacing=TRUE,adj=c(.5,.5),cex=.47,col=if(g==unique(d$group)[1])'#4798ac' else '#b5333b');if(i==1){circlize::circos.yaxis(side='left',at=seq(-20,80,20),labels.cex=.25)}}})
 if('group'%in%names(d))graphics::mtext('Inhibition [%]',side=3,line=.15,adj=.56,cex=.48)
 circlize::circos.clear();dev.off()
}

draw_ring(d)
message('SIMULATED: wrote ',basename(png),'; 180 x 180 mm, 240 dpi.')
