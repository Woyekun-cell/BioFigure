# OmicVerse, plot1cell, Scale 3. Distal airways, healthy and COPD (tutorial release 2.2.1rc1).
# https://omicverse.readthedocs.io/en/stable/Tutorials-plotting/t_plot1cell.html#scale-3-100-k-cells-distal-airways-healthy-copd
# https://github.com/Starlitnightly/omicverse/blob/master/omicverse/pl/_plot1cell.py
# CELLxGENE 861b6b12-f9c9-4434-8d09-695a5156ce23.h5ad. Plotted fields only.
# The two coordinates were read from obsm/X_umap.
# row_index1 is the 1-based position in the supplied object. No genes or counts are used.
# Run: Rscript --vanilla Airway_Ring.R [input_folder] [output_folder]
# Requires Arial and R packages ggplot2, systemfonts, ragg. Keep Airway_Ring.csv beside this file.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
stem <- "Airway_Ring"
w <- 183; h <- 150
font <- "Arial"
if (!(font %in% systemfonts::system_fonts()$family)) stop("Arial is required.")

# The source uses string order for sectors and within-ring runs, but the stored
# categorical level order for assigning colours and building each key.
groups <- c("B cell","CD4-positive, alpha-beta T cell","CD8-positive, alpha-beta T cell","Schwann cell","T cell","alternatively activated macrophage","blood vessel smooth muscle cell","bronchiolar smooth muscle cell","bronchus fibroblast of lung","chondrocyte","conventional dendritic cell","deuterosomal cell","endothelial cell of artery","endothelial cell of lymphatic vessel","fibroblast","fibroblast of lung","lung microvascular endothelial cell","lung resident memory CD8-positive, alpha-beta T cell","macrophage","mast cell","mature NK T cell","monocyte","mucus secreting cell of bronchus submucosal gland","multiciliated columnar cell of tracheobronchial tree","myoepithelial cell of bronchus submucosal gland","natural killer cell","neutrophil","pericyte","plasma cell","plasmacytoid dendritic cell","pulmonary alveolar type 1 cell","pulmonary alveolar type 2 cell","pulmonary capillary endothelial cell","pulmonary ionocyte","pulmonary neuroendocrine cell","respiratory basal cell","respiratory tract goblet cell","respiratory tract suprabasal cell","serous cell of epithelium of lobular bronchiole","serous secreting cell of bronchus submucosal gland","tracheobronchial serous cell","unknown","vascular associated smooth muscle cell","vein endothelial cell of respiratory system")
labels <- c("B cell","CD4+ T","CD8+ T","Schwann","T cell","Alt. act. Mac","Vessel SMC","Bronch. SMC","Bronchial FB","Chondrocyte","cDC","Deuterosomal","Arterial EC","Lymphatic EC","FB","Lung FB","Microvascular EC","CD8+ TRM","Mac","Mast","NKT","Monocyte","SMG mucous","Multiciliated","SMG myoepith.","NK","Neutrophil","Pericyte","Plasma","pDC","AT1","AT2","Capillary EC","Ionocyte","PNEC","Basal","Goblet","Suprabasal","Bronch. serous","SMG serous","TB serous","Unknown","VA-SMC","Venous EC")
outer_names <- c("B cell","CD4+ αβ/T cell","CD8+ αβ/T cell","Schwann","T cell","Alt. activated/macrophage","Blood vessel/SMC","Bronchiolar/SMC","Bronchial/FB","Chondrocyte","cDC","Deuterosomal","Arterial/EC","Lymphatic/EC","Fibroblast","Lung FB","Microvascular/EC","Lung CD8+/TRM","Macrophage","Mast cell","Mature/NKT cell","Monocyte","SMG/mucous","Multiciliated","SMG/myoepithelial","NK cell","Neutrophil","Pericyte","Plasma cell","pDC","AT1","AT2","Capillary/EC","Ionocyte","PNEC","Basal","Goblet","Suprabasal","Bronchiolar/serous","SMG serous","Tracheobronchial/serous","Unknown","Vascular/assoc. SMC","Venous/EC")
clrs <- c("#175593","#317EB9","#7EACD3","#9372BD","#4DBBD5","#DD7158","#ED8B32","#94AD40","#E67362","#379668","#00A087","#AC587E","#DE5365","#53B0BC","#AE384B","#EFAD7B","#567EAB","#156382","#9860B6","#6A48A3","#A98376","#B38AC9","#D4789D","#AC6450","#A8274C","#B7725A","#CC4391","#895494","#26558E","#DCA840","#DC5585","#4477AA","#405887","#8B8A39","#9E577F","#A5AB33","#69AF4D","#5DBD9C","#368D80","#C99239","#11A7A2","#9099A3","#C27980","#55B5D6")
tracks <- c("disease","tissue","assay","sex","self_reported_ethnicity")
headings <- c("Disease","Tissue","Assay","Sex","Self-reported ethnicity")
levels0 <- list(
  c("chronic obstructive pulmonary disease","normal"),
  c("terminal bronchus","segmental bronchus","bronchus"),
  c("10x 3' v2","10x 3' v3"),
  c("female","male"),
  c("African American","Hispanic or Latin","unknown")
)
bands <- list(
  c("#D85856","#A1C5D8"),
  c("#4AB497","#C3DB78","#647CAE"),
  c("#F9C85A","#9A65A3"),
  c("#63B3D0","#A35939"),
  c("#3D72A7","#E78F52","#D9DDE2")
)
keys <- list(
  c("COPD","Normal"),
  c("Terminal bronchus","Segmental bronchus","Bronchus"),
  c("10x 3′ v2","10x 3′ v3"),
  c("Female","Male"),
  c("African American","Hispanic or Latin","Unknown")
)
expected <- c(4601,10389,3577,206,1477,2390,4804,634,5139,536,1643,900,254,870,2401,254,3430,643,3209,2713,4836,6247,295,14943,82,2303,4142,619,523,79,180,6246,3420,107,135,2916,1544,2355,719,1249,4734,783,502,6759)


read_panel <- function(folder, original=NULL) {
  path <- if (is.null(original)) file.path(folder,paste0(stem,".csv")) else original
  d <- read.csv(path,check.names=FALSE,stringsAsFactors=FALSE,na.strings="",comment.char="")
  stopifnot(nrow(d)==115788L,!anyNA(d),identical(names(d),c("row_index1","UMAP_1","UMAP_2",
              "cell_type",tracks)))
  d <- d[order(d$row_index1),]
  stopifnot(identical(d$row_index1,seq_len(nrow(d))),
            all(is.finite(d$UMAP_1)),all(is.finite(d$UMAP_2)))
  d$grp <- match(d$cell_type,groups)
  n <- tabulate(d$grp,nbins=length(groups))
  stopifnot(!anyNA(d$grp),all(n==expected))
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
  stopifnot(sum(vapply(counts,function(z)sum(z>0L),integer(1)))==510L)
  list(cells=d,counts=counts,n=n)
}

# Evaluate one 2-D Gaussian KDE with Scott's full covariance. The 200 x 200
# output grid is the tutorial grid. Linear binning and FFT convolution on
# a 4x finer, padded lattice avoid 4.6 billion kernel evaluations.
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
  cx <- 78; cy <- 75; R <- 50.5; cloud <- 48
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
    if(halo) for (k in seq_along(s)) halo_line(s[k],x[k],y[k],size)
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
  # The original unit circle would cover 412 tail points. The entire
  # Cartesian point layer and its density contours receive the same inset.
  stopifnot(max(sqrt(d$x^2+d$y^2))*cloud+.125<R)
  # Keep the authors' point opacity and overplotting order.
  add(circleGrob(X(cx+cloud*d$x),Y(cy-cloud*d$y),r=unit(.125,"mm"),
                 gp=gpar(fill=paste0(clrs[d$grp],"40"),col=NA)))
  den <- density_map(d$x,d$y)
  for (k in contourLines(den,levels=c(.2,.3)))
    line(cx+cloud*k$x,cy-cloud*k$y,"#A68A50",.60)

  # Arc extent is logarithmic. Fractions within each arc are linear and
  # separately sorted by track. No cell-by-cell correspondence between rings.
  span <- (360-12-2*(length(groups)-1))*log10(n)/sum(log10(n))
  from <- 6+c(0,head(cumsum(span+2),-1)); to <- from+span
  stopifnot(abs(tail(to,1)-354)<1e-8)
  starts <- R*(1.035+.004+(0:4)*.029)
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
    # Keep all integer ticks, selectively letter them on the narrow arcs.
    hit <- tick %% 2 == 0 | n[j]<100
    dy <- rep(0,length(tick))
    if(j==3) dy[1] <- -.25
    if(j==2) dy[5] <- .35
    if(j==25) dy[1:2] <- c(.06,.61)
    lab(xx(ang[hit],rt+1.78),yy(ang[hit],rt+1.78)+dy[hit],tick[hit],6,col="#374552")
  }
  s <- (starts+ends)/2
  add(segmentsGrob(X(cx+s),Y(yy(4.7,s)),X(cx+s),Y(cy-1.6),
                 gp=gpar(col="#9FABB3",lwd=.34)))
  add(segmentsGrob(X(cx+s),Y(cy+1.6),X(cx+s),Y(yy(-4.7,s)),
                 gp=gpar(col="#9FABB3",lwd=.34)))
  lab(cx+s,rep(cy,5),1:5,6)
  # The short names have fixed offsets relative to the
  # centre in millimetres. Review both anchors and labels for a new embedding.
  tx <- cx+c(18.3,-8.5,-11,-37.9,3,31.7,-17.2,-24.0,-32.0,-32.5,19.7,21.5,4.8,-13.5,-30.3,-21.5,7.0,-10.8,17.4,-25.9,-1.8,9.8,25.8,26.1,-16,3.0,32.2,-11.2,22.2,10.7,20.3,2.0,15,40.6,-19.9,-8.5,1,0.9,12.3,35.5,6.8,3,-3.4,-3.3)
  ty <- cy+c(-31.5,-24.5,-29.6,-16.7,-23.4,-10.4,11.3,6.0,-7.8,17.5,-18.7,24.2,-5.6,-5.07,1.4,-1.0,7.7,-38.1,-11.8,-18.3,-30.0,-15.3,4.7,13.2,-11.3,-36.2,-22.5,6.5,-38.4,-23.4,34.8,34.2,1.7,7.4,27.6,16.2,25.5,12.2,28.7,-5.8,18.6,-10.1,2.2,-1.45)
  width_mm <- function(s,size=6.5) {
    info <- systemfonts::glyph_info(strsplit(s,"",fixed=TRUE)[[1]],path=face,size=2048)
    sum(info$x_advance)*size*25.4/(72*2048)
  }
  centre <- function(idx) {
    x <- cx+cloud*d$x[idx];y <- cy-cloud*d$y[idx]
    i <- which.min((x-median(x))^2+(y-median(y))^2)
    c(x[i],y[i])
  }
  centres <- t(vapply(split(seq_along(d$grp),d$grp),centre,numeric(2)))
  # Draw to an observed cell near its own group medians. Skip short lines
  # that would end underneath the text or its small white keyline.
  for(j in seq_along(groups)) {
    dest <- c(tx[j],ty[j])
    delta <- centres[j,]-dest
    extent <- c(width_mm(labels[j])/2+.42,1.53)
    target <- dest+pmax(-extent,pmin(extent,delta))
    if(sum((centres[j,]-target)^2)>.55^2)
      line(c(centres[j,1],target[1]),c(centres[j,2],target[2]),"#546476",.46)
  }
  lab(tx,ty,labels,halo=TRUE)

  # The text lies outside the tick marks. Break only at word boundaries.
  # At the two poles neighbouring names use staggered baselines.
  angles <- (from+to)/2
  dx <- dy <- numeric(length(groups))
  dx[c(8,9,11:14,33:35)] <- c(1.7,.5,-.1,-.7,-.35,-.95,-1.9,-.2,2.35)
  dy[c(10,12,35)] <- c(-4.65,-4.35,1.25)
  for (j in seq_along(groups)) {
    words <- strsplit(outer_names[j],"/",fixed=TRUE)[[1]]
    a <- angles[j];c0 <- cos(a*pi/180);s0 <- sin(a*pi/180)
    pole <- abs(c0)<=.48
    just <- if(pole) .5 else as.integer(c0<0)
    rho <- if(pole) 66.8 else 65
    x <- xx(a,rho)+dx[j]
    y <- yy(a,rho)+dy[j]-sign(s0)*1.30*(length(words)-1)*(abs(s0)>.30)
    e <- if(pole) c(x,y+sign(s0)*(1.51+1.30*(length(words)-1))) else
         c(x-sign(c0)*.55,y+sign(s0)*(length(words)-1)*1.30*(abs(s0)>.30))
    line(c(xx(a,rt+3.20),e[1]),c(yy(a,rt+3.20),e[2]),"#8193A2",.41)
    lab(x,y+2.6*(seq_along(words)-mean(seq_along(words))),words,just=just)
  }

  # Number the horizontal opening from the inside out. Repeating field
  # names beside every key made the original legend unnecessarily dense.
  x0 <- 155.75
  y0 <- 36.0
  lab(x0-1.5,y0,"Arc scale",6.5,just=0)
  lab(x0+10.2,y0,"log",6.5,just=0)
  lab(x0+13.4,y0+.65,"10",6,just=0)
  lab(x0+15.94,y0,"(n)",6.5,just=0)
  y0 <- y0+6.8
  for (i in seq_along(tracks)) {
    add(circleGrob(X(x0),Y(y0),r=unit(1.46,"mm"),gp=gpar(fill="#465766",col=NA)))
    lab(x0,y0,i,6,col="white");lab(x0+2.7,y0,headings[i],6.5,just=0)
    y <- y0+seq_along(keys[[i]])*3.95
    add(rectGrob(x=X(x0),y=Y(y),width=unit(2.85,"mm"),height=unit(2.85,"mm"),
                 gp=gpar(col="#ffffff",lwd=.16,fill=bands[[i]])))
    lab(x0+2.7,y,keys[[i]],6,just=0,col="#253949")
    y0 <- tail(y,1)+6.5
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
