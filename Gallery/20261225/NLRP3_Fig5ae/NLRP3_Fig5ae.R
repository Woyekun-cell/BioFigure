# Bodelón et al. | Nature Communications 2026 | Fig. 5a–e | 10.1038/s41467-026-73661-5
# https://www.nature.com/articles/s41467-026-73661-5/figures/5
# https://github.com/abodelon/Pipeline_Splicing_in_Monocytes_using_ONT/blob/5afce73ab4d594013c65b5f3b2a825d9526fb10b/Figure3_Analysis.qmd
# https://github.com/abodelon/Pipeline_Splicing_in_Monocytes_using_ONT/blob/5afce73ab4d594013c65b5f3b2a825d9526fb10b/Figure4_Analysis.qmd
# https://pmc-oa-opendata.s3.amazonaws.com/PMC13392291.1/41467_2026_73661_MOESM3_ESM.zip
# Reuse Figure3_Analysis.qmd ordering, ggplot2 mean_se by group and Figure4_Analysis.qmd group fill by sample. Use published labels for the comparisons. Exon coordinates follow the PDF.
# Panels a through e only. Preserve the published P of 0.015 from e for reproduction. The script is unpaired whereas caption says paired. Do not reuse this test for a new study.
# Rscript --vanilla NLRP3_Fig5ae.R [input_directory] [output_directory]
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


stem <- "NLRP3_Fig5ae"
w <- 183
h <- 132
axis_pt <- 8.2
key_pt <- 7.15
pal <- c(ink = "#182735",
         Exon = "#202D40",
         FISNA = "#4DBBD5",
         LRR2 = "#B7DCB6",
         LRR3 = "#62BBA8",
         LRR4 = "#18887E",
         LRR5 = "#5684C9",
         NACHT = "#D45665",
         NLRC4_HD2 = "#F2BA58",
         NOD2_WH = "#DF7841",
         PYRIN = "#9472B3",
         baseline = "#5AA4C7",
         LPS = "#D76154",
         iso1 = "#D56573",
         iso2 = "#E9BD58",
         iso3 = "#4999C3",
         iso4 = "#8272B3",
         iso5 = "#119985",
         iso6 = "#E68343",
         iso7 = "#365C91",
         iso8 = "#AD518C",
         iso9 = "#68BFC4",
         iso10 = "#A57C55",
         iso11 = "#87AA61")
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

# Panel c uses IF and panel d uses within-sample fractions, as exported.
# Panel e retains the printed P. The source script runs an unpaired test
# whereas the caption describes a paired test. See LEARN.md before reuse.
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(12,1,115),y=c(7,1,12),w=c(168,181,24),h=c(110,130,49))
make_plot <- function(folder) {
  grid <- add_layers(page())
  list2env(load_tables(folder,11),envir=grid)
  with(grid,{
    ex <- read_input(folder,"exons.csv")
    stopifnot(identical(ex$exon,0:10), nrow(me)==144,
              all(me$condition %in% c("0h","3hLPS")),all(me$sample %in% c("HC1","HC2","HC3")),
              all(me$id[me$panel %in% c("c","d")] %in% ids))
    cols <- setNames(pal[paste0("iso",1:11)],ids)
    pair <- c("0h"=unname(pal["baseline"]),"3hLPS"=unname(pal["LPS"]))
    times <- c("0 h","3 h LPS")
    letter <- function(x,y,z) txt(x,y,z,10,0,bold=TRUE)
    heights <- seq(10.6,62.1,length.out=11)
    # a. Keys are on the corresponding structure rows for direct cross-reading.
    letter(2.3,4.4,"a")
    xx <- tracks(42.15,111.5,heights,3.55)
    txt(39.2,4.45,"Exon",key_pt,1)
    txt(xx(ex$x_pt),4.45,ex$exon,key_pt)
    box(37.65,heights-1.34,2.68,2.68,unname(cols),"#354557",.29)
    txt(36,heights,labs,axis_pt,1)
    txt(2.55,heights[c(1,5)],c("R1","R2"),key_pt,0,bold=TRUE)
    txt(115.8,14.65,"Domains",key_pt,0)
    domain <- c("FISNA","LRR2","LRR3","LRR4","LRR5","NACHT","NLRC4_HD2","NOD2_WH","PYRIN")
    domainLabel <- c("FISNA",paste0("LRR_6 (×",2:5,")"),"NACHT","NLRC4_HD2","NOD2_WH","PYRIN")
    for(j in 1:9) key(115.8,14.65+4.73*j,pal[domain[j]],domainLabel[j],2.9)
    # b, c, e. Reuse the published ggplot2 mean_se calculation. Render a
    # deterministic point offset within each condition to expose tied values.
    hatch <- function(x,bw,top,base) {
      if(base-top>1.12){
        yyh <- seq(base-.87,top+.25,by=-.94)
        seg(x-bw/2+.05,yyh,x+bw/2-.05,yyh,"#1B2A36",.38)
      }
    }
    observed <- function(p,id,v,x,bw,yy,col,hatched=FALSE,rad=.49){
      a <- me[me$panel==p & me$id==id & me$condition==names(pair)[v],]
      a <- a[order(a$sample),]
      stopifnot(nrow(a)==3,identical(a$sample,c("HC1","HC2","HC3")))
      est <- ggplot2::mean_se(a$value)
      stopifnot(abs(est$y-mean(a$value))<1e-10)
      bar(x,yy(est$y),yy(0),bw,col)
      if(hatched)hatch(x,bw,yy(est$y),yy(0))
      err(x,yy(est$ymin),yy(est$ymax),min(bw*.31,1.78))
      dot(x+c(-1,0,1)*min(.23*bw,1.6),yy(a$value),rad,"#20252B","white",.26)
    }
    pvalue <- function(x,y,label,prefix=FALSE){
      # Split baseline and exponent to keep the latter in Arial.
      parts <- strsplit(label,"e",fixed=TRUE)[[1]]
      if(length(parts)==1) {txt(x,y,paste0("P = ",label),axis_pt);return(invisible(NULL))}
      pre <- paste0(if(prefix)"P = "else "",parts[1],"×10")
      exp <- sub("-","−",parts[2],fixed=TRUE)
      mm_width <- function(text,pt) as.numeric(systemfonts::string_width(text, family=font,
                                              size=pt,res=720))*25.4/720
      edge <- x+(mm_width(pre,key_pt)-mm_width(exp,6.35))/2
      txt(edge,y,pre,key_pt,1)
      txt(edge+.1,y-.95,exp,6.35,0)
    }
    # right-hand panels have exactly the same x positions
    for(p in c("b","e")){
      upper <- p=="b"
      id <- if(upper)"ENSG00000162711" else "longest_ORF"
      letter(140.3,if(upper)4.4 else 71.2,p)
      base <- if(upper)58.65 else 118.1
      yy <- if(upper)axis_y(155,180,10.4,base,1000,seq(0,1000,200),
                             title="Normalized gene expression",dist=11.95) else
                      axis_y(155,180,75.5,base,.46,seq(0,.4,.1),seq(0,40,10),
                             title="Longest ORF fraction (%)",dist=9.2)
      for(v in 1:2) {
        x <- c(161.5,173.65)[v]
        observed(p,id,v,x,8.45,yy,pair[v],rad=.625)
        tick(x,base,times[v])
      }
      pvalue(167.5,if(upper)5.65 else 71.1,ptag(p,id),upper)
    }
    # c. Condition is a texture within isoform. It remains readable in grey.
    letter(2.3,71.2,"c")
    base <- 118.1
    yy <- axis_y(12.25,90.6,73.6,base,.491,seq(0,.4,.1),seq(0,40,10),
                 "Isoform usage (%)",9.1)
    xs <- seq(16.2,86.75,length.out=11)
    yq <- c(.36,.302,.244,NA,.449,.273,.216,NA,.097,NA,NA)
    for(j in seq_along(ids)){
      cx <- xs[j]
      for(v in 1:2)observed("c",ids[j],v,cx+c(-1.51,1.51)[v],2.92,yy,cols[j],v==2,.438)
      tick(cx,base,c("R1","1","2","3","R2","4","5","6","7","8","9")[j],7.55)
      if(is.finite(yq[j])) {
        sy <- yy(yq[j])
        seg(cx-1.51,sy,cx+1.51,sy,ink,.69)
        seg(cx+c(-1.51,1.51),sy,cx+c(-1.51,1.51),sy+.98,ink,.69)
        pvalue(cx+if(j==1)2.1 else 0,sy-2.52,ptag("c",ids[j]))
      }
    }
    for(v in 1:2){
      x <- c(36,51.5)[v]
      box(x,125.35,3.0,3.0,"#CFD8DD",ink,.4)
      if(v==2) hatch(x+1.5,3,125.35,128.35)
      txt(x+4.25,126.85,times[v],key_pt,0)
    }
    # d. Percentages are the authors' within-sample proportions. Keep the
    # original order from bottom to top. Only large segments receive labels.
    letter(93.4,71.2,"d")
    yy <- axis_y(102.8,139.9,75.5,base,1,seq(0,1,.25),paste0(seq(0,100,25),"%"))
    xs <- 106.3+(0:5)*5.53+rep(c(0,2.3),each=3)
    for(j in 1:6){
      x <- xs[j]; sample_id <- paste0("HC",(j-1)%%3+1);co <- names(pair)[1+(j>3)]
      u <- me[me$panel=="d" & me$sample==sample_id & me$condition==co,]
      val <- u$value[match(ids,u$id)]
      stopifnot(abs(sum(val)-1)<1e-8, length(val)==11)
      levels <- c(0,cumsum(val))
      box(x-2.51,yy(levels[-1]),5.02,base-yy(val),unname(cols))
      box(x-2.51,yy(1),5.02,base-yy(1),NA,ink,.43)
      for(k in which(val>=.115)){
        contrast <- if(k %in% c(4,5,7,8))"white" else "#0F1A22"
        txt(x,yy((levels[k]+levels[k+1])/2),paste0(round(val[k]*100),"%"),6.4,col=contrast)
      }
      tick(x,base,sample_id,7)
    }
    for(v in 1:2) {
      xr <- range(xs[(v-1)*3+1:3])
      seg(xr[1]-2.45,124.2,xr[2]+2.45,124.2,ink,.5)
      txt(mean(xr),126.85,times[v],key_pt)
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
