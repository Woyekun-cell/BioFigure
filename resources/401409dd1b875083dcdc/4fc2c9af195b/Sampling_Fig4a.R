# Huisman et al. | Nature Microbiology 2026 | Fig. 4a | 10.1038/s41564-026-02422-3
# https://www.nature.com/articles/s41564-026-02422-3/figures/4
# https://github.com/JSHuisman/salinity/blob/f14abee9d5e2d015deead102c04ea4d3030a5788/code/4_environmental_analysis/Fig4.R
# https://github.com/JSHuisman/salinity/blob/f14abee9d5e2d015deead102c04ea4d3030a5788/data/4_environmental_analysis/mcn_df_all_6.csv
# Follow Fig4.R site and missing-data filters on mcn_df_all_6.csv. Recover the Louisiana coordinates, combine Chesapeake locations, keep complete map points, and model the published date smoother.
# Retain the four author sf windows, a fifth Pivers inset, the degree-10 date fit and 95 percent mean band. Compose locator connectors and regional frames as in the original PDF.
# Keep incomplete rows in stations.csv and mark no values for missing salinity or coordinates. The smoother is descriptive only.
# Requires Arial, ggplot2, grid, ragg, systemfonts, sf, rnaturalearth, rnaturalearthdata and cowplot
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

stem <- "Sampling_Fig4a"
w <- 180
h <- 109
axis_pt <- 8.0
key_pt <- 7.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,3,79),y=c(3,3,4),w=c(174,174,40),h=c(103,103,12))

make_plot <- function(folder) {
  d <- read_input(folder,"stations.csv")
  stopifnot(nrow(d)==897L,!anyDuplicated(d$row_id),!anyNA(d$dataset))
  d <- d[order(d$row_id),]
  d <- d[complete.cases(d[c("salinity","longitude","latitude")]),]
  d$region <- sub("chesapeake_Wang","chesapeake",d$dataset)
  regions <- c("beaufort","baltic","chesapeake","louisiana","pico")
  stopifnot(identical(as.integer(table(factor(d$region,levels=regions))),c(193L,274L,151L,104L,151L)),
    all(d$salinity>=0&d$salinity<=45))
  z <- d[d$region=="pico",]
  z$day <- as.numeric(as.Date(z$date))
  stopifnot(!anyNA(z$day),length(unique(z$day))==150L)
  trend <- lm(salinity~poly(day,10),data=z)
  t <- seq(min(z$day),max(z$day),length.out=80)
  CI <- predict(trend,data.frame(day=t),interval="confidence",level=.95)
  # The regional bounding boxes and Natural Earth scale follow Fig4.R.
  # Use Cartesian clipping of lon/lat polygons, with no geodesic interpolation.
  land <- sf::st_geometry(rnaturalearth::ne_countries(scale="medium",returnclass="sf"))
  land <- sf::st_make_valid(sf::st_set_crs(land,NA))
  cols <- c("#24508E","#197CAB","#27A295","#DC974F","#CC4A41")
  colfun <- function(x) grDevices::colorRampPalette(cols)(451)[1+round(10*x)]
  frames <- c("#B87819","#B54448","#2D63AB","#87477D","#126950")
  titles <- c("Beaufort Sea","Baltic Sea","Chesapeake Bay","Louisiana coast","Pivers Island")
  with(page(),{
    # Coordinates of the map panels are in millimetres. Preserve holes in the land mask.
    map <- function(x,y,dx,dy,win,small=TRUE) {
      xx <- function(a) x+(a-win[1])*dx/(win[2]-win[1])
      yy <- function(b) y+(win[4]-b)*dy/(win[4]-win[3])
      q <- sf::st_crop(land,xmin=win[1],xmax=win[2],ymin=win[3],ymax=win[4])
      if(!small) q <- sf::st_simplify(q,dTolerance=.085)
      q <- q[!sf::st_is_empty(q)]
      xy <- sf::st_coordinates(sf::st_cast(q,"MULTIPOLYGON"))
      ring <- interaction(xy[,"L1"],xy[,"L2"],xy[,"L3"],drop=TRUE)
      piece <- interaction(xy[,"L2"],xy[,"L3"],drop=TRUE)
      put(pathGrob(X(xx(xy[,1])),Y(yy(xy[,2])),id=as.integer(ring),pathId=as.integer(piece),
        rule="evenodd",gp=gpar(fill=if(small)"#D6DEE0" else "#DCE2E4",
         col=if(small)"#AABAC0" else NA,lwd=.32,linejoin="round")))
      list(xx=xx,yy=yy)
    }
    globe <- map(36,23,124,43,c(-180,180,-59,85),FALSE)
    # World anchors use each region's observations; separate the two Atlantic callouts.
    targets <- rbind(c(43,24.6),c(140,19),c(34,47),c(54,79.7),c(97,66.4))
    for(j in 1:5) {
      a <- d[d$region==regions[j],]
      xo <- globe$xx(mean(a$longitude)); yo <- globe$yy(mean(a$latitude))
      seg(xo,yo,targets[j,1],targets[j,2],frames[j],.95)
      dot(xo,yo,.62,frames[j],"white",.42)
    }
    geo <- list(c(-145,-140.5,69.5,70.5),c(0,40,50,71),c(-79,-73,36,41),
                c(-94,-88.5,28.8,31),c(-78,-75,33.5,36))
    rects <- rbind(c(10,3,42,22),c(140,4,36,36),c(3,36,31,33),c(3,80,51,24),c(70,66,106,39.5))
    for(j in 1:5) {
      x <- rects[j,1]; y <- rects[j,2]; dx <- rects[j,3]; dy <- rects[j,4]
      box(x,y,dx,dy,"#FFFFFF")
      submap <- if(j<5) map(x,y,dx,dy,geo[[j]]) else
        map(x+2,y+8.5,24,23,geo[[j]])
      a <- d[d$region==regions[j],]
      stopifnot(all(a$longitude>=geo[[j]][1]&a$longitude<=geo[[j]][2]),
                all(a$latitude>=geo[[j]][3]&a$latitude<=geo[[j]][4]))
      if(j==5)a <- a[1,,drop=FALSE]
      dot(submap$xx(a$longitude),submap$yy(a$latitude),c(.82,.84,.75,.88,1.15)[j],
          if(j<5)adjustcolor(colfun(a$salinity),alpha.f=.85) else frames[j],"white",.37)
      box(x,y,dx,dy,NA,frames[j],1.12)
      txt(x+1.6,y+3.05,titles[j],8,0,frames[j])
    }
    # The locator dot identifies the site. Only dated observations encode salinity.
    fx <- function(a) 109+(a-as.numeric(as.Date("2010-12-01")))/1140*63.25
    fy <- function(b) 97.1-(b-25)*1.9
    yrs <- 2011:2014
    lt <- fx(as.numeric(as.Date(paste0(yrs,"-01-01"))))
    ticks <- c(27,30,33,36)
    seg(109,fy(ticks),173.6,fy(ticks),"#E3E8EA",.42)
    poly(c(fx(t),rev(fx(t))),c(fy(CI[,2]),rev(fy(CI[,3]))),"#DFE6E9")
    line(fx(t),fy(CI[,1]),"#344354",.86)
    dot(fx(z$day),fy(z$salinity),.70,adjustcolor(colfun(z$salinity),alpha.f=.91),"white",.44)
    line(c(109,109,174),c(70.5,97.1,97.1),ink,.54)
    seg(107.8,fy(ticks),109,fy(ticks));txt(106.9,fy(ticks),ticks,7.5,1)
    seg(lt,97.1,lt,98.35);txt(lt,100.65,yrs,7.5)
    txt(100.2,84.2,"Salinity (g/L)",8,angle=90)
    band(78,10,27,2.9,cols);box(78,10,27,2.9,NA,ink,.33)
    txt(91.5,7,"Salinity (g/L)",key_pt)
    ticks <- seq(0,40,10);seg(78+ticks*.6,12.9,78+ticks*.6,13.7)
    txt(78+ticks*.6,15.45,ticks,key_pt)
    cowplot::ggdraw(xlim=c(0,w),ylim=c(0,h))+
      annotation_custom(gTree(children=do.call(gList,g)),xmin=0,xmax=w,ymin=0,ymax=h)+
      theme(plot.background=element_rect(fill="white",colour=NA),plot.margin=unit(rep(0,4),"mm"),
        text=element_text(family=font))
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
