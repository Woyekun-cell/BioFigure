# Watanabe et al. Nature Medicine (2023) Fig. 6a, doi:10.1038/s41591-023-02248-0.
# Rscript --vanilla Watanabe_Fig6a.R [CSV directory] [output directory]
# Rebuild the panel using only nodes.csv and edges.csv. No patient data needed.
# Colours are from BioFigure's journal palettes (NEJM, AAAS and NPG inspired).
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#252D38"
pal <- c(Metabolomics="#0072B5",Proteomics="#5F559B",ClinicalLabs="#008280")
effect <- c(positive="#E64B35",negative="#3B4992")
if(!font %in% systemfonts::system_fonts()$family) stop("Install Arial before plotting.")
export_pdf <- function(p, path) {
  if (capabilities("aqua")) {
    grDevices::quartz(type = "pdf", file = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  } else {
    grDevices::cairo_pdf(filename = path, width = w/25.4, height = h/25.4, family = font, bg = "white")
  }
  on.exit(dev.off())
  print(p)
}


# Positions in mm from the upper left. Scale data before composing the layers.
page <- function() {
  g <- list()
  put <- function(ob) {g[[length(g)+1L]] <<- ob; invisible(NULL)}
  X <- function(a) unit(a/w,"npc")
  Y <- function(b) unit(1-b/h,"npc")
  seg <- function(x,y,to,b,col=ink,lwd=.55,lt=1) put(segmentsGrob(X(x),Y(y),X(to),Y(b),gp=gpar(col=col,lwd=lwd,lty=lt,lineend="butt")))
  box <- function(x,y,dx,dy,fill=NA,col=NA,lwd=.4) put(rectGrob(X(x),Y(y),X(dx),unit(dy/h,"npc"),just=c(0,1),gp=gpar(fill=fill,col=col,lwd=lwd)))
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.90)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Watanabe_Fig6a"
w <- 180; h <- 170; axis_pt <- 6.4
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(35,2,2),y=c(47,1,3),
                           w=c(92,177,63),h=c(92,168,165))
read_graph <- function(input) {
  read <- function(file) read.csv(file.path(input,file),stringsAsFactors=FALSE,na.strings="")
  n <- read("nodes.csv"); e <- read("edges.csv")
  n <- n[order(n$order),]
  a <- match(e$Variable1,n$analyte); b <- match(e$Variable2,n$analyte)
  stopifnot(!anyNA(c(a,b)),!anyNA(n$label),!anyDuplicated(n$label),!anyDuplicated(n$analyte),
            !anyDuplicated(paste(pmin(a,b),pmax(a,b))),all(a!=b),all(e$GLM_AdjPval<0.05),
            all(e$GLM_Bcoef!=0),all(e$GLM_Bcoef[e$highlight]*e$GEE_Bcoef[e$highlight]<0),all(e$highlight==(e$GEE_AdjPval<.05)),
            all(n$degree==tabulate(c(a,b),nbins=nrow(n))),
            all(n$highlight==(seq_len(nrow(n)) %in% c(a[e$highlight],b[e$highlight]))),
            all(n$omics==names(pal)[pmax(n$sector-8,1)]),all(diff(n$sector)>=0),
            length(unique(n$sector))==11,all(n$sector %in% 1:11))
  # Same angular construction as the three dummy sectors in the Code21 notebook.
  group <- pmax(n$sector-8,1)
  span <- tabulate(group)+c(8*.3,0,0)
  arc <- span/sum(span)*(360-3*4)
  start <- 88-c(0,cumsum(arc+4)[1:2])
  offset <- ave(n$order,group,FUN=seq_along)-1+.3*ifelse(group==1,n$sector-1,0)
  n$angle <- start[group]-arc[group]*offset/(span[group]-1)
  e$from <- n$angle[a];e$to <- n$angle[b]
  list(n=n,e=e)
}
# Equivalent rational quadratic curve to a circlize point link (h.ratio=.6, w=4).
# Its halfway point lies at 60% of the chord midpoint's distance from the centre.
curve_xy <- function(start,end,radius) {
  rad <- c(start,end)*pi/180
  p <- cbind(cos(rad),sin(rad))*radius
  t <- seq(0,1,length.out=121)
  weights <- cbind((1-t)^2,8*t*(1-t),t^2)
  (weights/rowSums(weights)) %*% rbind(p[1,],.5*colMeans(p),p[2,])
}
make_plot <- function(input) {
  graph <- read_graph(input); n <- graph$n; e <- graph$e
  with(page(),{
    cx <- 81; cy <- 93.2; outer <- 45.4; inner <- 40.4
    rx <- function(deg,r) cx+r*cos(deg*pi/180)
    ry <- function(deg,r) cy-r*sin(deg*pi/180)
    upright <- function(deg) (deg+90)%%180-90
    link_col <- function(positive,strong) adjustcolor(effect[if(positive) 1 else 2],alpha.f=if(strong) .87 else .37)
    link_w <- function(strong) if(strong) 1.12 else .48
    for(j in order(e$highlight)) {
      pt <- curve_xy(e$from[j],e$to[j],inner)
      put(polylineGrob(X(cx+pt[,1]),Y(cy-pt[,2]),
           gp=gpar(col=link_col(e$GLM_Bcoef[j]>0,e$highlight[j]),lwd=link_w(e$highlight[j]),lineend="round")))
    }
    for(k in 1:11) {
      a <- n$angle[n$sector==k]; mid <- mean(range(a))
      t <- seq(max(a)+.48,min(a)-.48,length.out=120)
      deg <- c(t,rev(t)); r <- rep(c(outer,inner),each=length(t))
      fill <- pal[n$omics[n$sector==k][1]]
      put(polygonGrob(X(rx(deg,r)),Y(ry(deg,r)),gp=gpar(fill=fill,col="#414852",lwd=.38)))
      txt(rx(mid,42.9),ry(mid,42.9),k,6.8,.5,"white",upright(mid-90),bold=TRUE)
    }
    seg(rx(n$angle,45.6),ry(n$angle,45.6),rx(n$angle,46.65),ry(n$angle,46.65),"#474F5B",.5)
    for(j in seq_len(nrow(n))) {
      a <- n$angle[j]; strong <- n$highlight[j]
      txt(rx(a,47.4),ry(a,47.4),n$label[j],if(strong)6.05 else 5.55,
          as.numeric(cos(a*pi/180)<0),pal[n$omics[j]],upright(a),bold=strong)
    }
    # The numbered swatches identify the same sectors as the ring.
    sector_names <- c("Sphingolipids","Phospholipids","Lysolipids","Long-chain fatty acids",
      "Other lipids","Urea cycle, arginine and proline","Other amino acids","Other pathways",
      "Unclassified metabolites","Proteomics (33)","Clinical tests (16)")
    y <- c(11.3,15.6,19.9,24.2,28.5,32.8,37.1,41.4,45.7,51.6,56.2)
    for(k in 1:11) {
      fill <- pal[max(1,k-8)]
      box(4.5,y[k]-1.58,4.65,3.16,fill)
      txt(6.825,y[k],k,5.7,.5,"white")
      txt(11,y[k],sector_names[k],6.05,0,if(k>9)fill else ink)
    }
    txt(4.5,6,"Metabolomics (82)",6.25,0,pal[1])
    # GLM signs are not signs of raw Pearson correlation. All selected time effects
    # in this specific table have a sign opposite to the baseline interaction.
    y <- c(151.9,156.2,160.5,164.8)
    txt(c(4.5,14.7,28.6,52.5),147.3,c("Link","MetBMI","Time in program","Pairs"),6.25,c(0,0,0,1))
    for(i in 1:4) {
      pos <- i %in% c(1,3); strong <- i>2
      seg(4.5,y[i],12,y[i],link_col(pos,strong),link_w(strong))
      txt(14.7,y[i],if(pos)"Positive" else "Negative",6.05,0)
      txt(28.6,y[i],c("Not significant","Not significant","Negative","Positive")[i],6.05,0)
      txt(52.5,y[i],sum((e$GLM_Bcoef>0)==pos & e$highlight==strong),6.05,1)
    }
    plot()
  })
}
if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  p <- make_plot(input)
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
