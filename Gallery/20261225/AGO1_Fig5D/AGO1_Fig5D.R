# Xu et al. | Nature Communications 2026 | Fig. 5D | 10.1038/s41467-026-76675-1
# https://www.nature.com/articles/s41467-026-76675-1/figures/5
# https://github.com/nuoxuxu/SFARI/blob/080e8a9cac3a1a16d9a6aa7e0b90028c46b81b3a/scripts_for_Nuo/making_figures/Figures.R
# https://github.com/nuoxuxu/SFARI/blob/080e8a9cac3a1a16d9a6aa7e0b90028c46b81b3a/scripts_for_Nuo/making_figures/ago_plotting.R
# https://github.com/nuoxuxu/SFARI/blob/080e8a9cac3a1a16d9a6aa7e0b90028c46b81b3a/scripts_for_Nuo/making_figures/Functions.R
# https://pmc-oa-opendata.s3.amazonaws.com/PMC13534637.1/41467_2026_76675_MOESM6_ESM.zip
# Adapt Figures.R AGO1 layout and ago_plotting.R type assignment by PB identifier. Replace the switch list with exported summary columns and PDF coordinates. No upstream rerun.
# Fig. 5D only. Three major isoforms, no renormalization. Unkeyed q lists are not mapped by row order. Published PDF display positions for exon and domain endpoints.
# Rscript --vanilla AGO1_Fig5D.R [input_directory] [output_directory]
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


stem <- "AGO1_Fig5D"
w <- 136
h <- 100
axis_pt <- 8.55
key_pt <- 7.45
pal <- c(ink = "#182735",
         CDS = "#243449",
         AgoN = "#009C8A",
         utr5 = "#E79248",
         utr3 = "#9478BE",
         t00 = "#5AA4C7",
         t30 = "#D76154")
ink <- unname(pal["ink"])
# tracks.csv uses compressed journal display coordinates (PDF pt), not genomic bp.
# The y axes, bars and points are regenerated from the tables. No external data reads.
load_tables <- function(folder, n) {
  tr <- read_input(folder,"tracks.csv")
  me <- read_input(folder,"measurements.csv")
  st <- read.csv(file.path(folder,"statistics.csv"), colClasses="character", check.names=FALSE)
  tr$feature[tr$feature=="5UTR"] <- "utr5"
  tr$feature[tr$feature=="3UTR"] <- "utr3"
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

# PB.1207 labels follow the AGO1 section of Figures.R. The published Excel
# exports retain the source confidence intervals. The displayed isoforms
# are a subset, so do not divide the published fractions by their sum.
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(12,1,20),y=c(3,1,28),w=c(122,134,99),h=c(86,98,6))
make_plot <- function(folder) {
  grid <- add_layers(page())
  list2env(load_tables(folder,3),envir=grid)
  with(grid,{
    stopifnot(nrow(me)==63, all(me$condition %in% c("t00","t30")),
              all(me$id[me$panel!="DGE"] %in% ids))
    ypos <- c(6.5,15.2,23.9)
    tracks(23.6,132.7,ypos,5.85)
    txt(20.8,ypos,labs,axis_pt,1,c("#116F69","#116F69","#A14A30"),bold=TRUE)
    key(22,30.78,pal['utr5'],"5′ UTR")
    key(40,30.78,pal['AgoN'],"AgoN")
    key(56.2,30.78,pal['CDS'],"CDS")
    key(70.5,30.78,pal['utr3'],"3′ UTR")
    seg(89.7,29.3,89.7,32.2,"#84929A",.56)
    key(94,30.78,pal['t00'],"t00")
    key(106.5,30.78,pal['t30'],"t30")
    base <- 87.2
    for(metric in c("DGE","DTE","DTU")){
      j <- match(metric,c("DGE","DTE","DTU"))
      left <- c(13,49.5,98)[j];right <- c(36,85,133.5)[j]
      ticks <- list(c(0,10,20,30),seq(0,20,5),seq(0,.8,.2))[[j]]
      ymax <- c(36,22,.84)[j]
      heads(left,right,34.65,metric)
      yy <- axis_y(left,right,40.85,base,ymax,ticks,
                   if(j==3)sprintf("%.1f",ticks)else ticks,
                   c("Gene expression","Isoform expression","Isoform fraction")[j],
                   if(j==3)10.2 else 9.2)
      items <- if(j==1) "AGO1" else ids
      stride <- (right-left)/length(items)
      for(k in seq_along(items)) {
        id <- items[k]; mid <- left+(k-.5)*stride
        dx <- if(j==1)5.5 else 2.46
        bw <- if(j==1)8 else 4.56
        mx <- c()
        for(v in 1:2) {
          co <- c("t00","t30")[v]
          records <- me[me$panel==metric & me$id==id & me$condition==co,]
          stopifnot(nrow(records)==c(3,6)[v],length(unique(records$estimate))==1)
          x <- mid+c(-dx,dx)[v]
          z <- records$estimate[1]
          bar(x,yy(z),base,bw,pal[co])
          if(j!=3) err(x,yy(records$ci_low[1]),yy(records$ci_high[1]),bw*.23)
          # Fixed x spread only. No alteration of the observed value.
          jitter <- c(-.32,.28,-.04,.06,-.21,.36)[seq_len(nrow(records))]
          dot(x+bw*jitter,yy(records$value),.445,"white",ink,.72)
          mx <- c(mx,records$value,records$ci_high[1])
          if(j==1)tick(x,base,co)
        }
        if(j!=1) {
          seg(mid,base,mid,base+1.05,ink,.6)
          txt(mid,base+5.82,labs[k],8.05,angle=-36)
        }
        sig(mid-dx,mid+dx,yy(max(mx,na.rm=TRUE))-2.7,ptag(metric,id))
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
