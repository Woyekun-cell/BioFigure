# Tang et al. | Nature Communications 2026 | Fig. 2A | 10.1038/s41467-026-69458-1
# https://www.nature.com/articles/s41467-026-69458-1/figures/2
# https://github.com/shih-lab/benthi_variation/blob/47e7d5082cc1c2511a5bb2fb82789af7f7d61e9c/02-code/tangetal2026_code.ipynb
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-026-69458-1/MediaObjects/41467_2026_69458_MOESM4_ESM.xlsx
# https://github.com/shih-lab/benthi_variation/blob/47e7d5082cc1c2511a5bb2fb82789af7f7d61e9c/01-data/241021_codeliverycompare.xlsx
# https://github.com/shih-lab/benthi_variation/blob/47e7d5082cc1c2511a5bb2fb82789af7f7d61e9c/01-data/241028_codeliverycompare.xlsx
# Use only the 1804 measurements on the Fig. 2A sheet with both original log columns, grouped by numeric scheme prefix. Keep the original sample counts per row.
# Translate the notebook Fig. 2A paired KDE block into R with Scott bandwidth times 0.5, identical x windows and row normalization. Use the published grouping and visually aligned identifiers.
# Only the statistical Fig.2A panel is in scope. The schematic side icons are simplified visual identifiers. No protocols or design analysis.
# Requires Arial, ggplot2, grid, ragg, systemfonts
# Run with Rscript from any directory. Optional arguments: data directory, output directory.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1E303F"
if (!font %in% systemfonts::system_fonts()$family) stop("Install Arial before plotting.")
read_input <- function(folder, file) {
  read.csv(file.path(folder, file), stringsAsFactors = FALSE, na.strings = "", check.names = FALSE)
}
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
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(bold)"bold" else "plain",lineheight=.96)))
  }
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
  line <- function(x,y,col=ink,lwd=.65) put(linesGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))
  band <- function(x,y,dx,dy,cols,n=160) box(x+dx*(0:(n-1))/n,y,dx/n+.02,dy,grDevices::colorRampPalette(cols)(n))
  plot <- function(p=NULL) {
    if(is.null(p)) p <- ggplot()
    p + annotation_custom(gTree(children=do.call(gList,g)),xmin=0,xmax=w,ymin=0,ymax=h) +
      coord_cartesian(xlim=c(0,w),ylim=c(0,h),expand=FALSE,clip="on") +
      theme_void(base_family=font) + theme(plot.margin=unit(rep(0,4),"mm"),
        plot.background=element_rect(fill="white",colour=NA),legend.position="none")
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Ridges_Fig2A"
w <- 127
h <- 167
axis_pt <- 8.0
key_pt <- 7.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(30,1,50),y=c(7,5,1.5),w=c(75,123,41),h=c(147,160,4))

make_plot <- function(folder) {
  d <- read_input(folder,"signals.csv")
  stopifnot(nrow(d)==1804L,!anyNA(d),!anyDuplicated(d$row_id),setequal(d$scheme,1:19))
  d <- d[order(d$row_id),]
  cats <- rep(c("I","II","III","IV"),c(2,5,8,4))
  stopifnot(all(d$group==cats[d$scheme]),all(is.finite(d$log2green)),all(is.finite(d$log2red)))
  tint <- function(x,y,n) grDevices::colorRampPalette(c(x,y))(n)
  fills <- c("#0D857B","#A33F63",tint("#F9EBC0","#DB9A29",5),
           tint("#F5DADD","#B85B75",8),tint("#CADFEE","#477FBA",4))
  # Scott bandwidth times 0.5, evaluated on a 200-point grid clipped to the author's support.
  # A channel lying entirely outside the window has a baseline and no in-window curve.
  gaussian <- function(v,clip) {
    bw <- sd(v)*length(v)^(-.2)*.5
    stopifnot(is.finite(bw),bw>0)
    l <- max(clip[1],min(v)-3*bw)
    r <- min(clip[2],max(v)+3*bw)
    if(l>=r || max(v)<clip[1] || min(v)>clip[2]) return(NULL)
    grid <- seq(l,r,length.out=200)
    f <- rowMeans(dnorm(outer(grid,v,"-")/bw))/bw
    data.frame(x=grid,y=f/max(f))
  }
  with(page(),{
    base <- 12+7.83*(0:18)
    starts <- c(30.3,69.8)
    axiswidth <- 35
    # Apply the published bottom-axis tick extent (6 to 15) to all rows for alignment.
    for(ch in 1:2) {
      xl <- if(ch==1)c(10.5,19.5) else c(6,15)
      support <- if(ch==1)c(10.5,19.5) else c(6.2,16)
      a <- starts[ch]
      for(j in 1:19) {
        fx <- function(z) a+(z-xl[1])/diff(xl)*axiswidth
        v <- d[[c("log2green","log2red")[ch]]][d$scheme==j]
        k <- gaussian(v,support)
        y <- base[j]
        if(!is.null(k)){
          xx <- seq(max(min(k$x),xl[1]),min(max(k$x),xl[2]),length.out=200)
          yy <- y-4.8*approx(k$x,k$y,xout=xx,rule=2)$y
          poly(c(fx(xx[1]),fx(xx),fx(xx[200])),c(y,yy,y),fills[j])
          line(fx(xx),yy,"#18242B",.88)
        }
        seg(a,y,a+axiswidth,y,"#46515A",if(j==19).72 else .52)
      }
      tick <- if(ch==1)11:19 else 6:15
      seg(fx(tick),base[19],fx(tick),base[19]+1.05)
      txt(fx(tick),base[19]+2.9,tick,7.1)
      txt(a+axiswidth/2,base[19]+7.2,c("log2(eGFP) [AU]","log2(mCherry) [AU]")[ch],axis_pt)
    }
    txt(28.5,base-2,1:19,8,1)
    txt(21.8,mean(base)-2.1,"Normalization scheme ID",8,angle=90)
    # Left-hand identifiers show the four published row groups. They do not encode sample size.
    accents <- c("#11786D","#B47B12","#AE4F67","#356A9A")
    for(j in 1:4){
      groupid <- c("I","II","III","IV")[j]; ii <- which(cats==groupid)
      top <- base[min(ii)]-6.1; end <- base[max(ii)]+1.05
      center <- (top+end)/2
      line(c(20,18.5,18.5,20),c(top,top,end,end),accents[j],.91)
      dot(9.8,center-1.7,3.45,"white",accents[j],.75)
      dot(9.8,center-1.7,2.87,adjustcolor(accents[j],alpha.f=.12))
      txt(9.8,center-1.7,groupid,8,.5,accents[j],bold=TRUE)
      txt(9.8,center+3.85,c("Unnormalized","Co-infiltration","Same T-DNA","BiBi")[j],7.1)
    }
    # Compact channel tags replace the article's detailed artwork. Order follows the figure.
    chan <- c("#007B65","#A13762")
    tag <- function(x,y,id){
      box(x-1.8,y-.74,3.4,1.48,chan[id],"#263743",.34)
      dot(x-2.55,y,.55,"white",chan[id],.65)
    }
    for(j in 1:19) {
      y <- base[j]-.65
      if(j<3) {
        seg(108,y,116.6,y,ink,.6);tag(113,y,j)
      } else {
        order <- if(j %in% 9:15 && j%%2==1)c(2,1) else c(1,2)
        seg(108,y,124,y,ink,.55)
        tag(112,y,order[1]);tag(121.65,y,order[2])
      }
    }
    for(i in 1:2){
      xx <- c(53,75)[i]
      tag(xx,3.3,i);txt(xx+2.9,3.3,c("eGFP","mCherry")[i],key_pt,0)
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
