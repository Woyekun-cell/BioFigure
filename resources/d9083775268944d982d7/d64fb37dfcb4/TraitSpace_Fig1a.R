# Guo et al. | Nature Plants 2026 | Fig. 1a | 10.1038/s41477-025-02207-2
# https://www.nature.com/articles/s41477-025-02207-2/figures/1
# https://github.com/kun-ecology/global_tree.fun-env.space/blob/ba4b7a56ac8353e3c720524552543f55cd4603c3/tree.naturalization_extinction.qmd
# https://github.com/kun-ecology/global_tree.fun-env.space/blob/ba4b7a56ac8353e3c720524552543f55cd4603c3/df202502.RDS
# https://github.com/kun-ecology/global_tree.fun-env.space/blob/ba4b7a56ac8353e3c720524552543f55cd4603c3/tree_phy202502.RDS
# https://github.com/kun-ecology/global_tree.fun-env.space/blob/ba4b7a56ac8353e3c720524552543f55cd4603c3/trait%26env.ai
# https://zenodo.org/records/10605228
# Run the QMD species join using Kew confident assignments and original exclusions, keep 30983 tips, use FactoMineR PCA for the eight traits. Recompute full quadrant counts before display clipping.
# Adapt Guo QMD lines 51-155, 221-280 and 365-383 for the trait block only. Draw five visible loadings with multiplier six and use the authored quantiles. Use the published axes with 10 percent expansion.
# Correct the duplicated bottom-right species count to 5995. Include WDensity by the five-arrow visual and 0.70 comment. Do not run the environmental panel.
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

stem <- "TraitSpace_Fig1a"
w <- 136
h <- 130
axis_pt <- 8.0
key_pt <- 7.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(21,1,15),y=c(2,3,2),w=c(112,134,119),h=c(106,122,124))

make_plot <- function(folder) {
  d <- read_input(folder,"scores.csv"); a <- read_input(folder,"loadings.csv")
  gr <- c("naturalized","threatened","non_threatened")
  nm <- c("Naturalized","Threatened","Non-threatened")
  pal <- c("#215B95","#CD4B3D","#788491")
  quant <- c("#204969","#408F9B","#9DD4C3","#E9B454")
  stopifnot(nrow(d)==30983L,!anyDuplicated(d$species),setequal(gr,d$status),!anyNA(d),
    nrow(a)==8,!anyDuplicated(a$trait),sum(a$shown)==5)
  d <- d[order(d$species),]
  a <- a[match(c("WDensity","LDMC","LA","leafN","SLA"),a$trait),]
  stopifnot(all(a$shown))
  with(page(), {
    x0 <- 21.6; y0 <- 25; side <- 82.8; x1 <- x0+side; y1 <- y0+side
    fx <- function(z)x0+(z+8.8)*side/17.6
    fy <- function(z)y1-(z+5.6)*side/13.2
    row <- c(7.2,12.5,17.8); col <- c(126.2,119.5,112.8)
    cont <- c("#265969","#FAF9F6","#98562C")
    band(x0,19.1,side,5.4,cont)
    box(x1+.5,seq(y0,y1,length.out=201)[1:200],5.35,side/200+.015,colorRampPalette(rev(cont))(200))
    txt(x0+1.1,21.8,"Conservative strategy",7.1,0,"white",bold=TRUE)
    txt(x1-1.1,21.8,"Acquisitive strategy",7.1,1,"white",bold=TRUE)
    txt(x1+3.15,y0+1,"Large",7.1,1,"white",90,TRUE)
    txt(x1+3.15,y1-1,"Small",7.1,0,"white",90,TRUE)
    # Estimate ridges on the displayed score ranges, with a shared bandwidth per component.
    marginal <- function(vertical) {
      raw <- if(vertical)d$PC2 else d$PC1
      limits <- if(vertical)c(-5,7) else c(-8,8)
      ok <- raw>=limits[1]&raw<=limits[2]
      g <- split(raw[ok],d$status[ok])[gr]
      bw <- mean(vapply(g,bw.nrd0,numeric(1)))
      ks <- lapply(g,density,from=limits[1],to=limits[2],bw=bw,n=512)
      scale <- (if(vertical) 6.4 else 5.8)/max(sapply(ks,function(u)max(u$y)))
      for(j in 1:3) {
        k <- ks[[j]]; v <- if(vertical)fy(k$x) else fx(k$x)
        b <- if(vertical)col[j] else row[j]; h0 <- scale*k$y
        cuts <- c(1,findInterval(quantile(g[[j]],c(.1,.5,.9)),k$x),length(v))
        for(m in 1:4) {
          s <- cuts[m]:cuts[m+1]; u <- c(v[s[1]],v[s],tail(v[s],1))
          z <- c(0,h0[s],0)
          if(vertical)poly(b+z,u,quant[m]) else poly(u,b-z,quant[m])
        }
        if(vertical) {
          line(b+h0,v,ink,.8);txt(b+1.85,y0+3,"a",7)
          txt(b,y1+1.3,nm[j],7.1,0,pal[j],-58)
        } else {
          line(v,b-h0,ink,.8);txt(x1-3,b-1.5,"a",7)
          txt(x0-1,b-.72,nm[j],7.2,1,pal[j])
        }
      }
    }
    marginal(FALSE);marginal(TRUE)
    # Published scores use limits -8..8 and -5..7 before the axis expansion.
    for(j in 3:1) {
      s <- d[d$status==gr[j] & abs(d$PC1)<=8 & d$PC2>=-5 & d$PC2<=7,]
      if(j==3)dot(fx(s$PC1),fy(s$PC2),.42,"#9AA7B654","#8997A448",.22) else
        dot(fx(s$PC1),fy(s$PC2),.46,NA,adjustcolor(pal[j],.60),.47)
    }
    seg(fx(0),y0,fx(0),y1,"#1D3449BB",.66,2)
    seg(x0,fy(0),x1,fy(0),"#1D3449BB",.66,2)
    xp <- fx(6*a$PC1); yp <- fy(6*a$PC2)
    # Short arrowheads; no label backplates over the observations.
    for(j in seq_along(xp)){
      theta <- atan2(yp[j]-fy(0),xp[j]-fx(0))
      seg(fx(0),fy(0),xp[j],yp[j],"#101F2A",.75)
      u <- theta+c(-.46,.46)
      seg(xp[j],yp[j],xp[j]-1.6*cos(u),yp[j]-1.6*sin(u),"#101F2A",.79)
    }
    txt(xp+c(-1,-1,0,1,1),yp+c(-1.2,-1.8,-1.8,-.5,1.1),a$trait,7.8,c(1,1,.5,0,0),"#122232",bold=TRUE)
    for(j in 3:1) {
      z <- d[d$status==gr[j],]
      dot(fx(mean(z$PC1)),fy(mean(z$PC2)),.94,pal[j],"#FFFFFF",.75)
      for(r in c(FALSE,TRUE)) for(top in c(FALSE,TRUE)){
        n <- sum((z$PC1>0)==r & (z$PC2>0)==top)
        value <- sprintf("%s (%.1f%%)",format(n,big.mark=",",trim=TRUE),n*100/nrow(z))
        txt(if(r)x1-1 else x0+1,if(top)y0+.05+j*2.95 else y1-11.85+j*2.95,
            value,7.15,as.numeric(r),pal[j])
      }
    }
    box(x0,y0,side,side,NA,"#7D8C98",.62)
    xx <- c(-5,0,5); yy <- seq(-5,7.5,2.5)
    seg(fx(xx),y1,fx(xx),y1+1);txt(fx(xx),y1+3.2,xx)
    seg(x0-1,fy(yy),x0,fy(yy));txt(x0-1.9,fy(yy),yy,8,1)
    txt((x1+x0)/2,y1+7.2,sprintf("PC1 (%.2f%%)",a$PC1_pct[1]),8.6)
    txt(x0-12,(y1+y0)/2,sprintf("PC2 (%.2f%%)",a$PC2_pct[1]),8.6,angle=90)
    txt(106.7,4,"Status",key_pt,0)
    for(j in 1:3) {
      yy0 <- 4.25+j*4.2
      dot(108,yy0,1.05,if(j==3)pal[j] else NA,pal[j],.85)
      txt(110.7,yy0,nm[j],key_pt,0)
    }
    txt(16,123.2,"Quantile",key_pt,0)
    xx0 <- c(32,49,66,83)
    box(xx0,121.7,3,3,quant,ink,.3)
    txt(xx0+4.15,123.2,c("0–10%","10–50%","50–90%","90–100%"),key_pt,0)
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
