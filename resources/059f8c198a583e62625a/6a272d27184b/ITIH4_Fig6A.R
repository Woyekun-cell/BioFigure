# De Paoli-Iseppi et al. | Genome Biology 2025 | Fig. 6A | 10.1186/s13059-025-03724-1
# https://pmc.ncbi.nlm.nih.gov/articles/PMC12455821/#Fig6
# https://github.com/ClarkLaboratory/IsoVis/blob/main/assets/base_axis.js
# https://github.com/ClarkLaboratory/IsoVis/blob/main/assets/data_parser.js
# https://github.com/ClarkLaboratory/IsoVis/blob/main/components/IsoformStack.vue
# https://github.com/ClarkLaboratory/IsoVis/blob/main/components/Main.vue
# https://github.com/ClarkLaboratory/IsoVis/blob/main/components/Protein.vue
# https://github.com/ClarkLaboratory/IsoVis/blob/main/components/Heatmap.vue
# https://zenodo.org/records/16416953
# Run IsoVis mergeRanges, createBaseAxis, SecondaryData.processFilteredLines and ProteinData with Ensembl and InterPro records. Move linked tracks into R grid with a square ggplot2 matrix.
# Panel 6A only. Versioned canonical GTF matches Ensembl. The protein annotation is a current retrieval. Missing entries remain blank and zero is blue. No inferential tests.
# Rscript --vanilla ITIH4_Fig6A.R [input_directory] [output_directory]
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


stem <- "ITIH4_Fig6A"
w <- 183
h <- 51
axis_pt <- 6.9
key_pt <- 6.15
pal <- c(ink = "#192F40",
         exon = "#264B63",
         feature = "#067D70",
         feature2 = "#5066AC",
         feature3 = "#157D9D",
         signal = "#DE893B",
         disorder = "#B85C8D",
         skip = "#BA3F35",
         band = "#E1F1EE",
         low = "#305B95",
         mid = "#F9EBC9",
         high = "#B33243")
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

# Genome: use the IsoVis merged exon transform for all tracks. Protein and
# genomic positions have independently defined scales connected by ribbons.
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(25,1,109),y=c(5,1,2),w=c(156,181,70),h=c(40,49,10))
make_plot <- function(folder) {
  ex <- read_input(folder,"exons.csv")
  dom <- read_input(folder,"features.csv")
  mz <- read_input(folder,"metagene.csv")
  mat <- read_input(folder,"tpm.csv")
  ex <- ex[order(ex$rank,ex$exon_order),]
  dom <- dom[order(dom$aa_start),]
  id <- unique(ex$transcript)
  mat$rank <- match(mat$transcript,id)
  mat <- mat[order(mat$rank,mat$column),]
  stopifnot(!anyDuplicated(ex[c("rank","exon_order")]), !anyDuplicated(mat[c("transcript","sample")]),
            length(id)==7, nrow(mat)==245, !anyNA(mat$rank), nrow(unique(mat[c("column","sample")]))==35,
            all(mat$column==rep(1:35,7)), all(ex$x0 < ex$x1), all(mat$tpm>=0,na.rm=TRUE),
            all(ex$strand=="-"), all(dom$chr3_from>dom$chr3_to),length(unique(mat$nonzero_mean))==1)
  ca <- ex[ex$canonical==1,]
  focus <- ca[ca$canonical_E22==1,]
  stopifnot(nrow(focus)==1,!any(ex$rank>5 & ex$start_bp<=focus$end_bp & ex$end_bp>=focus$start_bp))
  gctx <- helpers(page())
  outline <- "#47535C"
  hair <- "#B5C6CB"
  with(gctx, {
    L <- 26; R <- 103.6; left <- 107.45; cell <- 2.1
    x <- function(f) L+(R-L)*f
    top <- 21.4; yy <- top+((1:7)-.5)*cell
    y0 <- 16.35; pc <- 7.7
    light <- "#51697C"
    # Reference sequence, mapped motifs and Pfam families
    cols <- pal[c("signal","feature","feature2","disorder","feature3")]
    labs <- c("SP","VIT","vWA","Disorder","ITIH C")
    xa <- x((dom$aa_start-1)/930); xb <- x(dom$aa_end/930)
    txt(2,pc,"ITIH4",axis_pt,0,bold=TRUE,italic=TRUE)
    txt(L-1.6,pc,"Q14624",axis_pt,1)
    seg(L,pc,R,pc,hair,2.1)
    for(j in seq_len(nrow(dom))) {
      a <- xa[j]; b <- xb[j]; c0 <- cols[j]
      poly(c(a,b,x(dom$x1[j]),x(dom$x0[j])),c(pc+1.8,pc+1.8,y0-1.52,y0-1.52),tint(c0,.23))
      seg(c(a,b),pc+1.8,x(c(dom$x0[j],dom$x1[j])),y0-1.52,tint(c0,.78),.34)
      radius <- min(.9,(b-a)/4)
      put(roundrectGrob(X(a),Y(pc),X(b-a),unit(2.7/h,"npc"),just=c(0,.5),
        r=unit(radius,"mm"),gp=gpar(fill=c0,col=outline,lwd=.35)))
      txt((a+b)/2,3.6,labs[j],key_pt,col=ink)
    }
    seg(2,18.6,R,18.6,hair,.36)
    txt(L-1.6,y0,"ITIH4-201 (ref.)",axis_pt,1,col=ink,bold=TRUE)
    # Track all exon positions at one common zoom, including the absent E22.
    for(j in seq_len(nrow(mz))){
      box(x(mz$x0[j]),top,x(mz$x1[j])-x(mz$x0[j]),cell*7,pal["band"])
    }
    seg(L,top+(1:6)*cell,R,top+(1:6)*cell,"white",.36)
    for(j in 0:7) {
      e <- if(j==0) ca else ex[ex$rank==j,]
      y <- if(j==0)y0 else yy[j]
      col <- if(j==0||all(e$canonical==1))ink else pal["exon"]
      if(j>0)txt(L-1.6,y,id[j],6.26,1,col=if(j>=6)pal["skip"] else col)
      seg(x(min(e$x0)),y,x(max(e$x1)),y,col,.48)
      size <- if(j==0)2.5 else if(all(e$canonical==1))1.57 else 1.16
      box(x(e$x0),y-size/2,x(e$x1)-x(e$x0),size,col,outline,.22)
      if(all(e$canonical==1)) {
        # The ends of the Ensembl translation map delimit the coding part.
        for(z in c(1,nrow(e))) {
          i0 <- if(z==1)e$x0[z] else e$x0[z]+(e$x1[z]-e$x0[z])*(e$end_bp[z]-52813421)/(e$end_bp[z]-e$start_bp[z])
          i1 <- if(z==1)e$x0[z]+(e$x1[z]-e$x0[z])*(e$end_bp[z]-52830642)/(e$end_bp[z]-e$start_bp[z]) else e$x1[z]
          box(x(i0)-.03,y-size/2-.09,x(i1)-x(i0)+.07,size+.18,if(j==0)"white" else pal["band"])
          box(x(i0),y-size*.28,x(i1)-x(i0),size*.56,tint(ink,.64),outline,.25)
        }
      }
    }
    ax <- x(focus$x0)-.36; bx <- x(focus$x1)+.36
    box(ax,yy[6]-1,bx-ax,cell+2.15,NA,pal["skip"],.91)
    seg((ax+bx)/2,yy[7]+1.15,(ax+bx)/2,37.8,pal["skip"],.56)
    txt((ax+bx)/2,39.3,"E22 skipping",key_pt,col=pal["skip"],bold=TRUE)
    seg(L,43,R,43,light,.49)
    for(v in seq(L+2,R-1,by=3.5))poly(c(v-.84,v,v-.84),c(42.32,43,43.68),"#91BCB7",outline,.25)
    seg(c(L,R),42.3,c(L,R),43.7,light,.5)
    txt(L,46.8,"52,830,687",axis_pt,0)
    txt(R,46.8,"52,812,962",axis_pt,1)
    txt((R+L)/2,46.8,"Reverse strand",key_pt,col=light)
    txt(L-1.6,43,"Chr 3",axis_pt,1)
    # Two linear ramps use the full-gene nonzero mean as their shared knot.
    mid <- unique(mat$nonzero_mean);hi <- unique(mat$max_tpm)
    ramp <- grDevices::colorRampPalette(unname(pal[c("low","mid","high")]))(401)
    z <- mat$tpm
    bins <- ifelse(z<=mid,z/mid,1+(z-mid)/(hi-mid))
    fill <- ramp[1L+round(bins*200)]
    fill[is.na(z)] <- "#FFFFFF"
    region <- unique(mat$region)
    txt(left,6.2,"TPM",key_pt,0)
    box(left+65,5.1,2.1,2.1,"#FFFFFF",outline,.3)
    txt(left+68,6.2,"NA",key_pt,0)
    g0 <- left+10; gw <- 47
    box(g0+(0:199)*gw/200,5.0,gw/200+.20,2.4,ramp[1+2*(0:199)])
    box(g0,5,gw,2.4,NA,outline,.28)
    txt(g0+gw*c(0,.5,1),9.8,c("0","18,712","285,098"),key_pt)
    for(j in 1:7) {
      xl <- left+5*(j-1)*cell
      seg(xl+.32,19.3,xl+5*cell-.32,19.3,light,.52)
      txt(xl+2.5*cell,16.5,region[j],axis_pt,bold=TRUE)
      seg(xl+.3,42,xl+5*cell-.3,42,hair,.38)
      txt(xl+(1:5-.5)*cell,39.2,as.character(1:5),key_pt)
    }
    txt(left+17.5*cell,45.3,"Individual",key_pt,col=light)
    tile <- data.frame(u=(left+(mat$column-.5)*cell)/w,v=1-yy[mat$rank]/h,fill=unname(fill))
    plot()+geom_tile(data=tile,aes(x=u,y=v,fill=fill),width=cell/w,height=cell/h,inherit.aes=FALSE,
                     colour="#FAFBFC",linewidth=.056,show.legend=FALSE)+scale_fill_identity()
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
