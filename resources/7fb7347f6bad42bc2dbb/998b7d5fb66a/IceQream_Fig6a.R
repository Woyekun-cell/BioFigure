# Bercovich et al. | Nature Communications 2025 | Fig. 6a | 10.1038/s41467-025-63925-x
# https://www.nature.com/articles/s41467-025-63925-x/figures/6
# https://github.com/tanaylab/iceqream/blob/33c269df5c20f4e0ae79be84d3814f43fda53c86/R/iq-plot.R#L61-L751
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-025-63925-x/MediaObjects/41467_2025_63925_MOESM10_ESM.xlsx
# https://github.com/tanaylab/IQ-Paper/blob/2161e8db90044ad5cf429436a16ace98270368e2/analysis/Figure6.ipynb
# Source Data Fig6A, all five sheets checked. Use the published normalized profiles, processed response and 500 conservation positions. The logo heights and gene marker locations are visual estimates measured in the author notebook output.
# Adapt plot_iq_locus, plot_atac, plot_atac_ext, plot_dna and compute_diffs from iq-plot.R using the published tables as the input stage. Preserve normalized letter_pos, guide selection and the notebook orientation. Use gggenomes to align the feature blocks to the 200 kb panel. Use Arial outlines for the scaled DNA marks.
# Display only, no fitting or inference. Logo geometry and overview gene markers are approximate annotations, not raw probability matrices or genomic coordinates. The center zoom and all response values come from author tables.
# Requires Arial, ggplot2, grid, ragg, systemfonts, gggenomes, zoo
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

stem <- "IceQream_Fig6a"
w <- 182
h <- 122
axis_pt <- 8.0
key_pt <- 6.6
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(2,1,3),y=c(4,1,33),w=c(178,180,173),h=c(104,113,87))

# Proportional sequence letters are data marks, so both axes of each Arial glyph scale
# independently. Names, axes and all other annotations remain regular PDF text.
letter_paths <- function(nuc,left,top,dx,dy,col,weight="normal") {
  family <- systemfonts::match_fonts("Arial",weight=weight)
  stopifnot(all(nuc %in% c("A","C","G","T","*")),all(dx>0),all(dy>0),!anyNA(col))
  pieces <- lapply(unique(nuc),function(k){
    ii <- which(nuc==k)
    glyph <- systemfonts::glyph_info(k,path=family$path,index=family$index)$index
    shape <- systemfonts::glyph_outline(glyph,family$path,index=family$index,size=50,tolerance=.26)
    xx <- (shape$x-min(shape$x))/diff(range(shape$x))
    yy <- (max(shape$y)-shape$y)/diff(range(shape$y))
    count <- as.integer(table(shape$contour))
    # Individual paths preserve the counters of letters even in a tiny logo.
    pathGrob(x=unit(as.vector(outer(xx,dx[ii])+rep(left[ii],each=length(xx)))/w,"npc"),
      y=unit(1-as.vector(outer(yy,dy[ii])+rep(top[ii],each=length(yy)))/h,"npc"),
      id.lengths=rep(count,length(ii)),pathId.lengths=rep(sum(count),length(ii)),
      gp=gpar(fill=col[ii],col=NA),rule="evenodd")
  })
  gTree(children=do.call(gList,pieces))
}
make_plot <- function(folder) {
  a <- read_input(folder,"accessibility.csv")
  v <- read_input(folder,"motif_response.csv")
  cons <- read_input(folder,"conservation.csv")
  guides <- read_input(folder,"gene_guides.csv")
  logos <- read_input(folder,"logo_glyphs.csv")
  stopifnot(nrow(v)==3500, !anyDuplicated(v[c("motif","pos")]),
     all(table(v$motif)==500),!anyDuplicated(a[c("type","ext_pos")]),
     !anyDuplicated(cons$pos), all(is.finite(a$atac_n)),all(a$atac_n>=0 & a$atac_n<=1),
     all(a$chrom=="chr7"),all(a$start-a$pos+1==144803320),
     all(a$ext_pos-a$pos==99750),all(cons$chrom=="chr7"),
     !anyDuplicated(guides[c("gene","left","right")]),
     !anyDuplicated(logos[c("motif","style","column","nuc")]))
  a <- a[order(a$type,a$ext_pos),]; v <- v[order(v$motif_index,v$pos),]
  cons <- cons[match(1:500,cons$pos),]
  guides <- guides[order(guides$left),]
  logos <- logos[order(logos$style,logos$motif,logos$column,logos$y_top),]
  motifs <- unique(v$motif)
  dna <- v[1:500,]
  stopifnot(identical(dna$pos,1:500),all(diff(dna$letter_pos)>0),
    all(v$letter_pos==rep(dna$letter_pos,7)),all(v$nuc==rep(dna$nuc,7)),
    all(v$size==rep(dna$size,7)),all(is.finite(cons$annot)),
    setequal(motifs,logos$motif),max(abs(v$response))<=.1)
  # The paper's two independent smoothing windows are applied before taking the view.
  a$overview <- ave(a$atac_n,a$type,FUN=function(x) zoo::rollmean(x,10,fill="extend"))
  a$local <- ave(a$atac_n,a$type,FUN=function(x) zoo::rollmean(x,2,fill="extend"))
  overview <- a[a$ext_pos>=1 & a$ext_pos<=200001,]
  detail <- a[a$pos>=1 & a$pos<=501,]
  stopifnot(all(table(detail$type)==26),all(table(overview$type)==10000))
  # Select the largest changes in letter scale, one per 2% interval (author compute_diffs).
  z <- transform(dna,d=c(0,abs(diff(size))))
  z <- z[z$d>0,];z <- z[z$d>=quantile(z$d,.9),]
  z$grp <- cut(z$cumw/max(z$cumw),seq(0,1,.02))
  z <- z[order(z$grp,-z$d),]; z <- z[!duplicated(z$grp),];z <- z[order(z$pos),]
  # Relative display positions are measured from the authors' notebook, not biological coordinates.
  blocks <- data.frame(seq_id="chr7",start=1+round(guides$left*2e5),
      end=round(guides$right*2e5),strand=ifelse(guides$direction==1,"+","-"),gene=guides$gene)
  layout <- gggenomes::gggenomes(seqs=data.frame(seq_id="chr7",length=200000),feats=blocks)
  aligned <- gggenomes::pull_feats(layout)
  names0 <- guides[!duplicated(guides$gene),]
  # Navy-coral for stage, blue-red for response, amber-teal for conservation.
  state <- c(bin1="#244C66",bin4="#E64B35")
  hue <- c("#3C5488","#6464AA","#787E83","#DA6A4D","#BC3C29")
  response <- function(v) {
    q <- grDevices::colorRamp(hue)((v+.1)/.2)
    rgb(q[,1],q[,2],q[,3],maxColorValue=255)
  }
  score <- c("#D88462","#008878")
  left <- 43.2; right <- 178.6; span <- right-left
  topx <- function(ext) left+span*(ext-1)/200000
  midx <- function(pos) left+span*(pos-1)/500
  bottomx <- function(frac) left+span*frac
  # Cell edges preserve all 500 relative widths. The last column ends at the plotting edge.
  b <- (dna$cumw-1)/sum(dna$size)
  dx <- span*diff(c(b,1))
  stopifnot(all(dx>0),abs(sum(dx)-span)<1e-6)
  center <- bottomx(b)+dx/2
  rows <- 72.6+4.35*(0:6)
  with(page(),{
    # Overview and zoom have separate physically aligned axes.
    axisAP <- function(y0,step,numbers) {
      yy <- y0-numbers*step
      seg(left,y0-step,left,y0,ink,.54)
      seg(left-1.05,yy,left,yy,ink,.5)
      seg(left,y0,right,y0,ink,.48)
      txt(left-1.85,yy,numbers,axis_pt,1)
      txt(left-9.7,y0-step/2,"AP",axis_pt,angle=90)
    }
    axisAP(24,13,c(0,1))
    axisAP(58,24,c(0,.5,1))
    txt(2.7,9.4,"200 kb region",axis_pt,0,bold=TRUE)
    txt(2.7,35.8,"500 bp region",axis_pt,0,bold=TRUE)
    txt(2.7,15.5,"Access probability (AP)",key_pt,0)
    for(j in 1:2){
      y <- 16.2+4*j
      seg(2.9,y,7.5,y,state[j],1.55)
      txt(9,y,c("Epiblast","Mesoderm")[j],key_pt,0)
    }
    txt(2.7,41.5,"chr7:144803320–144803820",key_pt,0)
    seg(left+span*seq(0,1,.25),24,left+span*seq(0,1,.25),25.05,ink,.45)
    # A nearby reference gene can have multiple starts. Use the five labels in the published panel.
    tx <- bottomx(names0$tss_fraction)
    gene_pal <- setNames(c("#B46E6A","#7379AC","#A66DA0","#14897F","#438362"),names0$gene)
    box(topx(aligned$x+1),7.8,pmax(.19,span*(aligned$xend-aligned$x)/2e5),1.4,
        gene_pal[aligned$gene],"#5D636B",.18)
    seg(tx,10,tx,24,"#57606A",.54,"32")
    for(j in seq_along(tx)){
      shift <- if(names0$gene[j]=="Fgf15") -2.8 else 0
      tx0 <- tx[j]+shift
      txt(tx0,3.65,names0$gene[j],axis_pt)
      sign <- names0$direction[j]
      seg(tx0-sign*2.4,6.1,tx0+sign*2.4,6.1,ink,.52)
      poly(tx0+sign*c(2.5,1.55,1.55),c(6.1,5.63,6.57),ink)
    }
    box(topx(99751)-.33,10,span*500/2e5+.66,14,NA,"#687787",.57)
    xz <- c(topx(99751)-.33,topx(100251)+.33)
    seg(xz,24,c(left,right),31.15,"#82909A",.56)
    seg(c(left,right),31.15,c(left,right),32.9,"#82909A",.56)
    seg(midx(z$pos),34,midx(z$pos),58,"#A9B3B9",.47,"33")
    for(s in names(state)){
      r <- overview[overview$type==s,]
      line(topx(r$ext_pos),24-13*r$overview,state[s],.75)
      r <- detail[detail$type==s,]
      line(midx(r$pos),58-24*r$local,state[s],1.48)
    }
    for (a0 in c(0,100,200,300,400,500))
      seg(midx(a0+1),58,midx(a0+1),58.85,ink,.43)
    seg(midx(z$pos),58,center[z$pos],65.2,"#53616B",.55)
    seg(center[z$pos],65.2,center[z$pos],68.7,"#53616B",.55)
    # Variable-width DNA is a track of scaled marks. The original source masks four positions with '*'.
    txt(7.6,67,"Prob.",key_pt)
    txt(19.4,67,"Bits",key_pt)
    txt(left-1.5,rows,motifs,axis_pt,1)
    nts <- c(A="#008878",C="#3C5488",G="#D88A13",T="#C4404E")
    uw <- 10.45/logos$n_columns
    lx <- ifelse(logos$style=="probability",2.4,14.2)+(logos$column-1)*uw
    ly <- rows[match(logos$motif,motifs)]-1.48+logos$y_top*2.96
    put(letter_paths(logos$nuc,lx+.035*uw,ly,uw*.93,
        2.96*(logos$y_bottom-logos$y_top),nts[logos$nuc],"bold"))
    ht <- 1.32*dx[v$pos]
    put(letter_paths(v$nuc,center[v$pos]-.45*dx[v$pos],rows[v$motif_index]-ht/2,
        .9*dx[v$pos],ht,response(v$response)))
    # One rectangle per base with the same non-linear display width as the response marks.
    y <- 107.25; s <- .51
    txt(2.7,y,"Conservation score",axis_pt,0)
    box(bottomx(b),y-pmax(0,cons$annot)*s,dx,abs(cons$annot)*s,
        score[1+(cons$annot>0)])
    seg(left,y,right,y,ink,.38)
    seg(left,y-8*s,left,y+10*s,ink,.5)
    at <- c(-10,0,5)
    seg(left-1,y-s*at,left,y-s*at,ink,.45)
    txt(left-1.75,y-s*at,c("−10","0","5"),key_pt,1)
    txt(48,117.15,"Response",key_pt,0)
    band(63,114.55,30,2.15,hue)
    box(63,114.55,30,2.15,NA,"#777777",.22)
    txt(c(63,78,93),119,c("−0.10","0","0.10"),key_pt)
    box(c(109,130),115.45,2.75,2.75,score,"#686868",.26)
    txt(c(113.2,134.2),116.9,c("Negative","Positive"),key_pt,0)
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
