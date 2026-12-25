# Han et al. | NAR Genomics and Bioinformatics 2026 | Fig. 3B | 10.1093/nargab/lqag098
# https://pmc.ncbi.nlm.nih.gov/articles/PMC13504270/#F3
# https://github.com/IsoformAnalysisGroup/IsoformSwitchAnalyzeR/blob/7e74e23efb0244e0b825c6d0d3c0761606932ddc/R/isoform_plots.R
# https://pmc.ncbi.nlm.nih.gov/articles/PMC13504270/pdf/
# Adapt published switchPlotTranscript separate coding rows, plotTopology band and switchPlot three quantitative views. Decode vector shapes in place of the missing single-cell object.
# Visual reconstruction of panel B from published PDF primitives. No panel C mechanism, sample-level data, new inference or claim to run the original model. Package release differs from the paper.
# Rscript --vanilla GJC1_Fig3B.R [input_directory] [output_directory]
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


stem <- "GJC1_Fig3B"
w <- 180
h <- 109
axis_pt <- 8.55
key_pt <- 7.45
pal <- c(ink = "#182735",
         Exon = "#243449",
         Connexin = "#5BB5AB",
         IDR = "#DC705B",
         IDR2 = "#F2C168",
         Intracellular = "#7462A5",
         Extracellular = "#2F936B",
         TM_helix = "#378BC5",
         Periphery = "#5AA4C7",
         Tumor = "#D76154")
ink <- unname(pal["ink"])
# tracks.csv uses compressed journal display coordinates (PDF pt), not genomic bp.
# The y axes, bars and points are regenerated from the tables. No external data reads.
load_tables <- function(folder, n) {
  tr <- read_input(folder,"tracks.csv")
  me <- read_input(folder,"measurements.csv")
  st <- read.csv(file.path(folder,"statistics.csv"), colClasses="character", check.names=FALSE)
  st$display <- as.character(st$display)
  stopifnot(!anyDuplicated(me[c("panel","id","condition","sample")]),
            !anyDuplicated(st[c("panel","id")]), !anyDuplicated(tr$path),
            all(is.finite(me$value)), all(me$value>=0),
            all(me$value[me$units=="fraction"]<=1),
            all(tr$x1_pt>tr$x0_pt), all(tr$feature[tr$layer!="arrow"] %in% names(pal)))
  tr <- tr[order(tr$row,tr$x0_pt),]
  map <- unique(tr[c("row","isoform_id","label")])
  stopifnot(identical(map$row,seq_len(n)), !anyDuplicated(map$isoform_id),
            !anyDuplicated(map$label),all(map$isoform_id %in% me$id),
            all(paste(st$panel,st$id) %in% paste(me$panel,me$id)))
  list(tr=tr,me=me,st=st,ids=map$isoform_id,labs=map$label)
}

# switchPlotTranscript layout: one common compressed coordinate axis, shorter
# untranslated blocks, arrows over introns and optional topology above the CDS.
add_layers <- function(env) {
  evalq({
    key <- function(x,y,color,label,size=2.8) {
      box(x,y-size/2,size,size,color,"#394350",.33)
      txt(x+size+1.25,y,label,key_pt,0)
    }
    tracks <- function(L,R,Ys,ht) {
      rg <- range(tr$x0_pt,tr$x1_pt)
      xx <- function(x) L+(x-rg[1])*((R-L)/diff(rg))
      for(j in seq_along(Ys)){
        row <- tr[tr$row==j,]
        b <- row[row$layer=="block",]
        y <- Ys[j]
        seg(xx(min(b$x0_pt)),y,xx(max(b$x1_pt)),y,ink,.95)
        ar <- row[row$layer=="arrow",]
        if(nrow(ar)){
          # Centre each arrowhead inside its original span.
          mid <- xx((ar$x0_pt+ar$x1_pt)/2)
          r <- pmin((xx(ar$x1_pt)-xx(ar$x0_pt))*.44,ht*.158)
          seg(mid-r,y-r*.94,mid+r,y,ink,.96)
          seg(mid-r,y+r*.94,mid+r,y,ink,.96)
        }
        # Coalesce adjacent blocks only if they share both height and role.
        a <- b$x0_pt; z <- b$x1_pt
        starts <- c(TRUE,diff(as.integer(factor(b$feature)))!=0 |
                    diff(as.integer(factor(b$height)))!=0 | a[-1]-z[-length(z)]>.018)
        ends <- c(starts[-1],TRUE)
        height <- ifelse(b$height[starts]=="tall",ht,ht*.52)
        box(xx(a[starts]),y-height/2,xx(z[ends])-xx(a[starts]),height,
            unname(pal[b$feature[starts]]),"#24303B",.28)
        tp <- row[row$layer=="topology",]
        if(nrow(tp)) box(xx(tp$x0_pt),y-ht/2-1.88,xx(tp$x1_pt)-xx(tp$x0_pt),
                          1.36,unname(pal[tp$feature]),NA)
      }
      invisible(xx)
    }
    axis_y <- function(L,R,top,base,ymax,ticks,labels=ticks,title="",dist=9.3) {
      yy <- function(v) base-v/ymax*(base-top)
      seg(L,top,L,base,ink,.78)
      seg(L,base,R,base,ink,.78)
      seg(L-1.05,yy(ticks),L,yy(ticks),ink,.62)
      txt(L-1.85,yy(ticks),labels,axis_pt,1)
      if(nzchar(title)) txt(L-dist,(base+top)/2,title,axis_pt,angle=90)
      yy
    }
    heads <- function(L,R,y,label){
      box(L,y,R-L,6.2,"#F0F4F6","#66737B",.48)
      txt((L+R)/2,y+3.1,label,axis_pt,bold=TRUE)
    }
    tick <- function(x,y,label,pt=axis_pt){
      seg(x,y,x,y+1.05,ink,.6)
      txt(x,y+3.9,label,pt)
    }
    bar <- function(x,top,base,bw,fill) {
      box(x-bw/2,top,bw,base-top,fill,"#29333A",.57)
    }
    err <- function(x,lo,hi,cap){
      seg(x,hi,x,lo,ink,.82)
      seg(x-cap,hi,x+cap,hi,ink,.82)
      seg(x-cap,lo,x+cap,lo,ink,.82)
    }
    sig <- function(x0,x1,y,label) {
      seg(x0,y,x1,y,ink,.72)
      txt((x0+x1)/2,y-ifelse(label=="ns",2.05,1.42),label,axis_pt)
    }
    ptag <- function(panel,id){
      val <- st$display[st$panel==panel & st$id==id]
      if(length(val)) val else ""
    }
  },env)
  env
}

# Display-level reconstruction of Fig. 3B. The 18 bar heights were calibrated
# against ticks in the vector PDF. No cell-level data or new tests are used.
# Periphery/Tumor correspond to the Neoplastic_cells_3 groups of the paper.
# Plot the two coding transcripts first in all panels, joining by ENST.
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(8,1,141),y=c(2,1,3),w=c(169,178,37),h=c(102,107,49))
make_plot <- function(folder) {
  grid <- add_layers(page())
  list2env(load_tables(folder,4),envir=grid)
  with(grid,{
    stopifnot(nrow(me)==18,all(me$id[me$panel!="gene"] %in% ids),
              all(me$condition %in% c("Periphery","Tumor")))
    ypos <- c(10.55,22.4,35,46)
    box(37,3.0,94,24.6,NA,"#6A7881",.56)
    box(37,29.0,94,22.6,NA,"#6A7881",.56)
    box(131,3,6.65,24.6,"#EFF3F6","#6A7881",.56)
    box(131,29,6.65,22.6,"#EFF3F6","#6A7881",.56)
    txt(134.32,c(15.3,40.3),c("Coding","Non-coding"),axis_pt,angle=90)
    tracks(40,128,ypos,6.55)
    lift <- c(3.35,3.35,1.85,1.85)
    txt(2.8,ypos-lift,labs,axis_pt,0,bold=TRUE)
    txt(35,ypos-lift,ids,axis_pt,1)
    txt(35,ypos[1:2]+3.39,"Membrane",key_pt,1,col="#495965")
    txt(35,ypos+c(.24,.24,2.03,2.03),c("Increased usage","Unchanged usage",rep("Decreased usage",2)),
        key_pt,1,col="#495965")
    txt(142,4.7,"Domain",key_pt,0)
    key(142,9.05,pal["Connexin"],"Connexin (non-ref.)")
    key(142,13.45,pal["IDR"],"IDR")
    key(142,17.85,pal["IDR2"],"IDR (×2)")
    txt(142,23.15,"Topology",key_pt,0)
    for(j in 1:3){
      b <- 27.35+(j-1)*4.3
      box(142,b-.72,4.6,1.44,pal[c("Extracellular","Intracellular","TM_helix")[j]])
      txt(148,b,c("Extracellular","Intracellular","TM helix")[j],key_pt,0)
    }
    txt(142,41.1,"Condition",key_pt,0)
    key(142,45.45,pal["Periphery"],"Periphery")
    key(142,49.85,pal["Tumor"],"Tumor")
    base <- 100.0
    for(j in 1:3){
      metric <- c("gene","expression","fraction")[j]
      L <- c(8.5,55.5,124.5)[j]; R <- c(46,114.7,177.0)[j]
      ticks <- list(0:5,seq(0,2.5,.5),seq(0,.6,.2))[[j]]
      heads(L,R,56.4,c("Gene expression","Isoform expression","Isoform fraction")[j])
      yy <- axis_y(L,R,62.6,base,c(5.4,2.67,.68)[j],ticks,
                   if(j==1)ticks else sprintf("%.1f",ticks))
      items <- if(j==1)"GJC1" else ids
      step <- (R-L)/length(items)
      for(k in seq_along(items)){
        id <- items[k];m <- L+(k-.5)*step
        dx <- if(j==1)8.5 else step*.204
        bw <- if(j==1)12.95 else step*.38
        tip <- base
        for(v in 1:2){
          co <- c("Periphery","Tumor")[v]
          val <- me$value[me$panel==metric & me$id==id & me$condition==co]
          stopifnot(length(val)==1,yy(val)>62.6)
          cen <- m+c(-dx,dx)[v]
          bar(cen,yy(val),base,bw,pal[co])
          tip <- min(tip,yy(val))
          if(j==1) tick(cen,base,co)
        }
        if(j!=1)tick(m,base,labs[k])
        if(j==3) sig(m-dx,m+dx,tip-2.45,ptag(metric,id))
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
