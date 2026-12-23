# Benedetti et al., Nature Metabolism (2023), Fig. 5a. doi:10.1038/s42255-023-00817-8
# Rscript immunescore.R [input_directory] [output_directory]
# Packages: ggplot2 >= 3.5, patchwork, grid, ragg, systemfonts. Font: Arial.
# Source code: https://github.com/reznik-lab/pancancer-metabolomics/blob/master/11_Figure5-6.R#L23-L79
# 42255_2023_817_MOESM3_ESM.xlsx, sheet "fig. 5". The three CSVs retain
# source row numbers. Use the article for order and the workbook for values.
# ccRCC2: 16/260 and ccRCC4: 11/259. These differ from the printed bars.
# The ccRCC2 scores and positions also follow the table. ccRCC4 quinolinate
# retains its annotation but is neutral (q = 0.0731). No values digitized.
suppressPackageStartupMessages({library(ggplot2); library(patchwork); library(grid)})
W <- 136; H <- 122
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
  text_at <- function(label,x,y,size=8,col=ink,just="centre") {
    grid.text(label,unit(x,"mm"),unit(H-y,"mm"),just=c(just,"centre"),
              gp=gpar(fontfamily=font,fontsize=size,col=col,lineheight=1.06))
  }
  stem <- "immunescore"
  read_table <- function(name) {
    tab <- read.csv(file.path(input,name),stringsAsFactors=FALSE,na.strings=c("NA",""))
    stopifnot(!anyNA(tab$source_row),!anyDuplicated(tab$source_row))
    tab[order(tab$source_row),]
  }
  cohorts <- read_table("cohorts.csv")
  scores <- read_table("scores.csv")
  met <- read_table("metabolites.csv")
  cohorts <- cohorts[order(cohorts$row_order),]
  groups <- cohorts$cancer
  n <- length(groups)
  stopifnot(n>0,!anyNA(cohorts),!anyDuplicated(groups),!anyDuplicated(cohorts$row_order),
            all(is.finite(scores$expression)),!anyDuplicated(met[c("dataset","metabolite")]),
            setequal(scores$dataset,groups),setequal(met$dataset,groups),
            all(table(factor(scores$dataset,levels=groups))==cohorts$n_samples))
  # The 1,150 unavailable pairs stay in metabolites.csv, outside both the
  # denominator and the scatterplot. Use published q and color variables.
  obs <- met[is.finite(met$concordance),]
  obs$sig <- obs$q_value<.05
  stopifnot(!anyNA(obs),all(abs(obs$concordance)<=1),
            all(abs(obs$concordance_new-ifelse(obs$sig,obs$concordance,0))<1e-12))
  rates <- tapply(obs$sig,obs$dataset,mean)[groups]
  stopifnot(max(abs(rates-cohorts$percent))<1e-9)
  cohorts$row <- rev(seq_len(n))
  scores$row <- cohorts$row[match(scores$dataset,groups)]
  obs$row <- cohorts$row[match(obs$dataset,groups)]
  # The 15 annotations are pinned by the cohort/metabolite key, never by
  # an approximate coordinate or by row number. Offsets are in millimetres.
  nm <- c("NMN"="nicotinamide ribonucleotide (NMN)","NAD+"="nicotinamide adenine dinucleotide (NAD+)",
          "Quinolinate"="quinolinate","Kynurenine"="kynurenine","Pyruvate"="pyruvate","Creatinine"="creatinine")
  lab <- data.frame(dataset=c("ICC","ICC","HCC","HCC","PRAD","ccRCC1","ccRCC4","ccRCC4","OV",
                              "ccRCC3","GBM","BRCA1","BRCA1","HurthleCC","ccRCC2"),
      name=c("NMN","Quinolinate","NMN","Quinolinate","Pyruvate","NMN","NAD+","Quinolinate","NAD+",
             "Quinolinate","Creatinine","Kynurenine","Quinolinate","Quinolinate","NMN"),
      dx=c(-1.6,4.1,-1.6,4,-1.3,-1.5,-1.5,3.6,-2.6,4,-1.4,0,3.3,2.6,-2),
      dy=c(-.7,-1.9,-.7,-1.15,-1,0,0,-1.95,2.25,-1.2,0,-2.35,.45,-.7,-2.15))
  ix <- match(paste(lab$dataset,nm[lab$name]),paste(obs$dataset,obs$metabolite))
  stopifnot(!anyNA(ix),!anyDuplicated(ix))
  lab$row <- obs$row[ix]; lab$x <- obs$concordance[ix]
  obs$labelled <- seq_len(nrow(obs)) %in% ix
  obs <- obs[order(obs$sig,obs$labelled,obs$source_row),]
  # Use one y scale across all three plots. Independent x scales are essential.
  L <- c(17,48,73); R <- c(43,68,134)
  top <- 2.4; bottom <- 98.4
  ylim <- c(.4,n+.6)
  xlim <- list(c(15.8,-.55),c(-2000,4650),c(-1.12,1.12))
  ticks <- list(c(15,10,5,0),c(0,4000),c(-1,-.5,0,.5,1))
  ticks_text <- list(c("15","10","5","0"),c("0","4,000"),c("−1","−0.5","0","0.5","1"))
  xpos <- function(j,x) L[j]+(R[j]-L[j])*(x-xlim[[j]][1])/diff(xlim[[j]])
  ypos <- function(y) bottom-(y-ylim[1])*(bottom-top)/diff(ylim)
  stopifnot(max(100*cohorts$percent)<=xlim[[1]][1],min(scores$expression)>=xlim[[2]][1],
            max(scores$expression)<=xlim[[2]][2],all(abs(obs$concordance)<=.8))
  base <- function(data,j) {
    ggplot(data) +
      geom_hline(yintercept=seq_len(n),linewidth=.15,colour="#E4EAED") +
      geom_vline(xintercept=ticks[[j]],linewidth=.15,colour="#E4EAED") +
      scale_y_continuous(limits=ylim,expand=c(0,0)) +
      (if(j==1) scale_x_reverse(limits=xlim[[j]],expand=c(0,0)) else
        scale_x_continuous(limits=xlim[[j]],expand=c(0,0))) +
      theme_void(base_family=font) +
      theme(plot.margin=margin(0,0,0,0),legend.position="none")
  }
  bars <- base(subset(cohorts,percent>0),1) +
    geom_col(aes(x=100*percent,y=row,fill=n_samples),orientation="y",width=.79,
             colour="#555555",linewidth=.085) +
    scale_fill_gradient(low="#BCE6D9",high="#006C70",limits=range(cohorts$n_samples))
  boxes <- base(scores,2) +
    geom_boxplot(aes(x=expression,y=row,group=dataset),orientation="y",width=.66,
      linewidth=.22,staplewidth=.36,fill="#9AD5CC",colour="#34383A",outlier.size=.58,outlier.stroke=.18)
  dots <- base(obs,3) +
    geom_vline(xintercept=0,linewidth=.20,colour="#B3BDC4") +
    geom_point(data=subset(obs,!sig & !labelled),aes(x=concordance,y=row),shape=16,colour="#C3C9CE",size=1.16) +
    geom_point(data=subset(obs,sig),aes(x=concordance,y=row,fill=concordance_new),shape=21,
      colour="#4B4B4B",stroke=.13,size=1.46) +
    # Make the labelled neutral observation visible in the tight ccRCC4 cluster.
    geom_point(data=subset(obs,!sig & labelled),aes(x=concordance,y=row),
      shape=21,fill="#C3C9CE",colour="#444444",stroke=.16,size=1.46) +
    scale_fill_gradientn(colours=c("#274CAA","#657EC7","#ECECF0","#F27C58","#CC402B"),
                         values=c(0,.27,.5,.73,1),limits=c(-.8,.8))
  # Reuse these scales to draw small, vector-native legends.
  get_scale <- function(p) ggplot_build(p)$plot$scales$get_scales("fill")
  ncol_scale <- get_scale(bars)
  dot_scale <- get_scale(dots)
  panel <- wrap_plots(bars,plot_spacer(),boxes,plot_spacer(),dots,nrow=1,
                      widths=diff(as.vector(rbind(L,R))))
  segment <- function(x,y,endx,endy,col="#42484B",lw=.62) {
    grid.segments(unit(x,"mm"),unit(H-y,"mm"),unit(endx,"mm"),unit(H-endy,"mm"),
                  gp=gpar(col=col,lwd=lw,lineend="butt"))
  }
  guide <- function(scale,x0,x1,y,t,labels,caption) {
    lim <- scale$get_limits()
    loc <- x0+(x1-x0)*(t-lim[1])/diff(lim)
    count <- 160
    grid.rect(unit(x0+(x1-x0)*(seq_len(count)-.5)/count,"mm"),unit(H-y,"mm"),
              unit((x1-x0)/count+.025,"mm"),unit(2.3,"mm"),
              gp=gpar(fill=scale$map(seq(lim[1],lim[2],length.out=count)),col=NA))
    segment(loc,y+1.15,loc,y+1.9,lw=.48)
    text_at(labels,loc,y+3.75,7)
    text_at(caption,x0-1.65,y,7,just="right")
  }
  draw <- function() {
    grid.newpage()
    pushViewport(at(L[1],top,R[3]-L[1],bottom-top))
    # Retain just the five plot/spacer panels. Patchwork may add outer
    # margins unless we explicitly assign the panel units on both devices.
    gt <- patchworkGrob(panel)
    layout <- gt$layout[grepl("^panel(-|_patch-)[1-5]$",gt$layout$name),]
    cols <- sort(unique(layout$l)); rows <- unique(layout$t)
    stopifnot(length(cols)==5,length(rows)==1)
    gt$widths <- unit(rep(0,length(gt$widths)),"mm")
    gt$heights <- unit(rep(0,length(gt$heights)),"mm")
    gt$widths[cols] <- unit(diff(as.vector(rbind(L,R))),"mm")
    gt$heights[rows] <- unit(bottom-top,"mm")
    grid.draw(gt)
    popViewport()
    for(j in 1:3) {
      x <- xpos(j,ticks[[j]])
      segment(L[j],top,L[j],bottom)
      segment(L[j],bottom,R[j],bottom)
      segment(x,bottom,x,bottom+.95)
      text_at(ticks_text[[j]],x,bottom+3.15,7)
      text_at(c("Significant\nmetabolites (%)","ImmuneScore","Concordance")[j],
              (L[j]+R[j])/2,bottom+7.55+ifelse(j==1,1.47,0),8)
    }
    segment(L[1]-.9,ypos(cohorts$row),L[1],ypos(cohorts$row))
    text_at(groups,L[1]-1.9,ypos(cohorts$row),8,just="right")
    for (k in seq_len(nrow(lab))) {
      a <- lab[k,];x <- xpos(3,a$x);y <- ypos(a$row)
      len <- sqrt(a$dx^2+a$dy^2)
      if(a$name=="Quinolinate" && a$dataset %in% c("ICC","ccRCC4")) {
        segment(x,y-.63,x,y-1.2,lw=.55)
        segment(x,y-1.2,x+a$dx-.5,y+a$dy,lw=.55)
      } else if(len>2.3) {
        start <- .76/len; end <- 1-.45/len
        segment(x+start*a$dx,y+start*a$dy,x+end*a$dx,y+end*a$dy,lw=.57)
      }
      align <- if (a$dx==0) "centre" else if (a$dx>0) "left" else "right"
      text_at(a$name,x+a$dx,y+a$dy,7,just=align)
    }
    guide(ncol_scale,22,44,113.75,c(20,40,60,80),c("20","40","60","80"),"Samples")
    guide(dot_scale,76,106,113.75,c(-.8,-.4,0,.4,.8),c("−0.8","−0.4","0","0.4","0.8"),"Concordance")
    grid.circle(unit(113.3,"mm"),unit(H-113.75,"mm"),r=unit(.64,"mm"),gp=gpar(fill="#C3C9CE",col=NA))
    text_at("Not significant",115,113.75,7,just="left")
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
