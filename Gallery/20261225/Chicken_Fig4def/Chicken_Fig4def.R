# Zhou et al. | Advanced Science 2026 | 4d–f | 10.1002/advs.202520068
# https://pmc.ncbi.nlm.nih.gov/articles/PMC13116375/#advs74431-fig-0004
# https://github.com/ZhenZhou0720/Pan3D-Chicken/blob/bf28ff3d0a36b4a468fc037530b40a9647ea16f9/5.Domestication_858/SelectionSignal_RJFvsCHI.R
# https://pmc-oa-opendata.s3.amazonaws.com/PMC13116375.1/ADVS-13-e20068-s003.xlsx
# https://pmc.ncbi.nlm.nih.gov/articles/PMC13116375/
# S29 chromosome spans, 337 distinct S32 positions and 975 S33 candidate windows. Digitized background peaks, marginal profiles and guides kept separate from reported scores.
# Use Zhou SV log2(ratio+1) and original Euclidean rank on annotated rows, retain S33 values as supplied, and compose the published paired d tracks, Mb zoom and f marginal layout in grid.
# Mixed-source visual reconstruction. Peak density, pixel coordinates, threshold guides and marginal outlines are approximate and cannot stand in for missing full scans or define new candidates.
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
  line <- function(x,y,col=ink,lwd=.65) put(linesGrob(X(x),Y(y),gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
  poly <- function(x,y,fill,col=NA,lwd=.45) put(polygonGrob(X(x),Y(y),gp=gpar(fill=fill,col=col,lwd=lwd,linejoin="round")))
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Chicken_Fig4def"
w <- 183
h <- 170
axis_pt <- 7.2
key_pt <- 6.1
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(11,1,11),y=c(4,1,3),w=c(168,181,67),h=c(157,168,7))

# The foreground and the digitized backdrop have deliberately separate schemas.
# Drawing new material requires full site/window scores and new marginal profiles.
prepare_candidates <- function(folder) {
  src <- read_input(folder,"candidates.csv")
  span <- read_input(folder,"chromosomes.csv")
  stopifnot(!anyDuplicated(src[c("sheet","excel_row")]),
            !anyDuplicated(span$chr), all(src$chr %in% span$chr),
            all(src$start_bp<=src$end_bp), all(src$FST<=1),
            all(is.finite(src$pi_score)), all(src$kind %in% c("SV","SNP")))
  # S32 has log2(ratio+1) at the plotted scale. Do not take the log again.
  # SVs use POS. A SNP window is shown at its midpoint.
  src$pos <- ifelse(src$kind=="SV",src$start_bp,(src$start_bp+src$end_bp)/2)
  ref <- span[match(src$chr,span$chr),]
  src$display <- ref$left_fraction + src$pos/ref$sv_span_max_bp*(ref$right_fraction-ref$left_fraction)
  sv <- src[src$kind=="SV",]
  top <- head(sv[order(-sqrt(sv$FST^2+sv$pi_score^2),sv$excel_row),],30L)
  fields <- c("kind","chr","start_bp","end_bp","FST","pi_score")
  uniquePos <- function(x) x[!duplicated(x[fields]),]
  list(all=uniquePos(src),top=uniquePos(top),anno=src,leaders=top[!is.na(top$symbol),],span=span)
}
make_plot <- function(folder) {
  dat <- prepare_candidates(folder)
  bg <- read_input(folder,"background_from_figure.csv")
  cut <- read_input(folder,"guides.csv")
  curves <- read_input(folder,"profiles_from_figure.csv")
  stopifnot(!anyDuplicated(cut[c("metric","kind")]),all(cut$q99_read>cut$q95_read))
  # A marginal shape read from the published figure is not a density estimate from a partial table.
  profile <- function(nm) { z<-curves[curves$profile==nm,]; z[order(z$position),] }
  tone <- c(SV="#D57B23",SNP="#375895")
  tailcol <- "#C23E5A"; bulk <- "#165976"; joint <- "#B94052"; gold <- "#F3AE25"
  special <- c("TSHR","DIO2")
  muted <- "#48596A"
  shade <- function(col,alpha) grDevices::adjustcolor(col,alpha.f=alpha)
  with(page(), {
    fst <- function(x,y) {
      txt(x-.25,y+1.43,"F",8.1,angle=90,italic=TRUE)
      txt(x+.40,y-.89,"ST",key_pt,angle=90)
    }
    ratio <- function(x,y,vertical=TRUE) {
      pieces <- c("log","2","(π ratio + 1)")
      size <- c(7.6,6.1,7.6)
      wd <- systemfonts::string_width(pieces,family=font,size=size,res=2540)/100
      along <- cumsum(wd)-wd-sum(wd)/2
      baseline <- c(-.2,.41,-.2)
      for(j in 1:3) {
        if(vertical) txt(x+baseline[j],y-along[j],pieces[j],size[j],0,angle=90)
        else txt(x+along[j],y+baseline[j],pieces[j],size[j],0)
      }
    }
    yticks <- function(l,at,lab) {
      seg(l-0.82,at,l,at,ink,.47)
      txt(l-1.35,at,as.character(lab),6.55,1)
    }
    # d. The two x axes have a common 38-chromosome registration.
    L <- 12.25; R <- 180
    genome <- function(x) L+x*(R-L)
    s <- dat$span
    cx <- genome((s$left_fraction+s$right_fraction)/2)
    pick <- c(1:9,11,13,15,18,21,25,29,34,38)
    tag <- function(x,y,z) txt(x,y,z,9.4,0,bold=TRUE)
    tag(1.35,3.13,"d")
    box(genome(s$left_fraction[5])-.35,1.9,(s$right_fraction[5]-s$left_fraction[5])*(R-L)+.7,94.2,"#EDEFF3")
    base <- c(21.7,28.4,70.6,77.3)
    extent <- c(3.4,46.7,52.3,95.6)
    for (i in 1:4) {
      track <- c("SV","SNP","SV","SNP")[i]
      m <- if(i<=2)"FST" else "pi_score"
      maximum <- c(.7,.5,6,2)[i]
      v <- function(y) base[i]+(extent[i]-base[i])*y/maximum
      ticks <- list(c(0,.2,.4,.6),c(0,.1,.2,.3,.4,.5),c(0,2,4,6),c(0,.5,1,1.5,2))[[i]]
      small <- bg[bg$panel=="d" & bg$metric==m & bg$kind==track,]
      band <- small[small$geometry=="dense_envelope",]
      small <- small[small$geometry=="peak",]
      # Visible envelope of overlapping points. Never count it as additional observations.
      seg(genome(band$x_est),v(band$y_est),genome(band$x_est),v(band$y_top_est),
          shade(tone[track],if(track=="SV").70 else .79),.945)
      actual <- dat$all[dat$all$kind==track,]
      ref <- cut[cut$kind==track & cut$metric==m,]
      # Reference guides are read from the paper, not recomputed on a prefiltered set.
      seg(L,v(ref$q95_read),R,v(ref$q95_read),"#647EB9",.49,"43")
      seg(L,v(ref$q99_read),R,v(ref$q99_read),"#D4495F",.55,"43")
      cols <- ifelse(small$y_est>=ref$q95_read,shade(tailcol,.46),shade(tone[track],.76))
      dot(genome(small$x_est),v(small$y_est),.305,cols)
      dot(genome(actual$display),v(actual[[m]]),.308,shade(tailcol,.72),"#FFFFFF65",.16)
      seg(L,base[i],R,base[i],ink,.70)
      seg(L,base[i],L,extent[i],ink,.65)
      yticks(L,v(ticks),ticks)
      mid <- (base[i]+extent[i])/2
      if(m=="FST") fst(3.19,mid) else ratio(3.19,mid)
      inward <- sign(extent[i]-base[i])
      seg(cx,base[i],cx,base[i]-inward*.88,ink,.49)
      if(track=="SV") {
        txt(cx[pick],base[i]+3.38,as.character(s$chr[pick]),6.55)
        txt(L,base[i]+3.38,"Chr",6.55,1)
      }
      dot(L+2.1,extent[i]-inward*1.27,.75,tone[track],"#303A4480",.29)
      txt(L+3.55,extent[i]-inward*1.27,track,6.85,0,bold=TRUE)
    }
    # e. Both variant kinds retain their original colours on a shared Mb scale.
    # xy slots locate text only. Every leader endpoint is joined by the source symbol.
    tag(1.35,101.75,"e"); tag(96.4,101.75,"f")
    leader <- function(x0,y0,tx,ty,sym,pt=6.25) {
      emphasis <- sym %in% special
      color <- if(emphasis)"#A1243B" else "#172A3C"
      right <- tx>x0
      len <- sqrt((x0-tx)^2+(y0-ty)^2)
      if(len>1.05) {
        a <- x0+(tx-x0)*.61/len; b <- y0+(ty-y0)*.61/len
        if(len>9) seg(a,b,tx,ty,"#FFFFFFCA",.92)
        seg(a,b,tx,ty,if(emphasis)color else "#455766",.45)
      }
      txt(tx+if(right).44 else -.44,ty,sym,pt,if(right)0 else 1,col=color,italic=TRUE)
    }
    xmb <- function(mb) L+80.1*mb/59.5
    chrom5 <- dat$all[dat$all$chr==5,]
    for (i in 1:2) {
      m <- c("FST","pi_score")[i]
      mx <- c(.73,6.1)[i]; floorY <- c(126.1,161.8)[i]
      val <- function(x) floorY-24.7*x/mx
      tk <- if(i==1)c(0,.2,.4,.6) else c(0,2,4,6)
      at <- c(0,7.5,15,22.5,30,37.5,45,52.5,59)
      small <- bg[bg$panel=="e" & bg$metric==m,]
      for (track in c("SNP","SV")) {
        ref <- cut$q95_read[cut$metric==m & cut$kind==track]
        seg(L,val(ref),xmb(59.5),val(ref),shade(tone[track],.86),.52,"42")
        keep <- small$kind==track
        dot(xmb(small$x_est[keep]),val(small$y_est[keep]),.276,shade(tone[track],.64))
        obs <- chrom5[chrom5$kind==track,]
        dot(xmb(obs$pos/1e6),val(obs[[m]]),.355,shade(tone[track],.9),"#FFFFFF90",.16)
      }
      seg(L,floorY,xmb(59.5),floorY,ink,.68)
      seg(L,val(mx),L,floorY,ink,.68)
      yticks(L,val(tk),tk)
      seg(xmb(at),floorY,xmb(at),floorY+.82,ink,.48)
      txt(xmb(at),floorY+2.56,as.character(at),6.5)
      if(i==1) fst(3.3,floorY-12.35) else ratio(3.3,floorY-12.35)
      if(i==2) txt(xmb(29.75),167.42,"Chromosome 5 (Mb)",7.35)
      annot <- function(nm,x,y,k="SV") {
        hit <- dat$anno
        hit <- hit[which(hit$kind==k & hit$chr==5 & hit$symbol==nm),]
        if(!nrow(hit)) return(invisible())
        hit <- hit[which.max(hit[[m]]),]
        leader(xmb(hit$pos/1e6),val(hit[[m]]),x,y,nm)
      }
      if(i==1) {
        annot("METTL15",20.9,104.4); annot("ANO5",19.1,114.4,"SNP")
        annot("TSHR",64.1,102.7);annot("DIO2",62.2,112.6)
        annot("Gtf2a1",71.7,110.1);annot("EML5",73.4,114.4)
      } else {
        annot("LUZP2",16.4,146.2);annot("METTL15",20.9,140.0)
        annot("ASCL2",32.3,149.3);annot("MIPOL1",58.1,148)
        annot("TSHR",64,138.9);annot("DIO2",63.1,145.5)
        annot("CLMN",72.65,145.45);annot("Aspg",80.4,146.7)
        annot("Itpripl1",86.7,149.2)
      }
    }
    # f. Put the published marginal outlines on the same coordinate transforms as their respective axes.
    jx <- function(x) 109+10.76*x
    jy <- function(y) 155.5-59.2*y
    left <- 106.1; right <- 170.3; top <- 111.4; bottom <- 161.8
    for (cls in c("bulk","joint")) {
      color <- if (cls=="bulk") bulk else joint
      z <- profile(paste0("top_",cls)); x <- jx(z$position)
      poly(c(x[1],x,tail(x,1)),c(top-.75,top-.75-9.15*z$ordinate,top-.75),shade(color,.48),color,.49)
      z <- profile(paste0("right_",cls)); y <- jy(z$position)
      poly(c(right+.75,right+.75+9.1*z$ordinate,right+.75),c(y[1],y,tail(y,1)),shade(color,.48),color,.49)
    }
    lo <- profile("cloud_lower"); hi <- profile("cloud_upper")
    poly(jx(c(lo$position,rev(hi$position))),jy(c(lo$ordinate,rev(hi$ordinate))),shade(bulk,.94))
    other <- bg[bg$panel=="f",]
    dot(jx(other$x_est),jy(other$y_est),.445,shade(bulk,.8))
    hits <- dat$all[dat$all$kind=="SV",]
    dot(jx(hits$pi_score),jy(hits$FST),.455,shade(joint,.78),"#FFFFFF60",.13)
    qx <- jx(cut$q95_read[cut$kind=="SV" & cut$metric=="pi_score"])
    qy <- jy(cut$q95_read[cut$kind=="SV" & cut$metric=="FST"])
    seg(qx,top,qx,bottom,"#28394B",.70,"53")
    seg(left,qy,right,qy,"#28394B",.70,"53")
    # Fan the labels away from the compact high-rank cluster, without moving the dots.
    callout <- function(nm,x,y) {
      k <- dat$leaders[dat$leaders$symbol==nm,]
      if(nrow(k)) leader(jx(k$pi_score[1]),jy(k$FST[1]),x,y,nm,6.24)
    }
    callout("TSHR",165.3,119.1);callout("METTL15",156.9,115.8)
    callout("TSNARE1",141.3,114.7)
    callout("RRM2",124.6,116.9); callout("MRPS5",122.7,120.75)
    callout("TMPRSS7",120.0,124.9)
    callout("CACNA1B",124.8,159.05);callout("PIK3R4",141,159)
    callout("DIO2",145.2,157.4);callout("RARB",152.7,154.0)
    callout("RGS17",152.3,127.4);callout("Rims2",158.4,132.9)
    callout("Spsb4",158.3,139.4);callout("NEK10",153.9,144.0)
    dot(jx(dat$top$pi_score),jy(dat$top$FST),.601,gold,"#74421E",.25)
    box(left,top,right-left,bottom-top,NA,"#26384A",.67)
    yticks(left,jy(c(0,.2,.4,.6)),c(0,.2,.4,.6))
    fst(97.4,(top+bottom)/2)
    seg(jx(0:5),bottom,jx(0:5),bottom+.82,ink,.5)
    txt(jx(0:5),bottom+2.56,0:5,6.55)
    ratio((left+right)/2,167.45,FALSE)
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
