# OmicVerse, plot1cell, Scale 4. Lung all cells and nuclei (tutorial release 2.2.1rc1).
# https://omicverse.readthedocs.io/en/stable/Tutorials-plotting/t_plot1cell.html#scale-4-200-k-cells-lung-all-cells-and-nuclei
# https://github.com/Starlitnightly/omicverse/blob/master/omicverse/pl/_plot1cell.py
# CELLxGENE 769fff4f-099a-46e1-917b-06ce1fee858a.h5ad. Plotted fields only.
# The two coordinates were read from obsm/X_umap_Harmony_scDonor_snBatch.
# row_index1 is the 1-based position in the supplied object. No genes or counts are used.
# Run: Rscript --vanilla Lung_Ring.R [input_folder] [output_folder]
# Requires Arial and R packages ggplot2, systemfonts, ragg. Keep Lung_Ring.csv beside this file.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
stem <- "Lung_Ring"
w <- 183; h <- 144
font <- "Arial"
if (!(font %in% systemfonts::system_fonts()$family)) stop("Arial is required.")

# The source uses string order for sectors and within-ring runs, but the stored
# categorical level order for assigning colours and building each key.
groups <- c("AT1","AT2","B_cell","CD4","CD8","Chondrocyte","Ciliated","DC","Endothelia_lymphatic","Endothelia_vascular","Epi_Basal","Epi_secretory","Erythrocyte","Fibroblast","ILC","Macrophage_alveolar","Macrophage_other","Mast_cell","Monocyte","Muscle","NK","Submucosal_Glands","TNK")
labels <- c("AT1","AT2","B cell","CD4","CD8","Chondrocytes","Ciliated","DC","Lymphatic EC","Vascular EC","Basal epithelium","Secretory epithelium","Erythrocytes","Fibroblasts","ILC","Alveolar macrophages","Other macrophages","Mast cells","Monocytes","Muscle","NK","Submucosal glands","TNK")
clrs <- c("#215C80","#955486","#CB77A7","#77AC4F","#297953","#12959C","#57AEB2","#D86094","#941552","#E9A011","#E2695B","#318DC1","#BC777C","#A6A848","#7862A6","#544493","#44A7D2","#93651E","#968664","#938CB0","#D0A473","#D59D62","#558A74")
tracks <- c("Smoking status","BMI range","Age range","tissue","assay","sex")
headings <- c("Smoking status","BMI (kg/m²)","Age (years)","Tissue","Assay","Sex")
levels0 <- list(
  c("current","non","past","unknown"),
  c("20-24","25-30","30-34","35-40"),
  c("25-30","35-40","55-60","60-64","65-70","75-80"),
  c("lung","bronchus","trachea","upper lobe of left lung","lower lobe of left lung"),
  c("10x 3' v2","10x 5' transcription profiling","10x 3' v3"),
  c("female","male")
)
bands <- list(
  c("#287FBA","#F5A55F","#9A8CC5","#D1D5D9"),
  c("#A3DBCE","#65B6BB","#388F9F","#216082"),
  c("#FFE1AA","#F1BC74","#E59153","#D26841","#B64544","#8A3453"),
  c("#67BDA2","#8296C3","#B1CC63","#E1B181","#A4A6AB"),
  c("#EC868B","#F7CE98","#B8CEE7"),
  c("#198E78","#626575")
)
keys <- list(
  c("Current","Non-smoker","Past","Unknown"),
  c("20–24","25–30","30–34","35–40"),
  c("25–30","35–40","55–60","60–64","65–70","75–80"),
  c("Lung","Bronchus","Trachea","Upper lobe of left lung","Lower lobe of left lung"),
  c("10x 3′ v2","10x 5′ profiling","10x 3′ v3"),
  c("Female","Male")
)
expected <- c(7315,18372,4030,12838,11838,2013,3867,2477,3885,20855,8380,3885,328,20515,517,17254,11069,2984,9848,5156,9974,13373,2335)

read_panel <- function(folder, original=NULL) {
  path <- if (is.null(original)) file.path(folder,paste0(stem,".csv")) else original
  d <- read.csv(path,check.names=FALSE,stringsAsFactors=FALSE,na.strings="",comment.char="")
  stopifnot(nrow(d)==193108L,!anyNA(d),identical(names(d),c("row_index1","UMAP_1","UMAP_2",
              "Celltypes_master_higher_immune",tracks)))
  d <- d[order(d$row_index1),]
  stopifnot(identical(d$row_index1,seq_len(nrow(d))),
            all(is.finite(d$UMAP_1)),all(is.finite(d$UMAP_2)))
  d$grp <- match(d$Celltypes_master_higher_immune,groups)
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
  stopifnot(sum(vapply(counts,function(z)sum(z>0L),integer(1)))==539L)
  list(cells=d,counts=counts,n=n)
}

# Evaluate one 2-D Gaussian KDE with Scott's full covariance. The 200 x 200
# output grid is the tutorial grid. Linear binning and FFT convolution on
# a 4x finer, padded lattice avoid 7.7 billion kernel evaluations.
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
  cx <- 80.25; cy <- 72; R <- 51.5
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
  add(circleGrob(X(cx+R*d$x),Y(cy-R*d$y),r=unit(.130,"mm"),
                 gp=gpar(fill=paste0(clrs[d$grp],"33"),col=NA)))
  den <- density_map(d$x,d$y)
  for (k in contourLines(den,levels=c(.2,.3)))
    line(cx+R*k$x,cy-R*k$y,"#AB8E57",.60)

  # Arc extent is logarithmic. Fractions within each arc are linear and
  # separately sorted by track. No cell-by-cell correspondence between rings.
  span <- (360-12-2*(length(groups)-1))*log10(n)/sum(log10(n))
  from <- 6+c(0,head(cumsum(span+2),-1)); to <- from+span
  stopifnot(abs(tail(to,1)-354)<1e-8)
  starts <- R*(1.035+.004+(0:5)*.029)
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
  lab(cx+s,rep(cy,6),1:6,6)
  # Median-based labels with small, fixed adjustments for this embedding.
  # Use the same display name inside and outside. Wrap at natural word breaks.
  tx <- cx+R*as.numeric(tapply(d$x,d$grp,median))
  ty <- cy-R*as.numeric(tapply(d$y,d$grp,median))
  tx[9] <- tx[9]-4
  tx[c(8,13,15,16,17,18,23)] <- tx[c(8,13,15,16,17,18,23)] + c(-2,-1,-3.5,3,-3,2,1.2)
  ty[c(5,8,13,15,16,17,18,22,23)] <- ty[c(5,8,13,15,16,17,18,22,23)] + c(1,-1,.8,-1,.8,-1,-1.5,-1,-2)
  angles <- (from+to)/2
  for (j in seq_along(groups)) {
    words <- strsplit(labels[j]," ",fixed=TRUE)[[1]]
    inner <- if(j %in% c(9,10,11,12,16,17,22)) words else labels[j]
    lab(tx[j],ty[j]+(seq_along(inner)-mean(seq_along(inner)))*2.42,inner,halo=TRUE)
    outer <- if(j %in% c(9,10,11,12,16,17,22)) words else labels[j]
    a <- angles[j];cos0 <- cos(a*pi/180); sin0 <- sin(a*pi/180)
    just <- if(abs(cos0)<.31) .5 else as.integer(cos0<0)
    anchor <- yy(a,rt+4.2)-sign(sin0)*((length(outer)-1)*1.25 +
                 if(j %in% c(5,7,19)) 2.3 else if(abs(cos0) < .32) .83 else 0)
    lab(xx(a,rt+4.2),anchor+2.5*(seq_along(outer)-mean(seq_along(outer))),outer,just=just)
  }

  # Number the horizontal opening from the inside out. Repeating field
  # names beside every key made the original legend unnecessarily dense.
  x0 <- 155.5
  y0 <- 9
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
