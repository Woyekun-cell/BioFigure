# Cheng et al. | Nature Communications 2025 | Fig. 5a | 10.1038/s41467-025-62234-7
# https://www.nature.com/articles/s41467-025-62234-7/figures/5
# https://github.com/zhangli-tools/Wilms-tumor/blob/32579ec2c26792cc2c7b1f7382c87571d24c912f/Figure-5/Figure-5.R#L21-L84
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-025-62234-7/MediaObjects/41467_2025_62234_MOESM10_ESM.xlsx
# Author Source Data Fig. 5a. Split the 24 row names into stage and assay. Use four published mean scores and six unadjusted pairwise P values per row. Coordinates and edges follow the panel.
# Adapt Figure-5.R lines 21-84. Use the two ComplexHeatmap objects, RNA first, decorate the P matrix by the original four cutoffs and move each stage into the published tree. Use the group means of scaled scores. Color by -log10(P) only once.
# No new ssGSEA, rescaling, tests or inference. Stromal progenitors is a branch label only. Coordinates are layout data, not a measured variable.
# Requires Arial, ggplot2, grid, ragg, systemfonts, circlize, ComplexHeatmap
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
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))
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

stem <- "Kidney_Fig5a"
w <- 182
h <- 117
axis_pt <- 8.2
key_pt <- 6.25
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,1,110),y=c(6,1,57),w=c(174,180,70),h=c(109,115,58))

suppressPackageStartupMessages({library(ComplexHeatmap);library(circlize)})
# Render the two linked heatmaps to a null device to get their computed
# slice/column order and color assignment. The page below moves those tiles
# into the publication layout without changing their relative geometry.
linked <- function(left,right) {
  grDevices::pdf(NULL,width=10,height=10)
  on.exit(dev.off())
  ht <- draw(left + right, show_heatmap_legend=FALSE, show_annotation_legend=FALSE)
  rows <- lapply(row_order(ht),unname)
  stopifnot(identical(unname(unlist(rows)),seq_len(nrow(left@matrix))))
  tiles <- lapply(ht@ht_list,function(z) {
    co <- unname(unlist(column_order(ht,name=z@name)))
    stopifnot(identical(co,seq_len(ncol(z@matrix))))
    map_to_colors(z@matrix_color_mapping,z@matrix[,co,drop=FALSE])
  })
  list(rows=rows,tiles=unname(tiles))
}
make_plot <- function(folder) {
  v <- read_input(folder,"stages.csv")
  nodes <- read_input(folder,"development.csv")
  nodes <- nodes[order(nodes$y,nodes$x),]
  groups <- c("NAT","S1","S2","S3")
  cmps <- combn(groups,2,function(x)paste(x,collapse=".vs."))
  a <- nodes[!is.na(nodes$stage),]
  assay <- c("RNA","Protein")
  lookup <- paste(rep(a$stage,each=2),assay)
  ids <- paste(v$stage,v$omics)
  stopifnot(nrow(a)==12L, nrow(nodes)==13L,!anyDuplicated(nodes$node),!anyDuplicated(a$stage),
            all(na.omit(nodes$parent) %in% nodes$node),!anyDuplicated(ids),setequal(ids,lookup))
  v <- v[match(lookup,ids),]
  score <- as.matrix(v[,groups])
  raw_p <- as.matrix(v[,cmps])
  stopifnot(all(is.finite(score)),max(abs(score))<=3,all(raw_p>0 & raw_p<=1))
  log_p <- -log10(raw_p)
  upper <- max(32,4*ceiling(max(log_p)/4))
  # Original unadjusted significance levels. Draw centered dots and raise no new tests.
  symbols <- matrix("",nrow=nrow(v),ncol=6)
  symbols[raw_p<.1] <- "·"; symbols[raw_p<.05] <- "*"
  symbols[raw_p<.01] <- "**"; symbols[raw_p<.001] <- "***"
  # Signed scores and evidence magnitude have different palettes.
  sc <- colorRamp2(c(-3,-1.5,0,1.5,3),c("#392D85","#938BC9","#F9F9F9","#46B4A2","#006F66"))
  pv <- colorRamp2(c(0,3,10,20,upper),c("#FCF2DF","#FBD191","#F7A94C","#E27B26","#A9420C"))
  split <- factor(v$stage,levels=a$stage)
  half <- function(m,key,col) Heatmap(m,name=key,col=col,cluster_rows=FALSE,cluster_columns=FALSE,
    row_split=split,cluster_row_slices=FALSE,show_row_names=FALSE,show_column_names=FALSE,
    use_raster=FALSE,row_title=NULL,border=TRUE)
  z <- linked(half(score,"Score",sc),half(log_p,"Pvalue",pv))
  # Match each slice to its node instead of assuming spreadsheet order.
  u <- 3.30; gap <- .88; span <- 10*u+gap
  edges <- "#334656"
  with(page(),{
    tile <- ggplot()+scale_fill_identity()
    for(j in seq_len(nrow(a))) {
      rows <- z$rows[[j]]
      stopifnot(all(v$stage[rows]==a$stage[j]))
      l <- a$x[j]-span/2; y <- a$y[j]
      cx <- l+(1:10-.5)*u+c(rep(0,4),rep(gap,6))
      cy <- y+c(-.5,.5)*u
      tab <- expand.grid(y=h-cy,x=cx)
      tab$fill <- c(z$tiles[[1]][rows,],z$tiles[[2]][rows,])
      tile <- tile+geom_tile(data=tab,aes(x=x,y=y,fill=fill),width=u,height=u,colour="#FFFFFF",linewidth=.12)
      box(l,y-u,4*u,2*u,NA,edges,.42)
      box(l+4*u+gap,y-u,6*u,2*u,NA,edges,.42)
      sig <- c(symbols[rows,]); hit <- sig!=""
      tx <- tab$x[9:20][hit]; ty <- h-tab$y[9:20][hit]
      fg <- ifelse(c(log_p[rows,])[hit] > 19,"white","#462C17")
      txt(tx,ty+ifelse(sig[hit]=="·",0,.50),sig[hit],6.5,col=fg,bold=TRUE)
    }
    label <- gsub("|","\n",nodes$label,fixed=TRUE)
    ly <- ifelse(is.na(nodes$stage),nodes$y,nodes$y-u-3.2-ifelse(grepl("\n",label),1.5,0))
    top <- ly-2.4-ifelse(grepl("\n",label),1.6,0)
    bottom <- nodes$y+ifelse(is.na(nodes$stage),2.5,u)
    for(k in unique(na.omit(nodes$parent))) {
      i <- match(k,nodes$node); js <- which(nodes$parent==k)
      x <- nodes$x[i]; xx <- nodes$x[js]
      yy <- bottom[i]+.38*(min(top[js])-bottom[i])
      seg(x,bottom[i],x,yy,edges,.62)
      if(length(js)>1) seg(min(xx),yy,max(xx),yy,edges,.62)
      for(j in js){
        xx <- nodes$x[j]
        seg(xx,yy,xx,top[j]-.85,edges,.62)
        poly(xx+c(-.65,0,.65),top[j]+c(-1.38,0,-1.38),edges)
      }
    }
    txt(nodes$x,ly,label)
    # Compact reading key. Example colors come from the "S-shaped body" data.
    put(roundrectGrob(X(110),Y(57.4),X(68.8),unit(56.8/h,"npc"),just=c(0,1),r=unit(2,"mm"),
                      gp=gpar(fill="#FBFCFD",col="#BBC8D0",lwd=.5)))
    rr <- z$rows[[match("S-shaped body",a$stage)]]
    u2 <- 4.05; k1 <- 124.5; k2 <- 150.5; ky <- 64
    txt(c(k1+2*u2,k2+3*u2),60.9,c("Scaled score","Pairwise P"),6.8)
    txt(k1-1.6,ky+u2*c(.5,1.5),assay,key_pt,1)
    keys <- c(k1+u2*(0:3),k2+u2*(0:5))
    box(rep(keys,each=2),ky+rep(c(0,u2),10),u2,u2,c(z$tiles[[1]][rr,],z$tiles[[2]][rr,]),"white",.55)
    txt(keys+u2/2,ky+2*u2+1.45,c(groups,gsub(".vs."," vs ",cmps,fixed=TRUE)),key_pt,1,angle=57)
    marks <- c("·","*","**","***");yrow <- 92.3+5.5*(0:3)
    txt(119,yrow+c(0,.48,.48,.48),marks,6.7,bold=TRUE)
    txt(122,yrow,paste("P <",c("0.1","0.05","0.01","0.001")),6.4,0)
    key <- function(x,nm,fn,brks){
      if(nm=="Score") txt(x+3,87.6,nm,6.6) else {
        txt(x+1.42,87.45,"−log",6.6,1)
        txt(x+2.72,88.05,"10",key_pt)
        txt(x+4.06,87.45,"(P)",6.6,0)
      }
      box(x,90.8+18*(0:179)/180,3.1,.13,fn(seq(max(brks),min(brks),length.out=180)))
      yy <- 108.8-18*(brks-min(brks))/diff(range(brks))
      seg(x+3.1,yy,x+3.85,yy,ink,.36)
      txt(x+4.8,yy,sub("^-","−",brks),key_pt,0)
    }
    key(143.5,"−log10(P)",pv,seq(0,upper,length.out=5))
    key(164,"Score",sc,c(-3,0,3))
    plot(tile)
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
