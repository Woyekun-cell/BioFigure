# Li et al. | Nature Communications 2026 | Fig. 2a | 10.1038/s41467-026-78440-w
# https://www.nature.com/articles/s41467-026-78440-w/figures/2
# https://github.com/Mengzhensw/WBT_Atlas/blob/9b54c532ae8ed08921a44a92f052b6c8b0e6f587/scripts/expression_features/DEGs.R
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-026-78440-w/MediaObjects/41467_2026_78440_MOESM11_ESM.xlsx
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-026-78440-w/MediaObjects/41467_2026_78440_MOESM6_ESM.xlsx
# Read Fig.2A blocks A1:C98 and A102:E611, trim ID, preserve 509 reported dots in ten columns, join Dataset 2 results by disease. Use the figure row order.
# DEGs.R lines 58-92, 113-144 and 211-248 supply the counts and GSEA mappings. Use stacked counts extending left as in print, with a reversed magnitude scale and one condition order across all layers.
# No Healthy row. Missing enrichment records stay blank. Counts are the spreadsheet values, not pixel estimates.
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
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(bold)"bold" else "plain",lineheight=.96)))
  }
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
  line <- function(x,y,col=ink,lwd=.65) put(linesGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))
  band <- function(x,y,dx,dy,cols,n=160) box(x+dx*(0:(n-1))/n,y,dx/n+.02,dy,grDevices::colorRampPalette(cols)(n))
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

stem <- "WBT_Fig2a"
w <- 168
h <- 239
axis_pt <- 6.5
key_pt <- 6.0
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(53,0.5,12),y=c(8,2,216),w=c(111,165,146),h=c(200,227,21))

make_plot <- function(folder) {
  d <- read_input(folder,"conditions.csv"); z <- read_input(folder,"gsea.csv")
  d <- d[order(d$row_id),]; z <- z[order(z$row_id,z$col_id),]
  stopifnot(nrow(d)==97,nrow(z)==509,!anyDuplicated(d$disease),
            all(d$disease[z$row_id]==z$comparison),!anyDuplicated(z[c("row_id","col_id")]),
            all(d$row_id==seq_len(nrow(d))),all(is.finite(z$NES)),
            max(abs(z$logp+log10(z$p.adjust)))<1e-6,
            max(d$up+d$down)<=12000,max(rowSums(d[c("enhanced","enriched","group_enriched")]))<=1500)
  term <- c("E2F targets","EMT","G2M checkpoint","Hypoxia","IL2 / STAT5","Inflammatory response",
            "IFN-alpha response","IFN-gamma response","KRAS signaling DN","TNFA / NF-kB")
  stopifnot(all(sort(unique(z$ID))[z$col_id]==z$ID))
  with(page(), {
    up <- "#D55E55"; down <- "#3288AB"
    spec <- c("#6C56A2","#0C9389","#E5A23F")
    spacing <- 2.06; base <- 8; floorY <- base+97*spacing
    yp <- function(a) base+(a-.5)*spacing
    yp1 <- yp(d$row_id); left <- 93; right <- 130
    cols <- c("#235696","#3D85B6","#EEEFF2","#E37861","#A52648")
    ramp <- colorRampPalette(cols)(401)
    radii <- function(x) .14+.84*sqrt(x/43)
    txt(c(73,111.5,147.1),4.1,c("Differential expression","GSEA","Gene specificity"),7.35,bold=TRUE)
    txt(50.3,yp1,d$disease,6.4,1)
    # Both up and down are counts. Mirror the stacked bar without a negative count label.
    L <- function(x) x*40/12000
    R <- function(x) x*34/1500
    box(left-L(d$down),yp1-.85,L(d$down),1.70,down)
    box(left-L(d$up+d$down),yp1-.85,L(d$up),1.70,up)
    box(left-L(d$up+d$down),yp1-.85,L(d$up+d$down),1.70,NA,"#33404D88",.23)
    a <- d$enriched; b <- d$group_enriched; v <- d$enhanced
    box(right,yp1-.85,R(a),1.70,spec[1])
    box(right+R(a),yp1-.85,R(b),1.70,spec[2])
    box(right+R(a+b),yp1-.85,R(v),1.70,spec[3])
    box(right,yp1-.85,R(a+b+v),1.70,NA,"#33404D88",.23)
    # No invented zeroes for unreported pathway-condition combinations.
    edge <- seq(95.5,127.5,length.out=11); Xc <- head(edge,-1)+1.6
    seg(edge,base,edge,floorY,"#D7DFE2",.27)
    seg(95.5,base+(0:97)*spacing,127.5,base+(0:97)*spacing,"#D7DFE2",.27)
    box(95.5,base,32,97*spacing,NA,ink,.65)
    dot(Xc[z$col_id],yp(z$row_id),radii(z$logp),ramp[round(z$NES*50)+201],"#273A4EB5",.30)
    seg(c(53,right),floorY,c(left,164),floorY)
    for (side in 1:2) {
      at <- if(side==1)seq(0,12000,3000) else seq(0,1500,500)
      px <- if(side==1)left-L(at) else right+R(at)
      seg(px,floorY,px,floorY+.9)
      txt(px,floorY+2.9,at,6.45);txt(mean(px),floorY+6,"Genes",6.6)
    }
    txt(Xc,floorY+1.4,term,6.3,1,angle=54)
    # The open space under the tracks carries the legends, away from high-count rows.
    box(c(13,33),217,3,3,c(up,down),ink,.32)
    txt(c(17.4,37.4),218.5,c("Upregulated","Downregulated"),key_pt,0)
    box(c(13,30,54),223,3,3,spec,ink,.32)
    txt(c(17.4,34.4,58.4),224.5,c("Enriched","Group enriched","Enhanced"),key_pt,0)
    txt(13,231.4,"NES",key_pt,0);band(20,230.2,38,2.5,cols)
    txt(c(20,39,58),235,c("-4","0","4"),key_pt)
    txt(144,220,"-log10(adj. P)",key_pt)
    xx <- c(133,140,147,155);ll <- c(5,10,20,40)
    dot(xx,224,radii(ll),"#788B9B",ink,.33);txt(xx,227.7,ll,key_pt)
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
