# Benedetti et al. (Nature Metabolism 2023), Fig. 3a. doi:10.1038/s42255-023-00817-8
# Run: Rscript paired_omics.R [input_directory] [output_directory]
# Requires ggplot2 >= 4, grid, systemfonts, ragg, and Arial.
# Author code: https://github.com/reznik-lab/pancancer-metabolomics/blob/master/10_Figure3.R#L96-L212
# Data: 42255_2023_817_MOESM3_ESM.xlsx, fig. 3, block Fig. 3A, B3:K873.
# Columns dataset through score are the published data. The source row, order
# columns and pair_sign are provided for audit. The source column DF here is
# the signed differential abundance (DA) score, not the unsigned fraction.
# Data are author summaries. This script does not retest tumour vs normal.
suppressPackageStartupMessages({library(ggplot2); library(grid)})
W <- 183; H <- 170
folder <- function() {
  arg <- grep("^--file=", commandArgs(FALSE), value=TRUE)
  if(length(arg)) dirname(normalizePath(sub("^--file=", "", arg[1]))) else getwd()
}
render_figure <- function(input=folder(), output=input) {
  font <- "Arial"
  if (!any(systemfonts::system_fonts()$family==font)) stop("Install Arial and rerun.")
  if (!dir.exists(output)) dir.create(output,recursive=TRUE)
  ink <- "#182634"
  # All layout coordinates are measured in mm from the top left.
  at <- function(x,y,w,h) viewport(x=unit(x,"mm"),y=unit(H-y,"mm"),
      width=unit(w,"mm"),height=unit(h,"mm"),just=c("left","top"))
  text_at <- function(label,x,y,size=6.6,col=ink,just="centre",rot=0) {
    grid.text(label,unit(x,"mm"),unit(H-y,"mm"),just=c(just,"centre"),rot=rot,
              gp=gpar(fontfamily=font,fontsize=size,col=col,lineheight=1.06))
  }
  stem <- "paired_omics"
  a <- read.csv(file.path(input,"paired_omics.csv"),stringsAsFactors=FALSE,na.strings=c("NA",""))
  a <- a[order(a$source_row),]
  required <- c("source_row","dataset","pathway","omics","numOfItemsMeasured",
                "numOfItemsUp","numOfItemsDown","DF","score","studypway","dataset_order","pathway_order")
  stopifnot(all(c(required,"pair_sign") %in% names(a)),!anyNA(a[required]),
            !anyDuplicated(a$source_row),!anyDuplicated(a[c("dataset","pathway","omics")]),
            all(a$studypway==paste(a$dataset,a$pathway,sep=":")))
  # Two GBM metabolite rows (681 and 835) report 74 of 52 and 35 of 28.
  # Follow the measured counts as published for both score and point size.
  with(a,stopifnot(all(numOfItemsMeasured>0),all(numOfItemsUp>=0 & numOfItemsDown>=0),
       all(numOfItemsUp+numOfItemsDown<=numOfItemsMeasured),
       all(abs(DF-(numOfItemsUp-numOfItemsDown)/numOfItemsMeasured)<1e-12)))
  ordered_levels <- function(name,id) {
    d <- unique(data.frame(name=name,id=id))
    stopifnot(!anyDuplicated(d$name),!anyDuplicated(d$id),identical(sort(d$id),seq_len(nrow(d))))
    d$name[order(d$id)]
  }
  cohorts <- ordered_levels(a$dataset,a$dataset_order)
  rows <- ordered_levels(a$pathway,a$pathway_order)
  assays <- c("Metabolite","Transcript")
  stopifnot(identical(cohorts,c("BRCA1","COAD","GBM","PDAC","PRAD","ccRCC3","ccRCC4")),
            length(rows)==63,all(a$omics %in% assays))
  # 10_Figure3.R: one connector per measured cohort/pathway pair. A score
  # of zero is a valid sign, so a zero and a nonzero score are asynchronous.
  gene <- subset(a,omics=="Transcript")
  met <- subset(a,omics=="Metabolite")
  stopifnot(nrow(gene)==length(rows)*length(cohorts),all(met$studypway %in% gene$studypway))
  gene$met_score <- met$DF[match(gene$studypway,met$studypway)]
  agree <- ifelse(sign(gene$DF)==sign(gene$met_score),1L,-1L)
  key <- agree[match(a$studypway,gene$studypway)]
  stopifnot(identical(is.na(key),is.na(a$pair_sign)),all(key==a$pair_sign,na.rm=TRUE))
  # Use the manuscript order for tied scores. It is the reverse order of
  # first appearances in the source worksheet, not alphabetical order.
  net <- tapply(agree,gene$pathway,sum,na.rm=TRUE)
  stopifnot(all(net[a$pathway]==a$score),all(diff(net[rows])<=0))
  links <- gene[!is.na(agree),c("dataset","pathway")]
  links$direction <- ifelse(agree[!is.na(agree)]==1,"Synchronous","Asynchronous")
  a$omics <- factor(a$omics,levels=assays)
  a$dataset <- factor(a$dataset,levels=cohorts)
  links$dataset <- factor(links$dataset,levels=cohorts)
  a$pathway <- factor(a$pathway,levels=rev(rows))
  links$pathway <- factor(links$pathway,levels=rev(rows))
  # The source uses log10(count) with a continuous area scale. Keep bounds
  # identical across cohorts and retain a visible minimum for count = 1.
  ramp <- c("#215A98","#51A7C1","#FBFBFA","#F48959","#C12F36")
  edge <- "#000000"; stroke <- .285
  styles <- c(Synchronous="solid",Asynchronous="33")
  lc <- c(Synchronous="#24272B",Asynchronous="#A1A8B0")
  lwidth <- c(Synchronous=.32,Asynchronous=.265)
  # Adapt the original ggplot2 facets. Draw the short links first, then a
  # filled, outlined circle at each measured endpoint to protect its color.
  fig <- ggplot(a,aes(x=omics,y=pathway)) +
    geom_segment(data=links,inherit.aes=FALSE,
      aes(x="Metabolite",xend="Transcript",y=pathway,yend=pathway,
          colour=direction,linetype=direction,linewidth=direction),lineend="butt") +
    geom_point(aes(size=log10(numOfItemsMeasured),fill=DF),colour=edge,
               shape=21,stroke=stroke,alpha=1) +
    scale_linetype_manual(values=styles) + scale_colour_manual(values=lc) +
    scale_linewidth_manual(values=lwidth) +
    scale_x_discrete(limits=assays,expand=expansion(add=.5),drop=FALSE) +
    scale_y_discrete(limits=rev(rows),expand=expansion(add=.5),drop=FALSE) +
    scale_fill_gradientn(colours=ramp,limits=c(-1,1)) +
    scale_size_continuous(range=c(.40,2.46),limits=c(0,log10(max(a$numOfItemsMeasured)))) +
    facet_wrap(~dataset,nrow=1,drop=FALSE) +
    theme_void(base_family=font) + theme(legend.position="none")
  built <- ggplot_build(fig)
  stopifnot(identical(as.character(built$layout$layout$dataset),cohorts),
            nrow(built$data[[1]])==nrow(links),nrow(built$data[[2]])==nrow(a))
  # An external key uses the same scales and stroke as the plotted marks.
  size_scale <- built$plot$scales$get_scales("size")
  fill_scale <- built$plot$scales$get_scales("fill")
  guide <- function() {
    mid <- 169.2; gx <- 158.4
    line_y <- c(44.7,49.1)
    grid.segments(unit(gx,"mm"),unit(H-line_y,"mm"),unit(gx+6,"mm"),unit(H-line_y,"mm"),
       gp=gpar(col=unname(lc),lty=unname(styles),lwd=unname(lwidth)*.pt,lineend="butt"))
    text_at(names(lc),gx+7.2,line_y,6,just="left")
    text_at("Genes or metabolites\nmeasured",mid,60,6)
    vals <- c(1,3,10,30,100)
    yy <- seq(66.5,84.5,length.out=length(vals))
    grid.points(unit(rep(mid-2.1,length(yy)),"mm"),unit(H-yy,"mm"),pch=21,
      gp=gg_par(pointsize=size_scale$map(log10(vals)),stroke=stroke,col=edge,fill="#C9CED2"))
    text_at(as.character(vals),mid+.65,yy,6,just="left")
    text_at("Differential\nabundance score",mid,95.5,6)
    steps <- 180L; bh <- 24; bx <- mid-2.35
    cy <- 101+(seq_len(steps)-.5)*bh/steps
    grid.rect(unit(bx,"mm"),unit(H-cy,"mm"),unit(2.9,"mm"),unit(bh/steps+.016,"mm"),
      gp=gpar(fill=fill_scale$map(seq(1,-1,length.out=steps)),col=NA))
    grid.rect(unit(bx,"mm"),unit(H-101-bh/2,"mm"),unit(2.9,"mm"),unit(bh,"mm"),
      gp=gpar(fill=NA,col="#969DA5",lwd=.27))
    yt <- 101+seq(0,bh,length.out=5)
    grid.segments(unit(bx+1.45,"mm"),unit(H-yt,"mm"),unit(bx+2.2,"mm"),
       unit(H-yt,"mm"),gp=gpar(col=ink,lwd=.4))
    text_at(c("1.0","0.5","0","−0.5","−1.0"),bx+2.9,yt,6,just="left")
  }
  draw <- function() {
    grid.newpage()
    gt <- ggplot_gtable(built)
    idx <- grep("^panel-[0-9]+-[0-9]+$",gt$layout$name)
    idx <- idx[order(gt$layout$l[idx])]
    stopifnot(length(idx)==length(cohorts))
    mid <- 63.5+13.4*(seq_along(cohorts)-1)
    top <- 6.5; ht <- 148.5; pw <- 10.8
    display <- rows
    display[rows=="Glycolysis / Gluconeogenesis"] <- "Glycolysis/gluconeogenesis"
    display[rows=="beta-Alanine metabolism"] <- "Beta-Alanine metabolism"
    text_at(display,57.95,top+ht*(seq_along(rows)-.5)/length(rows),just="right")
    text_at(cohorts,mid,3.25,7)
    for (j in seq_along(idx)) {
      pushViewport(at(mid[j]-pw/2,top,pw,ht))
      grid.draw(gt$grobs[[idx[j]]])
      popViewport()
      text_at(assays,mid[j]+c(-pw/4,pw/4),top+ht+1.5,just="right",rot=90)
    }
    grid.segments(unit(151.3,"mm"),unit(H-top-.25,"mm"),
       unit(151.3,"mm"),unit(H-top-ht+.25,"mm"),
       arrow=arrow(ends="both",type="closed",angle=22,length=unit(1.22,"mm")),
       gp=gpar(col="#435367",fill="#435367",lwd=.81))
    text_at(c("Highly synchronous","Highly asynchronous"),154.35,c(25,136),6.6,rot=-90)
    guide()
  }
  for (ext in c("png","pdf")) {
    file <- file.path(output,paste0(stem,".",ext))
    if (ext=="png") ragg::agg_png(file,width=W,height=H,units="mm",res=600,background="white")
    else if (capabilities("aqua")) quartz(type="pdf",file=file,width=W/25.4,height=H/25.4,family=font,bg="white")
    else cairo_pdf(file,width=W/25.4,height=H/25.4,family=font,bg="white")
    tryCatch(draw(),finally=dev.off())
  }
}
if (sys.nframe()==0) do.call(render_figure,as.list(commandArgs(TRUE)))
