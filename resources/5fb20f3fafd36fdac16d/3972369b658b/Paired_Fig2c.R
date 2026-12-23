# Zhang et al. | Nature Communications 2026 | Fig. 2c | 10.1038/s41467-026-77237-1
# https://www.nature.com/articles/s41467-026-77237-1/figures/2
# https://github.com/zhangdx2025/tree-mortality-soil-carbon/blob/cec9c323ee28b1e45889fdfce581f2187ef20335/Code/02_enzyme_PCA_Fig.2_Table.S2_Table.S3
# https://github.com/zhangdx2025/tree-mortality-soil-carbon/blob/cec9c323ee28b1e45889fdfce581f2187ef20335/Data/Soil_properties/soil.properties.xlsx
# Follow mass-specific psych::principal and author lmer with Status by Topography and pair random intercept. Record the within-terrain emmeans Tukey comparisons, means and SD.
# Use the Fig.2c two-by-two facet layout. Preserve bw=1 with adjust=1.5, mean_sd, jitter and cubic paths. Put links behind points and use stored p values.
# Use the four published comparisons only, without adding cross-axis testing or new stars.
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

stem <- "Paired_Fig2c"
w <- 120
h <- 114
axis_pt <- 8.0
key_pt <- 7.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(11,2,3),y=c(9,2,9),w=c(106,115,7),h=c(93,110,93))

make_plot <- function(folder) {
  d <- read_input(folder,"paired_scores.csv")
  cmp <- read_input(folder,"contrasts.csv")
  stopifnot(nrow(d)==72L,all(table(d$Pairs,d$Status)==1L),!anyNA(d),
            length(unique(d$Sample.ID))==nrow(d),nrow(cmp)==4L)
  d <- d[order(d$Pairs,d$Status),]
  set.seed(1234)
  with(page(), {
    zones <- c("Ridge","Valley")
    for (j in 1:2) for (k in 1:2) {
      z <- zones[j]; label <- paste0("PC",k)
      dat <- d[d$Topography==z,]
      values <- sapply(c("Alive","Dead"),function(s)dat[dat$Status==s,label])
      stopifnot(nrow(values)==18,all(is.finite(values)),max(values)<4.5,min(values)>-6)
      x <- c(14,70)[k]; y <- c(9,60)[j]
      W <- 47; H <- 42; xc <- x+c(.272,.728)*W
      Yv <- function(v)y+H*(9-v)/15
      fill <- if(j==1)c("#C9EAE1","#45B8A4") else c("#E4DEF5","#A38DD3")
      border <- if(j==1)c("#519B94","#18786B") else c("#9A8ABA","#654195")
      accent <- c("#064B4D","#42277A")[j]
      if(j==1)txt(x+W/2,4.1,label,9)
      if(k==1)txt(3.6,y+H/2,z,8,angle=90)
      ticks <- seq(-6,9,3)
      box(x,y,W,H,NA,ink,.68)
      seg(x,Yv(ticks),x+.85,Yv(ticks))
      txt(x-1.1,Yv(ticks),ticks,7.1,1)
      for (b in 1:2) {
        K <- density(values[,b],bw=1,adjust=1.5,from=min(values[,b])-3,to=max(values[,b])+3,n=512)
        dx <- 7.9*K$y/max(K$y)
        poly(c(xc[b]-dx,xc[b]+rev(dx)),Yv(c(K$x,rev(K$x))),
             adjustcolor(fill[b],.69),border[b],.56)
      }
      # Identical coordinates are used for the two ends of each paired curve and its points.
      xx <- matrix(rep(xc,each=nrow(values)),ncol=2)+matrix(runif(length(values),-2.45,2.45),ncol=2)
      u <- seq(0,1,length.out=41); t <- 3*u^2-2*u^3
      for (a in seq_len(nrow(values))) {
        Xp <- xx[a,1]+(xx[a,2]-xx[a,1])*t + 3*u*(1-u)*(1-2*u)*6.4
        line(Xp,Yv(values[a,1]+diff(values[a,])*t),"#52647866",.47)
      }
      for (b in 1:2) {
        dot(xx[,b],Yv(values[,b]),1.06,fill[b],border[b],.5)
        m <- mean(values[,b]); ends <- Yv(m+c(-1,1)*sd(values[,b]))
        seg(xc[b],ends[1],xc[b],ends[2],accent,1.23)
        seg(xc[b]-1.55,ends,xc[b]+1.55,ends,accent,1.23)
        dot(xc[b],Yv(m),.92,accent,"#FFFFFF",.49)
      }
      v <- cmp$p.value[cmp$Topography==z & cmp$component==label]
      stopifnot(length(v)==1L,is.finite(v),v>=0,v<=1)
      line(rep(xc,each=2),Yv(max(values)+c(3.32,3.95,3.95,3.32)),ink,.6)
      txt(mean(xc),Yv(max(values)+5.12),if(v<.001)"P < 0.001" else sprintf("P = %.3f",v),7.35)
      if(j==2) txt(xc,y+H+3.4,c("Live","Dead"))
    }
    txt(65.5,111,"Tree status",8.5)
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
