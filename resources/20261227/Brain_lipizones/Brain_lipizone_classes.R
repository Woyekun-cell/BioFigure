# Brain lipizones | Fig. 2a–c, Fusar Bassini et al., Nature (2026)
# https://doi.org/10.1038/s41586-026-11050-0
# New implementation. Data from https://zenodo.org/records/15379565
# Rscript --vanilla Brain_lipizones.R . rerun
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
if(!font %in% systemfonts::system_fonts()$family)stop("Install Arial before plotting.")
ink <- "#233344"
stem <- "Brain_lipizones"
w <- 183; h <- 149; axis_pt <- 6.1
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(2.1,1,2.1),y=c(4.6,1,77),
                           w=c(178.7,181,178.7),h=c(142.4,75,18.3))
export_pdf <- function(p, path, paper_w=183, paper_h=149) {
  if (capabilities("aqua")) {
    # The Quartz PDF device used here draws rasterGrob rows bottom up.
    # Reverse only in this output device. PNG and Cairo keep native row order.
    g <- p$layers[[1]]$geom_params$grob
    for(i in seq_along(g$children)) {
      z <- g$children[[i]]
      if(inherits(z,"rastergrob")){
        a <- z$raster
        z$raster <- a[rev(seq_len(nrow(a))), ,drop=FALSE]
        g$children[[i]] <- z
      }
    }
    p$layers[[1]]$geom_params$grob <- g
    grDevices::quartz(type = "pdf", file = path, width = paper_w/25.4, height = paper_h/25.4, family = font, bg = "white")
  } else {
    grDevices::cairo_pdf(filename = path, width = paper_w/25.4, height = paper_h/25.4, family = font, bg = "white")
  }
  on.exit(dev.off())
  print(p)
}


# Positions in mm from the upper left. Scale data before composing the layers.
page <- function() {
  g <- list()
  put <- function(ob) {
    if(!is.null(ob$gp$lwd))ob$gp$lwd <- ob$gp$lwd*mag
    if(!is.null(ob$gp$fontsize))ob$gp$fontsize <- ob$gp$fontsize*mag
    g[[length(g)+1L]] <<- ob; invisible(NULL)}
  X <- function(a) unit((a-ox)/w,"npc")
  Y <- function(b) unit(1-(b-oy)/h,"npc")
  seg <- function(x,y,to,b,col=ink,lwd=.55,lt=1) put(segmentsGrob(X(x),Y(y),X(to),Y(b),gp=gpar(col=col,lwd=lwd,lty=lt,lineend="butt")))
  box <- function(x,y,dx,dy,fill=NA,col=NA,lwd=.4) put(rectGrob(X(x),Y(y),unit(dx/w,"npc"),unit(dy/h,"npc"),just=c(0,1),gp=gpar(fill=fill,col=col,lwd=lwd)))
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.95)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

# Physical coordinates, no interpolation across gaps. The radius is in registered mm.
slice_pixels <- function(a,cols,edges,scale,diameter=.052) {
  cx <- mean(range(a$z_mm)); cy <- mean(range(a$y_mm))
  px <- 25.4/600/scale
  nx <- ceiling((diff(range(a$z_mm))+.05)/px)
  ny <- ceiling((diff(range(a$y_mm))+.05)/px)
  xy <- expand.grid(z=cx+(seq_len(nx)-(nx+1)/2)*px, y=cy+(seq_len(ny)-(ny+1)/2)*px)
  nearest <- RANN::nn2(as.matrix(a[,c("z_mm","y_mm")]),as.matrix(xy),k=1)
  ii <- as.vector(nearest$nn.idx)
  rgbx <- cols[a$column[ii]]
  if(edges) {
    mask <- a$boundary[ii]==1L
    rgbx[mask] <- "#D7D8D8"
  }
  rgbx[nearest$nn.dists[,1]>diameter/2] <- "#FFFFFF"
  matrix(rgbx,nrow=ny,ncol=nx,byrow=TRUE)
}
make_plot <- function(input,view="all",mag=1,folder=NULL) {
  stopifnot(view%in%c("all","group","order","tree"))
  w <- switch(view, group=72, order=112, 183)
  h <- switch(view, group=63.6, order=63.6, tree=85.4, 149)
  ox <- if(view=="order")71 else 0
  oy <- if(view%in%c("group","order"))85.4 else 0
  gettab <- function(f) read.csv(file.path(input,paste0(f,'.csv')),check.names=FALSE,
                             stringsAsFactors=FALSE,colClasses="character",encoding="UTF-8")
  leaf <- gettab('lipizones'); subkey <- gettab('subclasses'); sched <- gettab('slices')
  counts <- gettab('division_counts'); weights <- gettab('division_weights'); sw <- gettab('palette')
  group <- subset(sw,role=='group'); av <- subset(sw,role=='division')
  grcol <- setNames(group$colour,substring(group$key,6,7))
  ramp <- grDevices::colorRampPalette(sw$colour[sw$role=='ramp'],space="Lab")
  n <- nrow(leaf); leader <- match(leaf$subclass,subkey$subclass)
  stopifnot(n==539L, nrow(subkey)==31L, !anyDuplicated(leaf$lipizone),
            identical(unique(leaf$subclass),subkey$subclass),
            identical(unique(leaf$group),names(grcol)),
            identical(leaf$group,substr(leaf$lipizone,1,2)),
            identical(leaf$lipizone,weights$lipizone),identical(leaf$lipizone,counts$lipizone),
            identical(leaf$lipizone,sort(leaf$lipizone,decreasing=TRUE)),
            all(leaf$subclass==substr(leaf$lipizone,1,5)),all(diff(leader)>=0),
            identical(as.integer(leaf$column),1:n),identical(as.integer(leaf$leaf_order),n:1))
  a <- as.matrix(weights[,av$key]); storage.mode(a)<-"double"
  raw <- as.matrix(counts[,-1]); storage.mode(raw)<-"double"
  assigned <- raw[,av$key]; assigned[assigned<50] <- 0
  stopifnot(max(abs(rowSums(a)-1))<1e-8,max(abs(a-assigned/rowSums(assigned)))<1e-8,
            all(rowSums(raw)==as.integer(leaf$pixels)))
  prop <- as.numeric(leaf$fraction)
  stopifnot(max(abs(prop-rowSums(raw)/sum(raw))) < 1e-9)
  qq<-quantile(prop,c(.05,.95))
  amp <- pmax(0,pmin(1,(prop-qq[1])/diff(qq)))
  stopifnot(max(abs(amp-as.numeric(leaf$bar)))<1e-7)
  con <- gzfile(file.path(input,'map_pixels.csv.gz'),'rt')
  z <- read.csv(con,colClasses=c('integer','integer','numeric','numeric','integer'));close(con)
  stopifnot(nrow(sched)==10L,identical(sched$view,rep(c("group","order"),c(4,6))),
            identical(as.integer(sched$slot),c(1:4,1:6)),
            all(is.finite(z$y_mm)),all(is.finite(z$z_mm)),all(z$column%in%1:n),all(z$boundary%in%0:1))
  # Local variation within each leaf band and the matching abundance bar.
  shades <- numeric(n); base <- subkey$colour[leader]
  for(j in seq_len(nrow(subkey))) {
    ids <- which(leader==j)
    shades[ids] <- if(length(ids)==1) 0 else seq(-.20,.29,length.out=length(ids))
  }
  tone <- function(hex,mix) {
    ch <- t(col2rgb(hex))
    ch <- ch*(1-abs(mix))+255*pmax(0,mix)
    rgb(ch[,1],ch[,2],ch[,3],maxColorValue=255)
  }
  byleaf <- tone(base,shades)
  # A common index and a fixed Lab ramp connect sections and annotations.
  with(page(),{
    tile <- function(img,x,y,dx,dy) put(rasterGrob(as.raster(img),X(x),Y(y),width=unit(dx/w,"npc"),height=unit(dy/h,'npc'),interpolate=FALSE))
    point <- function(x,y,r,co)put(circleGrob(X(x),Y(y),unit(r*mag,"mm"),gp=gpar(col=tone(co,rep(-.24,length(co))),fill=co,lwd=.29)))
    if(view%in%c("all","tree")){
    xa<-15.8; xb<-180.4; step<-(xb-xa)/n; xleft<-xa+step*(0:(n-1))
    ns<-nrow(subkey);pitch<-(xb-xa+4.6)/ns; xc<-xa-4.6+pitch*((1:ns)-.5)
    broad<-substring(subkey$subclass,1,2)
    gb <- sapply(names(grcol),function(k) range(xc[broad==k]))
    centers<-colMeans(gb)
    cls<-c(mean(centers[1:2]),mean(centers[3:4]))
    ln<-'#94A1AC'
    txt(mean(cls),2.8,'539 lipizones',7.35,bold=TRUE)
    seg(cls[1],5.05,cls[2],5.05,ln,.65);seg(cls,5.05,cls,5.95,ln,.65)
    txt(cls,7.45,c('Grey-matter-rich','White matter and mixed'),6.6,bold=TRUE)
    for(gg in list(1:2,3:4))seg(centers[gg[1]],9.55,centers[gg[2]],9.55,ln,.55)
    seg(centers,9.55,centers,10.42,ln,.55)
    txt(centers,11.98,group$label,6.35)
    box(gb[1,]-pitch*.45,13.75,gb[2,]-gb[1,]+pitch*.90,1.86,group$colour,tone(group$colour,rep(-.25,4)),.26)
    point(xc,18.16,1.22,subkey$colour)
    txt(xc+.56,20.94,subkey$name,6.0,1,angle=63)
    # The lower tree has true subclass spans. A single unsplit leaf remains single.
    top<-39.1; foot<-42.65
    drawbranch <- function(nodes,depth) {
      if(length(nodes)==1) {
        ids<-which(leader==nodes)
        return(c(mean(xleft[ids])+step/2,foot))
      }
      left<-nodes[substring(subkey$subclass[nodes],depth,depth)=='2']
      right<-setdiff(nodes,left)
      if(!length(left)||!length(right))return(drawbranch(nodes,depth+1))
      l<-drawbranch(left,depth+1);r<-drawbranch(right,depth+1)
      lev<-top+(depth-3)*1.17
      seg(l[1],lev,r[1],lev,'#546575',.56);seg(c(l[1],r[1]),lev,c(l[1],r[1]),c(l[2],r[2]),'#546575',.56)
      c((l[1]+r[1])/2,lev)
    }
    for(gid in names(grcol))drawbranch(which(broad==gid),3)
    widths<-tabulate(leader,nbins=ns)*step
    box(xa+cumsum(widths)-widths,foot,widths,1.25,subkey$colour)
    box(xa,foot,xb-xa,1.25,col='#425369',lwd=.2)
    tile(matrix(byleaf,nrow=1),mean(c(xa,xb)),45.67,xb-xa,2.16)
    box(xa,44.59,xb-xa,2.16,col='#425369',lwd=.20)
    txt(xa-1.35,43.12,'Subclass',6.1,1)
    txt(xa-1.35,45.86,'Lipizone',6.1,1)
    # An exact 13-part stack per lipizone. Rasterize only the strip to avoid PDF hairlines.
    ht<-449L; stripe<-vapply(1:n,function(k) av$colour[findInterval(((1:ht)-.5)/ht,cumsum(a[k,]))+1L],character(ht))
    tile(stripe,mean(c(xa,xb)),57.02,xb-xa,18.12)
    box(xa,47.96,xb-xa,18.12,col='#4B6274',lwd=.27)
    txt(xa-1.35,55.67,'Allen',6.1,1);txt(xa-1.35,58.36,'division',6.1,1)
    p<-which(amp>0);box(xleft[p],66.65,step*.888,amp[p]*8.42,byleaf[p])
    seg(xa,66.57,xb,66.57,'#4B6274',.3)
    txt(xa-1.35,69.2,'Relative',6.1,1);txt(xa-1.35,71.91,'abundance',6.1,1)
    # Read across both lines in the same order as the stack.
    ax<-c(4.4,29.2,53.2,78.7,105.5,135,158.3, 4.4,29.2,53.2,78.7,105.5,135)
    ay<-rep(c(78.55,82.18),c(7,6))
    point(ax,ay,.92,av$colour);txt(ax+1.68,ay,av$label,6.0,0)
    }
    if(view=="all")seg(2.8,85.05,180.25,85.05,'#BBC6CD',.4)
    if(view%in%c("all","group")){
    gx<-c(5,5,37.4,37.4);gy<-c(88.78,92.7,88.78,92.7)
    point(gx,gy,1.05,group$colour);txt(gx+1.85,gy,group$label,6.1,0)
    }
    if(view%in%c('all','order')){
    txt(73.8,87.68,'Lipidomic order',6.1,0)
    ra<-92.4;rb<-179.5
    tile(matrix(ramp(n),nrow=1),(ra+rb)/2,87.73,rb-ra,1.74)
    box(ra,86.86,rb-ra,1.74,col='#324456',lwd=.24)
    pos<-sapply(c('11112','21120','22221'),function(k)mean(as.integer(leaf$leaf_order[leaf$subclass==k])))
    at<-ra+(rb-ra)*(pos-.5)/n
    seg(at,88.6,at,90.48,ink,.35)
    for(j in 1:3)txt(c(at[1]-3,at[2],179.9)[j],92.16,c('Core callosal WM','Subcortical plate','Cerebellar granule cells')[j],6.0,c(0,.5,1)[j])
    }
    # Keep the CCF axes physically isotropic across both views.
    scale<-3.25
    pxmm<-25.4/600
    for(i in seq_len(nrow(sched))) {
      if(view!="all" && view!=sched$view[i])next
      k<-as.integer(sched$slot[i]);s<-as.integer(sched$section[i])
      dd<-z[z$section==s,];stopifnot(nrow(dd)==as.integer(sched$pixels[i]))
      catmap<-sched$view[i]=='group'
      xs<-if(catmap)c(18.8,52.9) else c(91.4,126.8,162.2)
      cvec<-if(catmap)unname(grcol[leaf$group]) else ramp(n)[as.integer(leaf$leaf_order)]
      mat<-slice_pixels(dd,cvec,catmap,scale*mag)
      if(!is.null(folder))single_map(mat,catmap,k,folder,mag)
      x<-xs[(k-1)%%length(xs)+1];y<-c(107.5,133.6)[(k-1)%/%length(xs)+1]
      tile(mat,x,y,ncol(mat)*pxmm/mag,nrow(mat)*pxmm/mag)
    }
    plot()
  })
}

# Export every view on an independent device. Names describe the content or the
# original layout. Section identifiers belong only in the data table.
write_panel <- function(input, out, view, filename, paper, mag=1) {
  folder <- out
  dir.create(folder,showWarnings=FALSE,recursive=TRUE)
  p <- make_plot(input,view,mag,NULL)
  width <- paper[1]*mag
  height <- paper[2]*mag
  path <- file.path(folder,filename)
  ragg::agg_png(paste0(path,".png"),width=width,height=height,
                units="mm",res=600,background="white")
  print(p)
  invisible(dev.off())
  export_pdf(p,paste0(path,".pdf"),width,height)
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt)>1) opt[2] else input
  write_panel(input,out,"group","Brain_lipizone_classes",c(72,63.6),1.8)
}
