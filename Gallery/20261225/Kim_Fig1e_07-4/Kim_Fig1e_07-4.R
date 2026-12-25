# Aberrant androgen action in prostatic progenitor cells induces oncogenesis and tumor development through IGF1 and Wnt axes.
# https://www.nature.com/articles/s41467-022-32119-0/figures/1
# https://github.com/wk-kim/hAR-OSR1_Prostate_Tumorigenesis/blob/0e61589bd6bbc55f0928da97a1189d23909461ff/Kim_et_al_NatComm_2022_Rcode.R#L392-L398
# https://media.springernature.com/full/springer-static/image/art%3A10.1038%2Fs41467-022-32119-0/MediaObjects/41467_2022_32119_Fig1_HTML.png
# https://pmc-oa-opendata.s3.amazonaws.com/PMC9334353.1/41467_2022_32119_MOESM11_ESM.xlsx
# https://www.ncbi.nlm.nih.gov/geo/query/acc.cgi?acc=GSE164969
# Five source panels registered to the top left plate. 336 graphical glyphs fitted from visible surface colors using low, intermediate and high key positions. The x and y coordinates have display units only. Key computed using Seurat BlendMatrix at 0.1.
# Read Kim R lines 392-398. Use E18.5 subset, RNA, q90 and threshold 0.1 as source design. Fit only visible plate colors. Rebuild paired keys with Seurat, grid and cowplot. q90 is applicable only to new normalized expression inputs.
# Visual reconstruction of the selected first three rows only. No raw reads, count matrix, cell IDs or original embedding used. No expression or coexpression estimates, no cell totals and no statistical inference.
# Requires Arial, ggplot2, grid, ragg, systemfonts, cowplot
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

stem <- "Kim_Fig1e_07-4"
w <- 90
h <- 149
axis_pt <- 8.6
key_pt <- 7
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,1,47),y=c(9,1,3),w=c(84,88,41),h=c(137,146,45))
# For a new data set, use a table with unique cell IDs, fixed UMAP coordinates
# and nonnegative log-normalized RNA (never raw counts or the display slots).
# The new-data route removes the published arrows. It never refits a UMAP.
from_cells <- function(path) {
  b <- read.csv(path, colClasses=c(cell_id="character"),na.strings="",check.names=FALSE)
  cols <- c("UMAP_1","UMAP_2","Osr1","Itga6","Ly6a")
  stopifnot(all(c("cell_id",cols)%in%names(b)),!anyNA(b$cell_id),all(nzchar(b$cell_id)),
            !anyDuplicated(b$cell_id),all(vapply(b[cols],is.numeric,logical(1))),all(is.finite(as.matrix(b[cols]))))
  xy <- as.matrix(b[cols[1:2]])
  width <- max(apply(xy,2,function(x)diff(range(x))))
  if(width==0)stop("Embedding has no extent.")
  xy <- sweep(xy,2,apply(xy,2,function(x)mean(range(x))),"-")*186/width
  slot <- function(x){
    if(any(x<0)||!any(x>0))stop("Each gene requires nonnegative normalized data and positive observations.")
    s <- pmin(x,unname(quantile(x[x>0],.9)))
    if(diff(range(s))==0)stop("Gene has no dynamic range after q90 clipping.")
    as.integer(1+round(9*(s-min(s))/diff(range(s))))
  }
  data.frame(glyph_id=b$cell_id,x_display=105+xy[,1],y_display=105-xy[,2],
             Osr1_slot=slot(b$Osr1),Itga6_slot=slot(b$Itga6),Ly6a_slot=slot(b$Ly6a))
}
make_plot <- function(folder,cell_file=NULL){
  paper <- is.null(cell_file)
  a <- if(paper)read_input(folder,'display_marks.csv') else from_cells(cell_file)
  key <- read_input(folder,'key.csv')
  stopifnot(!anyDuplicated(a$glyph_id),!anyDuplicated(key[c("Osr1_slot","other_slot")]),
    nrow(key)==100L,all(key$Osr1_slot%in%1:10),all(key$other_slot%in%1:10),all(grepl("^#[A-F0-9]{6}$",key$plot_hex)),
    all(unlist(a[4:6])%in%1:10),all(a$x_display>4 & a$x_display<206),all(a$y_display>4 & a$y_display<206))
  lut <- matrix(NA_character_,10,10)
  lut[cbind(key$Osr1_slot,key$other_slot)] <- key$plot_hex
  o <- a$Osr1_slot; it <- a$Itga6_slot; ly <- a$Ly6a_slot
  colors <- list(lut[o,1],lut[1,it],lut[cbind(o,it)],lut[1,ly],lut[cbind(o,ly)])
  with(page(),{
    left <- 3.2; right <- 47; side <- 39.8
    rows <- c(8.5,57.3,106.1)
    green <- '#087E52'; red <- '#C94129'
    gene <- function(x,y,s,col,adj=.5){
      put(textGrob(s,X(x),Y(y),hjust=adj,vjust=.5,gp=gpar(fontfamily=font,fontface="bold.italic",fontsize=axis_pt,col=col)))
    }
    if (paper) txt(2.6,3.6,"e",bold=TRUE)
    gene(left+side/2,4.1,"Osr1",green)
    for(j in 2:3) {
      nm <- c("Itga6","Ly6a")[j-1]; y <- rows[j]-4.5
      gene(left+side/2,y,nm,red)
      mid <- right+side/2-.55
      gene(mid-.82,y,"Osr1",green,1)
      txt(mid,y,"/",col=ink)
      gene(mid+.89,y,nm,red,0)
    }
    # Key and actual points use identical table indices with Osr1 horizontal.
    l <- 57; top <- 10; cell <- 2.9
    txt(l+5*cell,5.8,"Blend threshold 0.1",key_pt)
    for (j in 1:10)for(i in 1:10){
      box(l+(i-1)*cell,top+(j-1)*cell,cell+ifelse(i<10,.11,0),cell+ifelse(j<10,.11,0),lut[i,11-j])
    }
    box(l,top,cell*10,cell*10,NA,ink,.55)
    vv <- seq(2,10,2)
    txt(l+cell*(vv-.5),top+cell*10+2.7,vv,key_pt)
    txt(l-1.25,top+cell*(10.5-vv),vv,key_pt,adj=1)
    txt(l+5*cell,top+cell*10+6.4,"Osr1",key_pt,italic=TRUE)
    txt(l-6.9,top+cell*5,"Other gene",key_pt,angle=90)
    angle <- 2*pi*(0:31)/32
    for (j in 1:5) {
      px <- c(left,left,right,left,right)[j]; py <- rows[c(1,2,2,3,3)[j]]
      box(px,py,side,side,NA,ink,.55)
      xx <- px+side*a$x_display/210
      yy <- py+side*a$y_display/210
      if(paper){
        put(polygonGrob(X(rep(xx,each=32)+.722*cos(angle)),Y(rep(yy,each=32)+.559*sin(angle)),
              id=rep(seq_len(nrow(a)),each=32),gp=gpar(fill=colors[[j]],col=NA)))
      }else{
        put(pointsGrob(X(xx),Y(yy),pch=16,size=unit(min(1.35,26/sqrt(nrow(a))),'mm'),gp=gpar(col=colors[[j]])))
      }
    }
    if (paper) {
      pointer <- function(row,x0,y0,x1,y1){
        v <- c(x1-x0,y1-y0); v <- v/sqrt(sum(v^2)); u <- c(-v[2],v[1])
        shape <- rbind(c(x0,y0),c(x1,y1)-v*19-u*2,c(x1,y1)-v*22-u*7,c(x1,y1),
                       c(x1,y1)-v*22+u*7,c(x1,y1)-v*19+u*2)
        put(polygonGrob(X(right+side*shape[,1]/210),Y(rows[row]+side*shape[,2]/210),gp=gpar(fill="#3354D9",col=NA)))
      }
      pointer(2,12,181,23,142);pointer(2,60,176,43,141)
      pointer(3,56,55,35,90);pointer(3,5,154,22,123)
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
  p <- make_plot(input, if(length(opt)>2) opt[3] else NULL)
  if(length(opt)>2)stem <- "Blended_new_cells"
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
