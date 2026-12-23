# Kanai et al. | Nature 2026 | Fig. 4b | 10.1038/s41586-026-11078-2
# https://www.nature.com/articles/s41586-026-11078-2/figures/4
# https://github.com/mkanai/finngen-multiome-flagship/blob/e097a53d47cab98322ae949380244871babd5c52/R/Fig4_cascade.R#L84-L245
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41586-026-11078-2/MediaObjects/41586_2026_11078_MOESM7_ESM.xlsx
# Supplementary Table 20 ST20 has 119094 molQTL variants. Author six-field grouping yields 110 complete routes. Each adjacent transition conserves the full variant count.
# Run the group_by and pivot_stages_longer stages from Fig4_cascade.R and collapse shared edges by adjacent nodes. Redraw center-aligned weighted ribbons on a common count scale with direct labels.
# Published variants only. Counts are exact. Integer node percentages are rounded independently. No variant inference or reanalysis.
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
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE,italic=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.96)))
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

stem <- "Kanai_Fig4b"
w <- 182
h <- 80
axis_pt <- 7.3
key_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(6,1,161),y=c(2,1,1),w=c(159,180,20),h=c(76,78,78))

make_plot <- function(folder) {
  x <- read_input(folder,"routes.csv")
  stages <- c("peak_overlap","caqtl","peak_gene_link","eqtl","qtl_mechanism_category","cell_type_specificity")
  stopifnot(!anyNA(x), !anyDuplicated(x[stages]), all(x$count>0), all(x$count==round(x$count)))
  # Top to bottom in the paper. Each factor is local to its stage.
  ids <- list(c("Peak overlap","No overlap"),
      c("For overlapping peak","For non-overlapping peak","No detected caQTL"),
      c("For caQTL peak","For overlapping peak (link)","No link"),
      c("For linked gene","For non-linked gene","No detected eQTL","eQTL"),
      c("Local Cascade","Positional Cascade","Distal Cascade","caQTL + eQTL (No Link)",
        "Only caQTL (With Link)","Only caQTL (No Link)","Only eQTL"),
      c("Cross-lineage shared","Likely shared but underpowered","Lineage-specific","T-cell-specific","Single cell-type"))
  label <- list(c("Peak OL","No OL"),c("For OL peak","For non-OL peak","Not caQTL"),
      c("For caQTL peak","For OL peak","No link"),
      c("For linked gene","For non-linked\ngene","Not eQTL","Only eQTL"),
      c("Local cascade","Positional cascade","Distal cascade","caQTL + eQTL\n(no link)",
        "Only caQTL\n(with link)","Only caQTL\n(no link)","Only eQTL"),
      c("Cross-lineage\nshared","Likely shared","Lineage specific","T cell specific","Single cell type"))
  grey <- "#87949E"
  pal <- list(c("#3C5488",grey),c("#008280","#61BFAC",grey),c("#66559B","#AA9DCF",grey),
     c("#BC3C29","#E18727",grey,"#F39B7F"),
     c("#008280","#7876B1","#E18727","#C15346","#255D89","#43A8B8","#F39B7F"),
     c("#3C5488","#839BB0","#008280","#9974A9","#DE775B"))
  total <- sum(x$count)
  n <- lapply(1:6,function(j) {
    stopifnot(setequal(x[[stages[j]]],ids[[j]]))
    factor(x[[stages[j]]],levels=ids[[j]])
  })
  # A constant length per variant for all nodes and both ends of every ribbon.
  u <- 52/total; xpos <- c(5.9,35.25,64.3,91.85,123.2,153.7); bw <- 6.65
  nodes <- lapply(1:6,function(j) {
    m <- as.numeric(tapply(x$count,n[[j]],sum))
    gap <- rep(3.3,length(m)-1L)
    if(j==4L) gap <- c(4.7,4.65,4.0)
    if(j==5L) gap <- c(3.25,3.25,4.7,3.7,3.0,3.1)
    y <- (h-sum(m*u)-sum(gap))/2+c(0,cumsum(head(m*u,-1)+gap))
    data.frame(y=y,mid=y+.5*m*u,size=m*u,f=m/total,hex=pal[[j]],name=label[[j]])
  })
  with(page(),{
    # Smooth cubic interpolation. Draw the largest bands first so fine paths stay visible.
    tt <- seq(0,1,length.out=101); mix <- tt^2*(3-2*tt)
    for (j in 1:5) {
      q <- xtabs(x$count~a+b,data=data.frame(a=n[[j]],b=n[[j+1]]))
      stopifnot(sum(q)==total, max(abs(rowSums(q)*u-nodes[[j]]$size))<1e-8,
                max(abs(colSums(q)*u-nodes[[j+1]]$size))<1e-8)
      l <- sweep(t(apply(q,1,cumsum))-q,1,nodes[[j]]$y/u,"+")*u
      r <- sweep(apply(q,2,cumsum)-q,2,nodes[[j+1]]$y/u,"+")*u
      xx <- xpos[j]+bw+tt*(xpos[j+1]-xpos[j]-bw)
      for(z in order(q,decreasing=TRUE)) {
        if(q[z]==0) next
        a <- row(q)[z]; b <- col(q)[z]
        yy <- l[z]+mix*(r[z]-l[z])
        cc <- nodes[[j]]$hex[a]
        alpha <- if(cc==grey) .225 else if(q[z]/total<.045) .42 else .29
        poly(c(xx,rev(xx)),c(yy,rev(yy)+q[z]*u),adjustcolor(cc,alpha.f=if(j==5)alpha*.74 else alpha))
      }
    }
    txt(2.65,40,sprintf("%s molQTL variants (PIP > 0.5)",format(total,big.mark=",",scientific=FALSE)),angle=90)
    txt(xpos[6]+.2,nodes[[6]]$y[1]-3.2,"Cell type specificity",adj=0,bold=TRUE)
    for(j in 1:6) {
      k <- nodes[[j]]; x0 <- xpos[j]
      box(x0,k$y,bw,k$size,k$hex,"#FFFFFF",.16)
      for(a in seq_len(nrow(k))) {
        small <- k$size[a]<2.65
        light <- k$hex[a] %in% c("#61BFAC","#AA9DCF","#F39B7F","#E18727","#43A8B8","#839BB0",grey)
        pct <- sprintf("%.0f%%",k$f[a]*100)
        txt(if(small)x0-.65 else x0+bw/2,k$mid[a],pct,key_pt,
            adj=if(small)1 else .5,col=if(small||light)"#111C25" else "white",bold=TRUE)
        lab <- strsplit(k$name[a],"\n",fixed=TRUE)[[1]]
        for(b in seq_along(lab)) txt(x0+bw+1.05,k$mid[a]+(b-(length(lab)+1)/2)*2.95,lab[b],adj=0)
      }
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
