# Ge et al. Science Advances Fig. 3C | 10.1126/sciadv.aed0733
# Visual reconstruction only. Source profiles are sRGB display samples,
# not expression scores. Surface coordinates and level lines are proxies.
# Rscript --vanilla Border_Fig3C.R [input_dir] [output_dir]
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#181923"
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
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.96)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Border_Fig3C"
w <- 180; h <- 89
axis_pt <- 9; key_pt <- 7.9
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,2,39),y=c(9,1,10),w=c(150,176,22),h=c(66,87,62))
load_display <- function(folder) {
  q <- read_input(folder,"Border_Fig3C.csv")
  g <- read_input(folder,"programs.csv")
  s <- read_input(folder,"surface.csv")
  a <- read_input(folder,"scale.csv")
  stopifnot(!anyNA(q), !anyNA(g),!anyNA(s),!anyNA(a),
    !anyDuplicated(q[c("profile","row_id","column")]),!anyDuplicated(g$row_id),
    !anyDuplicated(g$gene_set),!anyDuplicated(g$label),!anyDuplicated(s[c("map","x_fraction","y_fraction")]),
    nrow(g)==11,nrow(q)==4862,all(grepl("^#[0-9a-fA-F]{6}$",c(a$colour,q$colour))),
    all(s$mm_proxy>=0 & s$mm_proxy<=1.6),setequal(s$map,1:2),setequal(q$profile,c('red','blue')),
    all(s$x_fraction>=0 & s$x_fraction<=1),all(s$y_fraction>=0 & s$y_fraction<=1))
  q <- q[order(q$profile,q$row_id,q$column),];g <- g[order(g$row_id),]
  a <- a[order(a$mm),];s <- s[order(s$map,s$y_fraction,s$x_fraction),]
  stopifnot(identical(g$row_id,1:11),all(g$block==rep(1:3,c(5,4,2))),nrow(a)==129,
    all(abs(a$mm-(0:128)/80)<1e-7),
    all(q$column==rep(1:221,22)),all(q$row_id==rep(rep(1:11,each=221),2)),
    all(q$profile==rep(c('blue','red'),each=2431)),
    all(abs(q$mm_display-ifelse(q$profile=="red",1.6,2)*(q$column-.5)/221)<1e-6))
  list(q=q,g=g,s=s,a=a)
}
# Weighted smoothing of the displayed field. The mask is tapered at the outer edges.
iso <- function(s) {
  n <- 147
  u <- seq(0,1,length.out=n)
  x <- round((n-1)*s$x_fraction)+1
  y <- round((n-1)*s$y_fraction)+1
  a <- b <- matrix(0,n,n)
  a[cbind(x,y)] <- s$mm_proxy
  b[cbind(x,y)] <- 1
  ker <- dnorm(outer(u,u,"-"),sd=.025)
  mass <- ker%*%b%*%ker
  val <- (ker%*%a%*%ker)/pmax(mass,quantile(mass,.9)*.33)
  contourLines(u,u,val,levels=seq(.12,1.44,by=.12))
}
make_plot <- function(folder) {
  d <- load_display(folder)
  with(page(),{
    arrowhead <- function(x1,y1,x2,y2)put(segmentsGrob(X(x1),Y(y1),X(x2),Y(y2),
      arrow=arrow(length=unit(1.45,"mm"),type="closed",angle=21),gp=gpar(col=ink,fill=ink,lwd=.65)))
    txt(3.5,5.05,"Distance",adj=0)
    ht <- 5.6; gap <- 2.2
    tops <- c(9,9+5*ht+gap,9+9*ht+2*gap)
    bottom <- tops[3]+2*ht
    for(i in 1:2) {
      x0 <- 3.5; y0 <- c(9,45.1)[i];dx <- 34;dy <- c(34,bottom-45.1)[i]
      s <- d$s[d$s$map==i,]
      cc <- d$a$colour[1+round(80*s$mm_proxy)]
      cold <- which(s$mm_proxy<.2)
      blend <- colorRamp(c("#30396E",d$a$colour[17]))
      cc[cold] <- rgb(blend(s$mm_proxy[cold]/.2),maxColorValue=255)
      put(circleGrob(X(x0+s$x_fraction*dx),Y(y0+s$y_fraction*dy),
        r=unit(c(.365,.24)[i],"mm"),gp=gpar(col="#23214D",lwd=c(.17,.105)[i],fill=cc)))
      for(l in iso(s))put(polylineGrob(X(x0+dx*l$x),Y(y0+dy*l$y),gp=gpar(col="#191934",lwd=.34)))
      box(x0,y0,dx,dy,col=ink,lwd=.68)
      ky <- y0+dy/2-9.6
      txt(41,ky-3.2,"Dist [mm]",key_pt,adj=0)
      box(41,ky+(0:128)*21/129,3.65,21/129+c(rep(.2,128),0),rev(d$a$colour))
      yv <- ky+(4:0)*21/4
      seg(43.9,yv,44.65,yv,"white",.52)
      txt(46,yv,sprintf("%.1f",(0:4)*.4),key_pt,adj=0)
      txt(55.5,ky+c(3.4,17.6),c("TME","Tumor"),key_pt,angle=-90)
      arrowhead(55.5,ky+11.6,55.5,ky+8.5)
    }
    # Separate mm extents on aligned strips. Do not z-transform or pool the inks.
    xx <- c(64,109); ww <- 43
    for(i in 1:2) {
      x0 <- xx[i]
      txt(x0,5.05,"Tumor",adj=0)
      arrowhead(x0+11.2,5.05,x0+ww-9.3,5.05)
      txt(x0+ww,5.05,"TME",adj=1)
      t <- d$q[d$q$profile==c("red","blue")[i],]
      for(b in 1:3) {
        rr <- which(d$g$block==b)
        for(j in rr) {
          z <- t[t$row_id==j,]; yy <- tops[b]+(j-min(rr))*ht
          # Slight underlap in paint order, preserving every left edge at its axis position.
          nm <- paste0("trace-",z$profile[1],"-",j)
          vp <- viewport(name=paste0(nm,"-view"),x=X(x0),y=Y(yy),width=X(ww),height=unit(ht/h,"npc"),just=c(0,1))
          put(rectGrob(x=unit((z$column-1)/221,"npc"),y=unit(1,"npc"),just=c(0,1),vp=vp,name=nm,
              width=unit(1/221+ifelse(z$column==221,0,.115/ww),"npc"),
              height=unit(1+if(j==max(rr))0 else .05/ht,"npc"),gp=gpar(fill=z$colour,col=NA)))
          if(i==2)txt(154.2,yy+ht/2,d$g$label[j],adj=0,italic=TRUE)
        }
        box(x0,tops[b],ww,ht*length(rr),col=ink,lwd=.61)
      }
      seg(x0,bottom+2.25,x0+ww,bottom+2.25,lwd=.6)
      tt <- 1:4
      xp <- x0+tt*ww/4
      seg(xp,bottom+2.25,xp,bottom+2.98,lwd=.47)
      txt(xp,bottom+5.15,sprintf("%.1f",tt*c(.4,.5)[i]),key_pt)
    }
    rule <- c(tops-gap/2,bottom+gap/2)
    seg(64,rule,175.6,rule,lwd=.82,lt="32")
    txt(108,84.8,"Distance to Tumor Borders [mm]")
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
