# Bai et al. Ecology and Evolution Fig.1c, doi:10.1002/ece3.74908
# Standalone redraw of visible proportions digitised from journal pixels.
# No full-sample Q files or individual identity mapping. See LEARN.md.
# Rscript --vanilla MultiK_Fig1c.R [input_dir] [output_dir]
# For measured Q: see read_native() and the seven-region layout constraints.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#171D25"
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

stem <- "MultiK_Fig1c"
w <- 180
h <- 100
axis_pt <- 10
key_pt <- 8.8
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(21,1,5),y=c(4,1,81),w=c(154,173,170),h=c(67.7,79,17))
cols <- c("#1969BB","#FAC716","#42A53D","#B976A5","#F43F3B","#4FC8D4")
check_q <- function(q,meta) {
  stopifnot(nrow(meta)==7,!anyNA(meta),!anyDuplicated(meta$region),
            all(meta$n_qc>0),all(meta$n_qc==as.integer(meta$n_qc)),
            all(grepl("^#[0-9a-fA-F]{6}$",meta$colour)))
  n <- sum(meta$n_qc)
  stopifnot(nrow(q)==n*18,all(c("slot","region","component","K","q") %in% names(q)),
            !anyDuplicated(q[c("K","slot","component")]),!anyNA(q),
            all(is.finite(q$q)),all(q$q>=0 & q$q<=1))
  q <- q[order(q$K,q$slot,q$component),]
  for(k in 3:6) {
    t <- q[q$K==k,]
    stopifnot(nrow(t)==n*k,all(t$slot==rep(seq_len(n),each=k)),
      all(t$component==rep(seq_len(k),n)),all(t$region==rep(rep(meta$region,meta$n_qc),each=k)),
      all(abs(rowSums(matrix(t$q,ncol=k,byrow=TRUE))-1)<1e-5))
  }
  q
}
read_native <- function(folder,meta) {
  # K-specific FAMs MUST describe the actual row order of their partner Q files.
  members <- read.csv(file.path(folder,"samples.csv"),colClasses="character")
  key <- function(f,i) paste(f,i,sep="\t")
  keys <- key(members$FID,members$IID)
  stopifnot(!anyNA(members),length(keys)==nrow(members),!anyDuplicated(keys),
            all(members$region %in% meta$region),length(keys)==sum(meta$n_qc))
  m <- lapply(3:6,function(k) {
    fam <- read.table(file.path(folder,paste0(k,".fam")),colClasses="character",comment.char="",quote="")
    ids <- key(fam[,1],fam[,2])
    a <- as.matrix(read.table(file.path(folder,paste0(k,".Q")),colClasses="numeric"))
    stopifnot(!anyDuplicated(ids),setequal(ids,keys),nrow(a)==length(ids),ncol(a)==k,
              all(is.finite(a)),all(a>=0 & a<=1),all(abs(rowSums(a)-1)<1e-5))
    a[match(keys,ids),,drop=FALSE]
  })
  # As in the author's draft R code, compute one order at K=4, never sort the rows separately.
  ord <- order(match(members$region,meta$region),max.col(m[[2]],ties.method="first"),-apply(m[[2]],1,max))
  do.call(rbind,lapply(3:6,function(k) data.frame(K=k,slot=rep(seq_along(ord),each=k),
    region=rep(members$region[ord],each=k),component=rep(seq_len(k),length(ord)),
    q=as.vector(t(m[[k-2]][ord,,drop=FALSE])))))
}
make_plot <- function(folder) {
  meta <- read_input(folder,"regions.csv")
  native <- any(file.exists(file.path(folder,c("samples.csv",paste0(3:6,".Q"),paste0(3:6,".fam")))))
  if(native && file.exists(file.path(folder,paste0(stem,".csv")))) stop("Separate native and digitized input folders.")
  q <- check_q(if(native)read_native(folder,meta) else read_input(folder,paste0(stem,".csv")),meta)
  width_mm <- 154
  dx <- width_mm/sum(meta$n_qc)
  mid <- 21+dx*(cumsum(meta$n_qc)-meta$n_qc/2)
  extent <- function(s,b=FALSE,size=axis_pt) systemfonts::string_width(s,family=font,weight=if(b)"bold" else "normal",size=size,res=2540)/100
  gaps <- function(pos,ww) head(pos+ww/2,-1)+.45 < tail(pos-ww/2,-1)
  stopifnot(all(gaps(mid,extent(meta$region,TRUE))))
  with(page(),{
    for (k in 3:6) {
      top <- 4+(k-3)*17.7
      ht <- 14.6
      z <- q[q$K==k,]
      # Opaque underlay keeps PDF antialiasing at adjacent bar edges off white.
      runs <- rle(max.col(matrix(z$q,ncol=k,byrow=TRUE),ties.method="first"))
      box(21+dx*(cumsum(runs$lengths)-runs$lengths),top,dx*runs$lengths,ht,cols[runs$values])
      accum <- ave(z$q,z$slot,FUN=cumsum)
      # Bridge only the intersection of identical neighbouring fills. No change to bar extents.
      u <- seq_len(nrow(z)-k)
      high <- pmin(accum[u],accum[u+k])
      low <- pmax(accum[u]-z$q[u],accum[u+k]-z$q[u+k])
      a <- which(high-low>1e-8)
      box(21+dx*(z$slot[a]-.45),top+ht*(1-high[a]),.9*dx,ht*(high[a]-low[a]),cols[z$component[a]])
      j <- which(z$q>0)
      box(21+dx*(z$slot[j]-1),top+ht*(1-accum[j]),dx,ht*z$q[j],cols[z$component[j]])
      box(21,top,width_mm,ht,col="#384048",lwd=.46)
      txt(7.4,top+ht/2,paste0("K=",k),bold=TRUE)
      txt(19.2,c(top+1.4,top+ht-1.4),c("1","0"),adj=1)
    }
    txt(mid,76.2,meta$region,axis_pt,col=meta$colour,bold=TRUE)
    for(ii in list(1:4,5:7)) {
      y <- if(ii[1]==1)84.5 else 93.4
      cw <- extent(meta$region[ii],TRUE,key_pt)
      ww <- 5.1+cw+1.65+extent(meta$label[ii],FALSE,key_pt)
      gap <- if(length(ii)==4)6 else 10
      start <- (w-sum(ww)-(length(ii)-1)*gap)/2
      if(start<2)stop("Legend too wide for this page")
      xx <- start+cumsum(ww+gap)-ww-gap
      box(xx,y-1.8,3.6,3.6,meta$colour[ii])
      txt(xx+5.1,y,meta$region[ii],key_pt,adj=0,bold=TRUE)
      txt(xx+5.1+cw+1.65,y,meta$label[ii],key_pt,adj=0)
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
