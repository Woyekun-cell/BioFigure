# OmicVerse, plot1cell, Scale 2. Mature kidney (tutorial release 2.2.1rc1).
# https://omicverse.readthedocs.io/en/stable/Tutorials-plotting/t_plot1cell.html#scale-2-50-k-cells-mature-kidney
# https://github.com/Starlitnightly/omicverse/blob/master/omicverse/pl/_plot1cell.py
# CELLxGENE 7dafa492-6129-4dff-a794-17bdefde3575.h5ad. Plotted fields only.
# The two coordinates were read from obsm/X_umap.
# row_index1 is the 1-based position in the supplied object. No genes or counts are used.
# Run: Rscript --vanilla Kidney_Ring.R [input_folder] [output_folder]
# Requires Arial and R packages ggplot2, systemfonts, ragg. Keep Kidney_Ring.csv beside this file.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
stem <- "Kidney_Ring"
w <- 183; h <- 150
font <- "Arial"
if (!(font %in% systemfonts::system_fonts()$family)) stop("Arial is required.")

# The source uses string order for sectors and within-ring runs, but the stored
# categorical level order for assigning colours and building each key.
groups <- c("B cell","CD4-positive, alpha-beta T cell","CD8-positive, alpha-beta T cell","capillary endothelial cell","classical monocyte","dendritic cell","epithelial cell of proximal tubule","glomerular endothelial cell","kidney connecting tubule epithelial cell","kidney epithelial cell","kidney interstitial fibroblast","kidney loop of Henle thick ascending limb epithelial cell","kidney resident macrophage","mast cell","mature NK T cell","myofibroblast cell","natural killer cell","neutrophil","non-classical monocyte","plasmacytoid dendritic cell","podocyte","progenitor cell","renal alpha-intercalated cell","renal beta-intercalated cell","renal intercalated cell","renal principal cell","urothelial cell","vasa recta ascending limb cell","vasa recta descending limb cell")
labels <- c("B cell","CD4+ T","CD8+ T","Capillary EC","Classical mono.","DC","PT","Glomerular EC","CNT","Kidney epi.","Interstitial FB","TAL","Resident MΦ","Mast","NKT","Myofibroblast","NK","Neutrophil","Non-classical|mono.","pDC","Podocyte","Progenitor","α-IC","β-IC","IC","Principal","Urothelial","AVR","DVR")
outer_names <- c("B cell","CD4+ αβ T cell","CD8+ αβ T cell","Capillary|endothelium","Classical|monocyte","Dendritic|cell","Proximal tubule|epithelium","Glomerular|endothelium","Connecting tubule|epithelium","Kidney|epithelium","Interstitial|fibroblast","Thick ascending|limb epithelium","Resident|macrophage","Mast cell","Mature|NKT cell","Myofibroblast","Natural|killer cell","Neutrophil","Non-classical|monocyte","Plasmacytoid|dendritic cell","Podocyte","Progenitor|cell","α-intercalated|cell","β-intercalated|cell","Intercalated|cell","Principal|cell","Urothelial|cell","Ascending|vasa recta","Descending|vasa recta")
clrs <- c("#175593","#317EB9","#7EACD3","#E58430","#D84961","#AD336C","#169368","#639F45","#9EC746","#D93646","#9B3749","#EF817A","#A46ABD","#6A48A3","#A98376","#844B31","#B7725A","#CC4391","#E580BB","#DCA840","#545866","#A7ABA8","#ABC248","#E6C345","#898E52","#BCD894","#159CAC","#56BDBD","#8FCFDC")
tracks <- c("compartment","tissue","sex","cell_state")
headings <- c("Compartment","Tissue","Sex","Cell state")
levels0 <- list(
  c("PT","lymphoid","myeloid","non_PT"),
  c("renal medulla","renal pelvis","cortex of kidney","kidney","kidney blood vessel"),
  c("female","male"),
  c("na","proliferating")
)
bands <- list(
  c("#3079AA","#F3AD67","#8C80B6","#C3D1D9"),
  c("#68C5B1","#E27A68","#86AC45","#B98DC3","#E7BD4E"),
  c("#63B3D0","#A35939"),
  c("#DFE3E6","#147E73")
)
keys <- list(
  c("PT","Lymphoid","Myeloid","Non-PT"),
  c("Renal medulla","Renal pelvis","Kidney cortex","Kidney","Kidney blood vessel"),
  c("Female","Male"),
  c("Unspecified","Proliferating")
)
expected <- c(975,2435,991,851,555,220,28061,622,157,136,23,675,87,41,733,122,1322,46,375,23,126,238,275,125,429,88,45,300,192)

read_panel <- function(folder, original=NULL) {
  path <- if (is.null(original)) file.path(folder,paste0(stem,".csv")) else original
  d <- read.csv(path,check.names=FALSE,stringsAsFactors=FALSE,na.strings="",comment.char="")
  stopifnot(nrow(d)==40268L,!anyNA(d),identical(names(d),c("row_index1","UMAP_1","UMAP_2",
              "cell_type",tracks)))
  d <- d[order(d$row_index1),]
  stopifnot(identical(d$row_index1,seq_len(nrow(d))),
            all(is.finite(d$UMAP_1)),all(is.finite(d$UMAP_2)))
  d$grp <- match(d$cell_type,groups)
  n <- tabulate(d$grp,nbins=length(groups))
  stopifnot(!anyNA(d$grp),all(n==expected))
  # Literal na describes an unspecified state. It does not indicate non-proliferation.
  stopifnot(sum(d$cell_state=="na")==39920L,sum(d$cell_state=="proliferating")==348L)
  # One affine transform for each coordinate, as in _transform_coordinates.
  scale_axis <- function(v) (v-mean(range(v))) * (1.6/diff(range(v)))
  d$x <- scale_axis(d$UMAP_1); d$y <- scale_axis(d$UMAP_2)
  stopifnot(all(is.finite(d$x)),all(is.finite(d$y)))
  counts <- lapply(seq_along(tracks),function(i) {
    cat <- d[[tracks[i]]]
    stopifnot(setequal(unique(cat),levels0[[i]]))
    lev <- sort(levels0[[i]],method="radix")
    freq <- table(factor(d$grp,levels=seq_along(groups)),factor(cat,levels=lev))
    stopifnot(all(rowSums(freq)==n))
    freq
  })
  stopifnot(sum(vapply(counts,function(z)sum(z>0L),integer(1)))==233L)
  list(cells=d,counts=counts,n=n)
}

# Evaluate one 2-D Gaussian KDE with Scott's full covariance. The 200 x 200
# output grid is the tutorial grid. Linear binning and FFT convolution on
# a 4x finer, padded lattice avoid 1.6 billion kernel evaluations.
density_map <- function(x,y) {
  n <- length(x)
  g <- seq(-.84,.84,length.out=200)
  step <- diff(g[1:2])/4; m <- 1024L
  xx <- (x-g[1])/step; yy <- (y-g[1])/step
  a <- floor(xx); b <- floor(yy); idx <- a+1+m*b
  fx <- xx-a; fy <- yy-b
  sums <- rowsum(c((1-fx)*(1-fy),fx*(1-fy),(1-fx)*fy,fx*fy),
                 c(idx,idx+1,idx+m,idx+m+1),reorder=FALSE)
  bins <- matrix(0,m,m)
  bins[as.numeric(rownames(sums))] <- sums[,1]
  precision <- solve(cov(cbind(x,y)) * n^(-1/3))
  u <- step * c(0:(m/2-1),(-m/2):(-1))
  ker <- exp(-.5*(outer(precision[1,1]*u^2,precision[2,2]*u^2,"+") +
                    2*precision[1,2]*outer(u,u)))
  at <- 1+4*(seq_along(g)-1)
  z <- Re(fft(fft(bins)*fft(ker),inverse=TRUE))[at,at]
  list(x=g,y=g,z=z/max(z))
}
make_plot <- function(folder,original=NULL) {
  dat <- read_panel(folder,original)
  d <- dat$cells; n <- dat$n
  layers <- list()
  add <- function(g) {layers[[length(layers)+1L]] <<- g;invisible(NULL)}
  cx <- 80; cy <- 75; R <- 52.5
  X <- function(x) unit(x/w,"npc")
  Y <- function(y) unit(1-y/h,"npc")
  xx <- function(a,r) cx+r*cos(a*pi/180)
  yy <- function(a,r) cy-r*sin(a*pi/180)
  ink <- "#192936"
  # Quartz ignores strokeGrob on text. Use a narrow white keyline behind
  # each direct label. The overlying text stays a single editable Arial text object.
  face <- systemfonts::match_fonts(font)$path[1]
  halo_line <- function(s,x,y,pt) {
    info <- systemfonts::glyph_info(strsplit(s,"",fixed=TRUE)[[1]],path=face,size=2048)
    path <- systemfonts::glyph_outline(info$index,face,size=2048,tolerance=3)
    dx <- cumsum(info$x_advance)-info$x_advance-sum(info$x_advance)/2
    mm <- pt*25.4/(72*2048)
    u <- x+(path$x+dx[path$glyph])*mm
    v <- y+(733-path$y)*mm
    contours <- interaction(path$glyph,path$contour,drop=TRUE,lex.order=TRUE)
    add(polygonGrob(X(u),Y(v),id=as.integer(contours),gp=gpar(col="#FFFFFFE8",fill=NA,
                       lwd=1.20,linejoin="round",lineend="round")))
  }
  lab <- function(x,y,s,size=6.5,just=.5,col=ink,halo=FALSE) {
    txt <- textGrob(as.character(s),X(x),Y(y),hjust=just,vjust=.5,
                    gp=gpar(fontfamily=font,fontface="plain",fontsize=size,col=col))
    if(halo) for (k in seq_along(s)) halo_line(s[k],x,y[k],size)
    add(txt)
  }
  line <- function(x,y,col,lwd=.4) {
    add(linesGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,lineend="butt",linejoin="round")))
  }
  wedge <- function(start,end,inner,outer,colour) {
    a <- seq(start,end,length.out=max(2,ceiling((end-start)*3)+1))
    r <- rep(c(outer,inner),each=length(a));a <- c(a,rev(a))
    add(polygonGrob(X(xx(a,r)),Y(yy(a,r)),gp=gpar(fill=colour,col=NA)))
  }
  # Keep the authors' point opacity and overplotting order.
  add(circleGrob(X(cx+R*d$x),Y(cy-R*d$y),r=unit(.200,"mm"),
                 gp=gpar(fill=paste0(clrs[d$grp],"59"),col=NA)))
  den <- density_map(d$x,d$y)
  for (k in contourLines(den,levels=c(.2,.3)))
    line(cx+R*k$x,cy-R*k$y,"#AB8E57",.60)

  # Arc extent is logarithmic. Fractions within each arc are linear and
  # separately sorted by track. No cell-by-cell correspondence between rings.
  span <- (360-12-2*(length(groups)-1))*log10(n)/sum(log10(n))
  from <- 6+c(0,head(cumsum(span+2),-1)); to <- from+span
  stopifnot(abs(tail(to,1)-354)<1e-8)
  starts <- R*(1.035+.004+(0:3)*.029)
  ends <- starts+R*.025
  rt <- tail(ends,1)
  for (j in seq_along(groups)) {
    wedge(from[j],to[j],R,R*1.035,clrs[j])
    for (i in seq_along(tracks)) {
      sub <- dat$counts[[i]][j,]
      pos <- from[j]+span[j]*c(0,cumsum(sub)/n[j])
      for(k in which(sub>0)) {
        v <- match(names(sub)[k],levels0[[i]])
        wedge(pos[k],pos[k+1],starts[i],ends[i],bands[[i]][v])
      }
    }
    arc <- seq(from[j],to[j],length.out=45)
    line(xx(arc,rt),yy(arc,rt),"#49545C",.34)
    tick <- 0:floor(log10(n[j]))
    ang <- from[j]+tick*span[j]/log10(n[j])
    add(segmentsGrob(X(xx(ang,rt)),Y(yy(ang,rt)),X(xx(ang,rt+.62)),Y(yy(ang,rt+.62)),
                     gp=gpar(col="#49545C",lwd=.34)))
    lab(xx(ang,rt+1.78),yy(ang,rt+1.78),tick,6,col="#374552")
  }
  s <- (starts+ends)/2
  add(segmentsGrob(X(cx+s),Y(yy(4.7,s)),X(cx+s),Y(cy-1.6),
                 gp=gpar(col="#9FABB3",lwd=.34)))
  add(segmentsGrob(X(cx+s),Y(cy+1.6),X(cx+s),Y(yy(-4.7,s)),
                 gp=gpar(col="#9FABB3",lwd=.34)))
  lab(cx+s,rep(cy,4),1:4,6)
  # Displace crowded names rather than changing coordinates. Each leader
  # meets an actual observation of its named type near the two marginal medians.
  tx <- c(46.6,70.6,65.0,117.5,43.0,44.0,70.0,118.2,94.8,85.2,112.6,103.8,
          53.9,60.2,74.3,118.9,85.3,51.7,36.6,53.3,118.8,85.6,110.2,101.1,
          100.6,83.2,83.0,104.8,106.4)
  ty <- c(39.2,61.8,46.4,49.4,49.5,66.6,100.9,70.5,71.1,55.2,73.9,81.1,
          68.8,51.0,41.3,84.0,40.3,53.3,63.6,62.1,99.1,85.5,98.4,87.5,
          100.4,73.8,67.5,49.3,62.2)
  width_mm <- function(s,size=6.5) {
    u <- systemfonts::glyph_info(strsplit(s,"",fixed=TRUE)[[1]],path=face,size=2048)
    sum(u$x_advance)*size*25.4/(72*2048)
  }
  centre <- function(idx) {
    x <- cx+R*d$x[idx]; y <- cy-R*d$y[idx]
    j <- d$grp[idx[1]]
    # Separate the two almost coincident myeloid medians by anchoring
    # a nearby real DC to the left and a nearby macrophage to the right.
    shift <- if(j==6) -.65 else if(j==13) 1.72 else 0
    q <- which.min((x-median(x)-shift)^2+(y-median(y))^2)
    c(x[q],y[q])
  }
  centres <- t(vapply(split(seq_along(d$grp),d$grp),centre,numeric(2)))
  for (j in seq_along(groups)) {
    if (j==7) next
    rows <- strsplit(labels[j],"|",fixed=TRUE)[[1]]
    half <- max(vapply(rows,width_mm,numeric(1)))/2
    p <- centres[j,]
    dest <- c(tx[j],ty[j])
    span <- dest-p
    # Aim at the nearest side of the label rectangle, leaving a gap.
    ext <- c(half+.51,1.34+1.31*(length(rows)-1))
    target <- dest-pmax(-ext,pmin(ext,span))
    if (sum((target-p)^2)>.05)
      line(c(p[1],target[1]),c(p[2],target[2]),"#566572",.43)
  }
  for (j in seq_along(groups)) {
    rows <- strsplit(labels[j],"|",fixed=TRUE)[[1]]
    lab(tx[j],ty[j]+(seq_along(rows)-mean(seq_along(rows)))*2.6,rows,halo=TRUE)
  }
  # Sector labels use native horizontal text. Radial stubs link the horizontal
  # baselines and the matching sector, outside the logarithmic tick labels.
  angles <- (from+to)/2
  for (j in seq_along(groups)) {
    rows <- strsplit(outer_names[j],"|",fixed=TRUE)[[1]]
    a <- angles[j];c0 <- cos(a*pi/180); s0 <- sin(a*pi/180)
    just <- if(abs(c0)<.45) .5 else as.integer(c0<0)
    r_label <- if(abs(c0)<.45) 68.15 else 65.65
    x <- xx(a,r_label) + if(j==20) -2.25 else if(j==21) .65 else 0
    y <- yy(a,r_label)-sign(s0)*((length(rows)-1)*1.31*as.integer(abs(s0)>.34))
    if (abs(c0)<.45) {
      anchor <- c(xx(a,r_label-1.64),yy(a,r_label-1.64))
    } else {
      anchor <- c(xx(a,r_label-.78),yy(a,r_label-.78))
    }
    if(j==20) anchor[1] <- anchor[1]-1.1
    line(c(xx(a,rt+3.2),anchor[1]),c(yy(a,rt+3.2),anchor[2]),"#82909C",.41)
    lab(x,y+2.6*(seq_along(rows)-mean(seq_along(rows))),rows,just=just)
  }

  # Number the horizontal opening from the inside out. Repeating field
  # names beside every key made the original legend unnecessarily dense.
  x0 <- 160.0
  y0 <- 37.0
  lab(x0-1.5,y0,"Arc scale",6.5,just=0)
  lab(x0+10.2,y0,"log",6.5,just=0)
  lab(x0+13.4,y0+.65,"10",6,just=0)
  lab(x0+15.94,y0,"(n)",6.5,just=0)
  y0 <- y0+6
  for (i in seq_along(tracks)) {
    add(circleGrob(X(x0),Y(y0),r=unit(1.46,"mm"),gp=gpar(fill="#465766",col=NA)))
    lab(x0,y0,i,6,col="white");lab(x0+2.7,y0,headings[i],6.5,just=0)
    y <- y0+seq_along(keys[[i]])*3.72
    add(rectGrob(x=X(x0),y=Y(y),width=unit(2.85,"mm"),height=unit(2.85,"mm"),
                 gp=gpar(col="#ffffff",lwd=.16,fill=bands[[i]])))
    lab(x0+2.7,y,keys[[i]],6,just=0,col="#253949")
    y0 <- tail(y,1)+5.7
  }
  ggplot() + annotation_custom(gTree(children=do.call(gList,layers)),xmin=0,xmax=1,ymin=0,ymax=1) +
    coord_cartesian(xlim=0:1,ylim=0:1,expand=FALSE) +
    theme_void(base_family=font) +
    theme(plot.margin=unit(rep(0,4),"mm"),plot.background=element_rect(fill="white",colour=NA))
}

export_pdf <- function(p,path) {
  if (capabilities("aqua")) {
    quartz(type="pdf",file=path,width=w/25.4,height=h/25.4,family=font,bg="white")
  } else {
    cairo_pdf(filename=path,width=w/25.4,height=h/25.4,family=font,bg="white")
  }
  on.exit(dev.off())
  print(p)
}
if (sys.nframe()==0L) {
  args <- commandArgs(TRUE)
  script <- sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE)[1])
  folder <- if(length(args)) args[1] else dirname(normalizePath(script))
  output <- if(length(args)>1) args[2] else folder
  if(!dir.exists(output)) dir.create(output,recursive=TRUE)
  p <- make_plot(folder, if(length(args)>2) args[3] else NULL)
  ragg::agg_png(file.path(output,paste0(stem,".png")),width=w,height=h,units="mm",res=600,background="white")
  print(p)
  invisible(dev.off())
  export_pdf(p,file.path(output,paste0(stem,".pdf")))
}
