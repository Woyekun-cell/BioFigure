# Liu et al. | Nature Methods 2026 | Fig. 5f | 10.1038/s41592-026-03174-y
# https://www.nature.com/articles/s41592-026-03174-y/figures/5
# https://github.com/wwei-lab/Fullscope/blob/c062f1f0768eb6f0c9f08bd8a056d73e9de4d6e4/analysis_script/Figure5%20Isoform%20usage%20analysis%20among%20brain%20regions%2C%20showing%20high%20diversity%20of%20major%20isoform%20shift.ipynb
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41592-026-03174-y/MediaObjects/41592_2026_3174_MOESM14_ESM.xlsx
# Fig.5f has 2702 observations. All genecount values exceed ten. Restore class GLU for 125 literal NA entries whose areatr explicitly contains Glu. Preserve the original class_input and areatr strings.
# Fullscope Figure5 notebook cell 106 (zero-based). Reuse the authors’ grouped t-test block upstream, then apply ggplot2 boxplot statistics and deterministic horizontal jitter to the published dr values. Align 44 slots across all rows.
# No new biological inference. One-sided t tests against zero as published for n > 3 only. Raw P below 0.05, 0.01 and 0.001 is encoded by one, two and three stars. Unoccupied slots are missing, never zeros.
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
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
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

stem <- "Liu_Fig5f"
w <- 182
h <- 86
axis_pt <- 7.25
key_pt <- 6.5
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(14,1,165),y=c(8,1,22),w=c(143,163,16),h=c(57,84,26))

# Signed differences and statistical annotations are stored with their source rows.
# A zero IQR is drawn as a median. A missing subclass has no glyph in that facet.
make_plot <- function(folder) {
  z <- read_input(folder, "isoform_shift.csv")
  z <- z[order(z$source_row),]
  regions <- c("Cerebellum","Cortex","Hippocampus")
  groups <- c("Cb_shift","Ctx_shift","Hp_shift")
  colors <- c(GLU="#C24A35", GABA="#007F79", NonNeuron="#574889")
  strips <- c("#F1C2AB","#F4DB9A","#9BD7CE")
  stopifnot(!anyDuplicated(z[c("gene_id","transcript_id","areatr","group")]),
            !anyDuplicated(z$source_row),all(is.finite(z$dr)),all(z$class %in% names(colors)),
            all(z$group %in% groups),all(z$subcortical %in% regions))
  slots <- unique(z[c("subcortical","subclass","class","x_order","x_label")])
  slots <- slots[order(match(slots$subcortical,regions),slots$x_order),]
  count <- as.numeric(table(factor(slots$subcortical,levels=regions)))
  stopifnot(!anyDuplicated(slots[c("subcortical","x_order")]),all(slots$x_order==sequence(count)))
  # Compute the original ggplot2 box statistics and jitter separately, keeping all raw y values.
  idx <- interaction(z$group,z$subcortical,z$subclass,drop=TRUE)
  z$id <- as.integer(idx)
  g <- ggplot(z, aes(id, dr, group=id)) +
    geom_boxplot(width=.74,outlier.shape=NA) +
    geom_point(position=position_jitter(width=.20,height=0,seed=35106))
  geom <- ggplot_build(g)$data
  b <- geom[[1]]
  pts <- geom[[2]]
  stopifnot(all(pts$y==z$dr),all(abs(pts$x-z$id)<=.2))
  data <- z[match(b$group,z$id),]
  data$peak <- as.numeric(tapply(z$dr,idx,max))[b$group]
  stopifnot(all(tabulate(z$id)[b$group]==data$n_obs))
  sig <- with(data,ifelse(is.na(p_value),"",ifelse(p_value<.001,"***",
         ifelse(p_value<.01,"**",ifelse(p_value<.05,"*","")))))
  stopifnot(all(ifelse(is.na(data$label),"",data$label)==sig))
  lo <- c(-.79,-.515,-.56)
  hi <- c(.60,.785,.53)
  stopifnot(all(z$dr>=lo[match(z$group,groups)]),all(z$dr<=hi[match(z$group,groups)]))
  # All panels share the same mm per shift unit. Only the displayed range changes by row.
  with(page(),{
    pitch <- (156.9-14.6-4.4)/sum(count)
    L <- 14.6+c(0,cumsum(count)[1:2]*pitch+c(2.2,4.4))
    R <- L+pitch*count
    scale <- 13.65
    ht <- (hi-lo)*scale
    top <- 7.85+c(0,cumsum(ht)[1:2]+c(2.35,4.7))
    base <- top+ht
    cross <- top+hi*scale
    cx <- function(v) L[match(v$subcortical,regions)]+(v$x_order-.5)*pitch
    cy <- function(v,y) cross[match(v$group,groups)]-y*scale
    box(L,1.45,R-L,5.75,strips,"#53616D",.50)
    txt((L+R)/2,4.25,regions,8.0)
    box(157.55,top,5.65,ht,"#F3F5F7","#89959F",.4)
    txt(160.38,top+ht/2,c("Cb IS","Ctx IS","Hp IS"),7.45,angle=-90)
    for(j in seq_along(groups)){
      ticks <- if(j==1) c(-.75,-.5,0,.5) else c(-.5,0,.5)
      t <- cross[j]-ticks*scale
      for(k in 1:3){
        seg(L[k],t[ticks!=0],R[k],t[ticks!=0],"#DCE0E3",.48)
        seg(L[k],cross[j],R[k],cross[j],"#7F888F",.92,"54")
      }
      seg(L[1],top[j],L[1],base[j])
      seg(L[1]-.89,t,L[1],t)
      txt(L[1]-1.38,t,if(j==1)c("−0.75","−0.5","0","0.5") else c("−0.5","0","0.5"),6.9,adj=1)
    }
    txt(2.35,mean(c(top[1],base[3])),"δu of shifted isoforms",8.0,angle=90)
    seg(L,base[3],R,base[3])
    seg(cx(slots),base[3],cx(slots),base[3]+1.05)
    txt(cx(slots),base[3]+1.74,slots$x_label,6.7,adj=1,angle=90)
    # Whiskers and lightly tinted hinges below the observations. Medians remain visible.
    mid <- cx(data)
    half <- pitch*.356
    shade <- unname(colors[data$class])
    seg(mid,cy(data,b$ymin),mid,cy(data,b$lower),shade,1.02)
    seg(mid,cy(data,b$upper),mid,cy(data,b$ymax),shade,1.02)
    has <- b$upper>b$lower
    box(mid[has]-half,cy(data,b$upper)[has],2*half,
        (b$upper-b$lower)[has]*scale,paste0(shade[has],"19"),shade[has],1.15)
    dot(cx(z)+(pts$x-z$id)*pitch,cy(z,z$dr),.253,paste0(colors[z$class],"9C"))
    seg(mid-half,cy(data,b$middle),mid+half,cy(data,b$middle),shade,1.44)
    stars <- nzchar(sig)
    peak <- cy(data,data$peak)
    marker <- pmin(peak-1.31,cross[match(data$group,groups)]-1.27)
    # The ink of an Arial asterisk sits above the optical centre of the type.
    txt(mid[stars],marker[stars]+.52,sig[stars],6.67,bold=TRUE)
    txt(165.65,25.5,"Cell class",key_pt,adj=0)
    yk <- c(30.45,35.55,40.65)
    seg(167.45,yk-1.94,167.45,yk+1.94,colors,.82)
    box(165.65,yk-1.11,3.6,2.22,paste0(colors,"19"),colors,.88)
    seg(165.65,yk,169.25,yk,colors,1.1)
    txt(170.45,yk,c("GLU","GABA","NN"),key_pt,adj=0)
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
