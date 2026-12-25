# Gal-Oz et al. | Nucleic Acids Research 2021 | Fig. 1A-C | 10.1093/nar/gkab357
# https://pmc.ncbi.nlm.nih.gov/articles/PMC8262731/#F1
# https://github.com/Tal-Shay-Group/DoChaP/blob/master/DoChaP-web/client/modules/Transcript.js
# https://github.com/Tal-Shay-Group/DoChaP/blob/master/DoChaP-web/client/modules/Exon.js
# https://github.com/Tal-Shay-Group/DoChaP/blob/master/DoChaP-web/client/modules/Domain.js
# https://dochap.bgu.ac.il/querySearch/BRCA1/H_sapiens/true
# Use DoChaP Transcript, Exon, Domain.position and Domain.getGradientForDomain with original JSON. Replace interactive canvas objects by editable vector rectangles, sliced domain ellipses and linked genomic detail views.
# Use the current NM_007298.4 record with NP_009229.2. Paper used NM_007298.3. Omit UI controls and collapse duplicate database calls per named region. No inference.
# Rscript --vanilla BRCA1_Fig1.R [input_directory] [output_directory]
# Requires Arial, ggplot2, cowplot, ragg and systemfonts.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"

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


stem <- "BRCA1_Fig1"
w <- 183
h <- 131
axis_pt <- 7.75
key_pt <- 6.85
pal <- c(ink = "#192F40",
         e1 = "#A0AAB7",
         e2 = "#4B82AE",
         e3 = "#DB614C",
         e4 = "#138D83",
         e5 = "#E6AB56",
         e6 = "#7163A6",
         e7 = "#7F9F53",
         e8 = "#C47494",
         e9 = "#395D8E",
         e10 = "#77C6AB",
         e11 = "#AE6B8D",
         e12 = "#D69756",
         e13 = "#456C9B",
         e14 = "#208C92",
         e15 = "#8473BA",
         e16 = "#D88874",
         e17 = "#708E54",
         e18 = "#2D739C",
         e19 = "#CE6176",
         e20 = "#D8AA46",
         e21 = "#23877D",
         e22 = "#735AB2",
         e23 = "#D97851",
         e24 = "#3E82AB",
         e25 = "#A0AAB7",
         e26 = "#A0AAB7",
         e27 = "#489F96",
         e28 = "#298C95",
         e29 = "#A0AAB7",
         e30 = "#D8713D")
ink <- unname(pal["ink"])
# Coordinates are millimetres from the upper left.
helpers <- function(env) {
  evalq({
    linepath <- function(x,y,col=ink,lwd=.6) put(polylineGrob(X(x),Y(y),
      gp=gpar(col=col,lwd=lwd,linejoin="round",lineend="round")))
    key <- function(x,y,color,label,dx=2.5) {
      box(x,y-1.12,dx,2.24,color,"#607079",.32)
      txt(x+dx+1.15,y,label,key_pt,0)
    }
    capsule <- function(x,y,dx,dy,fill,col=ink) {
      put(roundrectGrob(X(x),Y(y),width=X(dx),height=unit(dy/h,"npc"),
          just=c("left","centre"),r=unit(min(dx,dy)*.48,"mm"),
          gp=gpar(fill=fill,col=col,lwd=.35)))
    }
    tint <- function(col,p=.15) {
      m <- (1-p)*255+p*col2rgb(col)
      rgb(m[1,],m[2,],m[3,],maxColorValue=255)
    }
  },env)
  env
}

# DoChaP graphical coordinate space. Use database endpoints for genomic
# placement and 1-based inclusive CDS intervals for the domain partitions.
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(2,1,98),
                           y=c(8,1,1.4),w=c(179,181,82),h=c(121,129,14))
make_plot <- function(folder) {
  ex <- read_input(folder,"exons.csv")
  dom <- read_input(folder,"domains.csv")
  sl <- read_input(folder,"domain_exons.csv")
  stopifnot(!anyDuplicated(ex[c("row","exon_index")]),
            !anyDuplicated(dom[c("row","number")]),
            !anyDuplicated(sl[c("row","number","exon_index")]),
            all(ex$strand=="-"),all(ex$chr17_end>ex$chr17_start),
            all(3*dom$aa_start-2==dom$nt_start),all(dom$nt_end==3*dom$aa_end),
            nrow(unique(ex[c("row","refseq","protein")]))==3,
            all(table(ex$row)==c(24,22,23)),all(table(dom$row)==c(4,3,3)))
  ex <- ex[order(ex$row,ex$exon_index),]
  dom <- dom[order(dom$row,dom$number),]
  sl <- sl[order(sl$row,sl$number,sl$nt_start),]
  stopifnot(all(sl$hue==ex$hue[match(paste(sl$row,sl$exon_index),paste(ex$row,ex$exon_index))]))
  scene <- helpers(page())
  evalq({
    # As in DoChaP, colors are indexed by genomic exon limits, after UTR clipping.
    cl <- function(code)unname(pal[paste0("e",code)])
    gl <- 3.6; gr <- 85.1; pl <- 102.4; pr <- 179.3
    mx <- 43127790; mn <- min(ex$chr17_start)
    gx <- function(v)gl+(gr-gl)*(mx-v)/(mx-mn)
    total <- max(ex$aa_length)*3
    xp <- function(n)pl+(pr-pl)*n/total
    txt(gl,3.15,"BRCA1",axis_pt,0,bold=TRUE)
    txt((gl+gr)/2,3.15,"Chr 17 (Mb)",axis_pt)
    txt(gr,3.15,"Reverse strand",key_pt,1)
    seg(gl,12.5,gr,12.5,ink,.9)
    poly(c(gl,gl+1.75,gl+1.75),c(12.5,11.74,13.26),ink)
    for(v in seq(43120000,43050000,-10000)) {
      seg(gx(v),11.55,gx(v),12.45,ink,.52)
      txt(gx(v),9.19,sprintf("%.2f",v/1e6),key_pt)
    }
    seg(pl,8.9,pr,8.9,ink,.9)
    txt(pl-2,5.16,"CDS (nt)",key_pt,1)
    txt(pl-2,12.65,"Protein (aa)",key_pt,1)
    for(v in seq(0,5400,900)){
      seg(xp(v),7.87,xp(v),9.93,ink,.54)
      txt(xp(v),5.16,format(v,big.mark=","),key_pt)
      txt(xp(v),12.65,format(v/3,big.mark=","),key_pt)
    }
    draw_genome <- function(b,x,y,hg,low,high,zoom=FALSE) {
      b <- b[b$chr17_end>low & b$chr17_start<high,]
      start <- if(zoom) x(high) else x(max(b$chr17_end))
      end <- if(zoom) x(low) else x(min(b$chr17_start))
      seg(start,y,end,y,ink,if(zoom)1.15 else .86)
      for(j in seq_len(nrow(b))){
        hi <- b$chr17_end[j]; lo <- b$chr17_start[j]
        l <- x(min(high,hi)); r <- x(max(low,lo))
        # Thin exons keep their true centre in the overview; the details
        # retain the linear scale of each individual genomic window.
        width <- max(r-l,if(zoom).36 else .40)
        z <- (l+r)/2-width/2
        ht <- if(b$UTR[j]) hg*.57 else hg
        if(!b$UTR[j] && width>1.1 && (b$utr_left_bp[j]>0 || b$utr_right_bp[j]>0)){
          box(l,y-.28*ht,r-l,.56*ht,"#A0AAB7","#43535C",.28)
          x1 <- max(l,x(hi-b$utr_left_bp[j])); x2 <- min(r,x(lo+b$utr_right_bp[j]))
          box(x1,y-ht/2,x2-x1,ht,cl(b$hue[j]),"#384A54",.29)
        } else box(z,y-ht/2,width,ht,cl(b$hue[j]),"#384A54",.29)
      }
    }
    # The oval boundary is a function of nucleotide position. Each slice
    # is the exact interval of one exon intersecting this domain.
    draw_domain <- function(b,parts,y) {
      stopifnot(nrow(parts)>0,all(parts$refseq==b$refseq),
                parts$nt_start[1]==b$nt_start,tail(parts$nt_end,1)==b$nt_end,
                all(head(parts$nt_end,-1)+1==tail(parts$nt_start,-1)))
      xx <- xp(c(b$nt_start-1,b$nt_end)); mid <- mean(xx)
      rx <- diff(xx)/2; ry <- 2.80
      for(j in seq_len(nrow(parts))){
        lr <- xp(c(parts$nt_start[j]-1,parts$nt_end[j]))
        q <- seq(lr[1],lr[2],length.out=92)
        d <- ry*sqrt(pmax(0,1-((q-mid)/rx)^2))
        poly(c(q,rev(q)),c(y-d,rev(y+d)),cl(parts$hue[j]))
        if(j>1)seg(q[1],y-d[1],q[1],y+d[1],"white",.49)
      }
      theta <- seq(0,2*pi,length.out=151)
      linepath(mid+rx*cos(theta),y+ry*sin(theta),ink,.58)
      mid
    }
    ys <- c(27,50.5,74)
    for(k in 1:3){
      b <- ex[ex$row==k,]; dd <- dom[dom$row==k,]
      y <- ys[k];py <- y+2.16
      txt(41.75,y-8.37,b$refseq[1],axis_pt,0,bold=TRUE)
      txt(gr,y-8.37,b$ensembl[1],key_pt,1,"#455E70")
      draw_genome(b,gx,y,7.90,mn,mx)
      txt(pl,y-8.37,b$protein[1],axis_pt,0,bold=TRUE)
      txt(pl+20.2,y-8.37,paste0(format(b$aa_length[1],big.mark=",")," aa"),key_pt,0,"#455E70")
      cds <- b[b$cds_start>0,]; last <- 3*b$aa_length[1]
      stopifnot(all(head(cds$cds_end,-1)+1==tail(cds$cds_start,-1)),
                tail(cds$cds_end,1)==last+3)
      for(j in seq_len(nrow(cds))){
        l <- xp(cds$cds_start[j]-1);r <- xp(min(last,cds$cds_end[j]))
        box(l,y-5.48,r-l,2.96,cl(cds$hue[j]),"#FFFFFF",.28)
      }
      box(pl,y-5.48,xp(last)-pl,2.96,NA,"#354550",.42)
      seg(pl,py,xp(last),py,ink,1)
      centers <- numeric(nrow(dd))
      for(j in seq_len(nrow(dd))){
        z <- sl[sl$row==k & sl$number==dd$number[j],]
        centers[j] <- draw_domain(dd[j,],z,py)
      }
      for(j in seq_len(nrow(dd))) {
        if(dd$domain[j]=="RING-HC_BRCA1")
          txt(centers[j]+.55,py+5.52,"RING-HC",key_pt)
        if(dd$domain[j]=="BRCT_assoc")
          txt(centers[j],py+5.52,"BRCT assoc.",key_pt)
      }
      pair <- centers[dd$domain=="BRCT"]
      stopifnot(length(pair)==2)
      linepath(c(pair[1],pair,pair[2]),py+c(3.1,3.66,3.66,3.1),ink,.42)
      txt(min(mean(pair),pr-4.75),py+5.52,"BRCT ×2",key_pt)
      if(k!=3){
        seg(43.5,y+11.85,gr,y+11.85,"#CED8DD",.4)
        seg(pl,y+11.85,pr,y+11.85,"#CED8DD",.4)
      }
    }
    # Each inset uses the same genomic coordinate transform on both rows.
    for(k in 1:2){
      high <- c(43124800,43100900)[k]; low <- c(43103500,43090100)[k]
      l <- c(3.0,93.6)[k];r <- c(89.4,180.0)[k]
      ox <- gx(c(high,low)); gold <- if(k==1)"#9F4137" else "#186D65"
      for(v in ox)seg(v,21.7,v,79.9,gold,.52,2)
      seg(ox[1],21.7,ox[2],21.7,gold,.52,2)
      seg(ox[1],79.9,ox[2],79.9,gold,.52,2)
      seg(ox[1],79.9,l,87.1,gold,.53,2)
      if(k==2) {
        seg(ox[2],79.9,91,84.05,gold,.53,2)
        seg(91,84.05,r,87.1,gold,.53,2)
      } else seg(ox[2],79.9,r,87.1,gold,.53,2)
      box(l,87.1,r-l,40.8,NA,gold,.62)
      txt((l+r)/2,91.29,c("Exon 3 skipping","Exon 10 alternative 5′ splice site")[k],
          axis_pt,.5,gold,bold=TRUE)
      x <- function(bp)l+3.1+(r-l-6.2)*(high-bp)/(high-low)
      for(j in 1:2){
        u <- if(j==1)1 else k+1
        y <- c(99.88,116.85)[j]
        b <- ex[ex$row==u,]
        draw_genome(b,x,y,5.29,low,high,TRUE)
        if(k==1 && j==1)txt(x(43115752),y-4.55,"E3",key_pt,.5,gold,bold=TRUE)
        if(k==2)txt(x(43094860),y-4.55,c("E10","E10 (117 nt)")[j],key_pt,0,gold,bold=TRUE)
        ids <- if(k==1)c("NM_007300 / NM_007298","NM_007297") else c("NM_007297 / NM_007300","NM_007298")
        txt(l+3.1,y+5.56,ids[j],key_pt,0)
      }
    }
    plot()
  },scene)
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
