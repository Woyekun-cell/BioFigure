# D’Antonio et al. | Nature Communications 2023 | 5b–d | 10.1038/s41467-023-36638-2
# https://www.nature.com/articles/s41467-023-36638-2/figures/5
# https://github.com/TheMatteoLab/cardiac_eqtls/blob/a655973b699440bf1046088fdf28d025cee44232/cardiac_gwas_coloc/manuscript_eqtl.ipynb
# https://doi.org/10.6084/m9.figshare.16540356
# S9 ENSG00000054654.18_8:0:icd10-I48-both_sexes. 711 eQTL, 1119 GWAS and 592 fine-map marks. Source PDF fills mapped by position and value, exon spans projected from the vector coordinates.
# Adapt notebook plot_pp and run the point ordering, rsID and credible-set assignment from change_color_points with a vector colour lookup in place of the unavailable local LD file.
# LD colours are published discrete display classes including the low/default bin. No numeric LD inference. Exon spans are for display only. Six credible-set variants use diamonds; no refitting.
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
  dot <- function(x,y,r,fill,col=NA,lwd=.45) put(circleGrob(X(x),Y(y),r=unit(r,'mm'),gp=gpar(fill=fill,col=col,lwd=lwd)))
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "DAntonio_Fig5bcd"
w <- 123
h <- 167
axis_pt <- 8.4
key_pt <- 7.1
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(16,1,87),y=c(2,1,110),w=c(104,121,32),h=c(151,165,25))

make_plot <- function(folder) {
  a <- read_input(folder,"variants.csv")
  exons <- read_input(folder,"exon_display.csv")
  stopifnot(!anyDuplicated(a[c("layer","id")]),all(a$published_colour_bin%in%0:5),
    !anyNA(a$credible_set),all(a$lead== (a$published_colour_bin==5)),all(exons$right_mb>=exons$left_mb),
    all(a$p_raw[a$layer!="finemap"]>0 & a$p_raw[a$layer!="finemap"]<=1),
    all(a$ppa[a$layer=="finemap"]>=0 & a$ppa[a$layer=="finemap"]<=1))
  # The paper's first class includes fallback fills; these are not numerical r-squared values.
  palette <- c("#244C66","#4B96AF","#00A087","#E1AB46","#D9533F","#94367A")
  rs <- unique(a$rsid[a$lead]); bp <- unique(a$pos_bp[a$lead]);stopifnot(length(rs)==1,length(bp)==1)
  left <- 16.1; right <-119.1; win <- c(64.490,64.937)
  xp <- function(mb) left+diff(c(left,right))*(mb-win[1])/diff(win)
  lead <- xp(bp/1e6)
  with(page(),{
    diamond <- function(x,y,r,cl) {
      xx <- as.vector(rbind(x-r,x,x+r,x)); yy <- as.vector(rbind(y,y-r,y,y+r))
      put(polygonGrob(X(xx),Y(yy),id.lengths=rep(4L,length(x)),
          gp=gpar(fill=cl,col="#162D3D",lwd=.64,linejoin="round")))
    }
    seg(lead,3.5,lead,153.7,"#94367ACC",.8,"dashed")
    # Equivalent to plot_pp, with one guide, margins for diamonds and one lead label.
    draw_track <- function(name,base,top,maxv,lab) {
      z <- a[a$layer==name,]; sig <- name!="finemap"
      z$y <- if(sig)-log10(z$p_raw) else z$ppa
      z <- z[order(z$credible_set,z$lead,z$y,z$id),]
      stopifnot(sum(z$lead)==1,sum(z$credible_set)==6,all(z$y<=maxv),all(z$y>=0))
      Xv <- xp(z$pos_bp/1e6); Yv <- function(t)base-(base-top)*t/maxv
      ticks <- if(sig) seq(0,15,5) else seq(0,1,.2)
      seg(left,top,left,base);seg(left,base,right,base)
      seg(left-1.4,Yv(ticks),left,Yv(ticks))
      txt(left-2.3,Yv(ticks),if(sig)ticks else c("0","0.2","0.4","0.6","0.8","1.0"),adj=1)
      if(sig) {
        ly <- (top+base)/2
        txt(4.15,ly-4.05,lab,angle=90,adj=1)
        txt(4.9,ly-4.34,"10",key_pt,angle=90,adj=0)
        txt(4.15,ly-7.4,"(P)",angle=90,adj=0)
      } else txt(4.15,(top+base)/2,lab,angle=90)
      cl <- palette[1L+z$published_colour_bin]
      s <- !z$credible_set
      dot(Xv[s],Yv(z$y[s]),.84,cl[s],"#142633",.48)
      for(j in which(!s))diamond(Xv[j],Yv(z$y[j]),if(z$lead[j])2.46 else 1.84,cl[j])
      if(name=="qtl")txt(lead+4.6,Yv(z$y[z$lead])-1.9,rs,axis_pt,0,palette[6],bold=TRUE)
    }
    draw_track("qtl",46.0,3.7,16.3,"eQTL   −log")
    draw_track("gwas",95.4,51.4,15,"GWAS   −log")
    draw_track("finemap",144.8,101.1,1,"PPA")
    # One shared key in the open PPA quadrant.
    txt(90,108.3,"LD bin",key_pt,adj=0)
    box(90+seq(0,17.6,4.4),110.6,4.4,2.4,palette[1:5],"#304859",.24)
    txt(90,115.3,"Low",key_pt,adj=0);txt(112,115.3,"High",key_pt,adj=1)
    diamond(91.2,120.5,1.13,"white");txt(94,120.5,"Credible set",key_pt,0)
    diamond(91.2,125,1.31,palette[6]);txt(94,125,"Lead variant",key_pt,0)
    xx <- xp(exons$left_mb);xe <- xp(exons$right_mb)
    seg(min(xx),151.4,max(xe),151.4,"#008280",1.0)
    box(xx,149.2,xe-xx,4.4,"#008280","#008280",.56)
    txt(max(xe)+2.7,151.3,"SYNE2",axis_pt,0,"#00675F",italic=TRUE)
    seg(left,155,right,155); at <- seq(64.5,64.9,.1)
    seg(xp(at),155,xp(at),156.4);txt(xp(at),158.85,sprintf("%.1f",at))
    txt(mean(c(left,right)),164,"Chr. 14 position (Mb)")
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
