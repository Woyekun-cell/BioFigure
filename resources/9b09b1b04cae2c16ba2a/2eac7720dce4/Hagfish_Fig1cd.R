# Marlétaz et al., Nature (2024), Fig. 1c,d, DOI 10.1038/s41586-024-07070-3
# Rscript --vanilla Hagfish_Fig1cd.R [directory_with_CSVs] [output_directory]
# All inputs are plot-ready, with chromosome identifiers and positions as released.
# Palette from BioFigure categorical collections. Grey is reserved for missing CLG.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1D2331"
pal <- c(A1="#4477AA",
  A2="#88CCEE",
  B="#00A087",
  C="#E64B35",
  D="#F1C75B",
  E="#9E3D3D",
  F="#E18727",
  G="#5F559B",
  H="#D68FC6",
  I="#60B785",
  J="#AA3377",
  K="#B5905B",
  L="#7E6148",
  M="#76B7B2",
  N="#647C8A",
  O="#F39B7F",
  P="#A998C8",
  Q="#E6AB02",
  A="#244C66",
  unassigned="#C6CED5")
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
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(italic)"italic" else if(bold)"bold" else "plain",lineheight=.90)))
  }
  plot <- function() {
    cowplot::ggdraw()+cowplot::draw_grob(gTree(children=do.call(gList,g)))+
      theme(plot.background=element_rect(fill='white',colour=NA),plot.margin=unit(rep(0,4),'mm'))
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "Hagfish_Fig1cd"
w <- 180; h <- 145; axis_pt <- 5.5
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,1,137),y=c(16,1,28),
                          w=c(175,178,42),h=c(121,143,67))
load_tables <- function(folder) {
  b <- read_input(folder,"bins.csv")
  ch <- read_input(folder,"chromosomes.csv")
  lk <- read_input(folder,"links.csv")
  b <- b[order(b$block,b$row,b$start_bp,b$base),]
  ch <- ch[order(ch$species,ch$display_order),]
  lk <- lk[order(!is.na(lk$clg),lk$clg,lk$lamprey,lk$lamprey_bp,lk$hagfish,lk$hagfish_bp,method="radix"),]
  stopifnot(!anyNA(b),!anyNA(ch),!anyDuplicated(ch$chr),!anyDuplicated(ch[c("species","display_order")]),
            all(ch$end_bp>0),all(b$n>0), all(b$block %in% 1:4),all(b$start_bp>=0),
            all(b$end_bp>=b$start_bp),all(b$base>=0 & b$base<b$top & b$top<=1),
            all(b$display_clg %in% names(pal)[1:18]),all(b$clg %in% c("Aa",LETTERS[1:17])),
            all(is.na(lk$clg) | lk$clg %in% LETTERS[1:17]))
  id <- interaction(b$block,b$chr,b$window,drop=TRUE)
  stopifnot(all(abs(ave(b$n,id,FUN=sum)*(b$top-b$base)-b$n)<1e-7),
            all(abs(ave(b$top-b$base,id,FUN=sum)-1)<1e-7))
  ij <- unique(b[c("block","row","chr","species")])
  stopifnot(!anyDuplicated(ij[c("block","row")]),!anyDuplicated(ij$chr),
            all(ij$species==c("Hagfish","Lamprey","Lamprey","Gar")[ij$block]))
  for (name in c("lamprey","hagfish")){
    idx <- match(lk[[name]],ch$chr)
    bp <- lk[[paste0(name,"_bp")]]
    stopifnot(!anyNA(idx),all(tolower(ch$species[idx])==name),all(bp>=1 & bp<=ch$end_bp[idx]))
  }
  list(b=b,ch=ch,lk=lk)
}
# Two species are separately fitted to the same width. No shared physical axis below.
make_track <- function(ch,species,gap,span=172) {
  z <- ch[ch$species==species,]
  width <- span-(nrow(z)-1)*gap
  stopifnot(width>0)
  bp_per_mm <- sum(z$end_bp)/width
  seqs <- data.frame(bin_id=species,seq_id=z$chr,length=z$end_bp)
  track <- gggenomes::gggenomes(seqs=seqs,spacing=gap*bp_per_mm)
  lay <- as.data.frame(gggenomes::get_seqs(track))
  stopifnot(identical(as.character(lay$seq_id),z$chr))
  z$x0 <- 4+lay$x/bp_per_mm
  z$x1 <- 4+lay$xend/bp_per_mm
  stopifnot(abs(max(z$x1)-176)<.01)
  z
}
chr_label <- function(x) sub("^chrm?","Chr. ",x)
make_plot <- function(input) {
  tab <- load_tables(input)
  b <- tab$b; lk <- tab$lk
  up <- make_track(tab$ch,"Lamprey",1.16)
  down <- make_track(tab$ch,"Hagfish",1.13)
  with(page(),{
    # Independently drawn taxon profiles. All components are vector shapes.
    fish <- function(x,y,scale,u,v) {
      if (length(u)<100) {
        # Corner cutting keeps the original profile dimensions.
        for(i in 1:2){
          idx <- c(2:length(u),1L)
          soften <- function(z) as.vector(rbind(.82*z+.18*z[idx],.18*z+.82*z[idx]))
          u <- soften(u); v <- soften(v)
        }
      }
      put(polygonGrob(X(x+u*scale),Y(y+v*scale),gp=gpar(fill=ink,col=NA)))
    }
    ribbon <- function(x,y,rad) {
      theta <- atan2(c(diff(y),tail(diff(y),1)),c(diff(x),tail(diff(x),1)))
      dx <- rad*sin(theta); dy <- rad*cos(theta)
      fish(0,0,1,c(x-dx,rev(x+dx)),c(y+dy,rev(y-dy)))
    }
    txt(64.5,2.5,"Cyclostomes",6.65)
    txt(153.5,2.5,"Gnathostomes",6.65)
    seg(c(1.3,129.8),5,c(127.8,178.7),5,lwd=.62)
    # Hagfish with a recurved tail.
    t <- seq(0,1,length.out=150)
    xy <- splinefun(seq(0,1,length.out=9),c(21,24,30,34,35.4,34.1,30,25.5,22.4))
    yy <- splinefun(seq(0,1,length.out=9),c(7.5,7.7,7.4,7.8,9.6,11.3,11.5,11.15,11.85))
    ribbon(xy(t),yy(t),approx(c(0,.035,.16,.36,.7,.89,1),c(.04,.48,.66,.72,.6,.49,.04),t)$y)
    seg(21.11,c(7.45,7.55),20.6,c(7.25,7.8),lwd=.37)
    # Lamprey with adjacent dorsal fins.
    fish(90,9.35,1,c(-11,-10.5,-8,-5,-1,2,4,5,5.7,6.6,7,8,8.8,9.6,10.6,11,10.9,9.4,7,4,1,-2,-5,-8,-10.4,-11),
       c(-.12,-.47,-.69,-.76,-.68,-.48,-.45,-.88,-.91,-.51,-.53,-1.12,-.86,-.39,-.48,-.35,.05,.38,.86,1.07,1,.73,.52,.4,.41,.2))
    # Long-snouted gar with rear-set fins.
    fish(155,9.15,.93,c(-12,-9.5,-6,-4,-1,4,5.4,6.5,7.3,7.6,7.2,6.3,7.8,9.1,10.4,10.9,11,10.7,10.1,9,7.4,6.5,7.4,7.8,7.4,6.4,5,1.4,2.2,2.3,1.6,.7,.3,-4,-3.4,-3.5,-4.3,-4.8,-7,-9.3,-12),
       c(-.25,-.28,-.91,-1.26,-1.4,-1.29,-2.78,-3,-2.89,-2.26,-1.55,-.76,-.6,-1.32,-1.6,-1.18,.13,1.29,1.65,1.47,.76,.67,1.2,2.1,2.54,2.28,1.18,1.23,2.3,2.95,2.86,2.14,1.32,1,2.35,2.83,2.34,.76,.44,.18,.16))
    txt(c(2.2,48.75,130.6),12.42,c("Hagfish","Lamprey","Gar"),6.3,0)
    seg(c(1.3,48,129.8),14.65,c(46.6,127.8,178.7),14.65,lwd=.64)
    # Upper section. The two lamprey columns share a common bp-to-mm ratio.
    left <- c(10.1,57,102.5,138)
    scaleMb <- c(.174,1.011,1.011,.547)
    for(j in 1:4){
      r <- b[b$block==j,]; o <- left[j]; sc <- scaleMb[j]
      pitch <- 67/max(r$row)
      ht <- pitch*c(.77,.65,.65,.74)[j]
      yc <- function(k) 17.05+pitch*(k-.5)
      v <- !duplicated(r$row)
      txt(o-.8,yc(r$row[v]),chr_label(r$chr[v]),5.2,1)
      xmax <- ave(r$end_bp,r$chr,FUN=max)
      box(o,yc(r$row[v])-ht/2,sc*xmax[v]/1e6,ht,"#E0E4E9")
      group <- r$display_clg
      # A sole recorded position has zero span. Mark it with a narrow hairline.
      bw <- (r$end_bp-r$start_bp)*sc/1e6
      box(o+r$start_bp*sc/1e6,yc(r$row)+ht*(.5-r$top),pmax(bw,.042),
          ht*(r$top-r$base),unname(pal[group]))
      ticks <- list(seq(0,200,50),seq(0,30,10),seq(0,20,10),seq(0,60,20))[[j]]
      tx <- o+ticks*sc
      seg(o,84.45,max(tx),84.45,lwd=.59)
      seg(tx,84.45,tx,85.25,lwd=.56)
      txt(tx,86.72,ticks,5.35)
      bx <- c(40.8,86.6,122.45,162.0)[j]; by <- c(79.7,79.7,79.7,66.3)[j]
      seg(bx-5*sc,by,bx+5*sc,by,lwd=.83)
      txt(bx,by+1.98,"10 Mb",5.25)
    }
    txt(175.25,30.5,"CLG",6)
    ly <- 33.5+(0:17)*2.78
    box(172.5,ly-1.22,2.38,2.44,unname(pal[1:18]))
    txt(175.45,ly,names(pal)[1:18],5.55,0)
    # Lower section. No CLG is imputed for unassigned pairs.
    top <- 102.6; bot <- 133.1; height <- 2.95
    seg(c(137,157.7),91.95,c(140.2,160.9),91.95,unname(pal[c("A","unassigned")]),1.85)
    txt(c(141,161.8),91.95,c("A (unsplit)","Unassigned"),5.55,0)
    position <- function(d,id,bp){
      k <- match(id,d$chr)
      d$x0[k]+(d$x1[k]-d$x0[k])*(bp-1)/(d$end_bp[k]-1)
    }
    start <- position(up,lk$lamprey,lk$lamprey_bp)
    end <- position(down,lk$hagfish,lk$hagfish_bp)
    t <- seq(0,1,length.out=43); smooth <- t*t*(3-2*t)
    for(missing in c(TRUE,FALSE)){
      j <- which(is.na(lk$clg)==missing)
      if(!length(j)) next
      xx <- rep(start[j],each=length(t))+as.vector(smooth%o%(end[j]-start[j]))
      yy <- rep(top+height+(bot-top-height)*t,times=length(j))
      put(polylineGrob(X(xx),Y(yy),id.lengths=rep(length(t),length(j)),
         gp=gpar(col=if(missing) pal["unassigned"] else unname(pal[lk$clg[j]]),
                 alpha=if(missing) .23 else .58,lwd=if(missing) .265 else .43,lineend="butt")))
    }
    draw_bars <- function(d,y) {
      for(k in seq_len(nrow(d))){
        len <- d$x1[k]-d$x0[k]
        put(roundrectGrob(X(d$x0[k]),Y(y),X(len),unit(height/h,"npc"),just=c(0,1),
            r=unit(min(.42,len*.26),"mm"),gp=gpar(fill="#B8C1CA",col="#455365",lwd=.44)))
        seg(d$x0[k]+len*.23,y+.34,d$x1[k]-len*.23,y+.34,col="#E3E8ED",lwd=.75)
      }
    }
    draw_bars(up,top);draw_bars(down,bot)
    txt((up$x0+up$x1)/2,top-.55,chr_label(up$chr),5.1,0,angle=90)
    txt((down$x0+down$x1)/2,bot+height+1.8,chr_label(down$chr),5.2)
    species_title <- function(y,common,latin){
      pieces <- c(paste0(common," ("),latin,")")
      len <- systemfonts::string_width(pieces,family=font,size=6.15,res=720)*25.4/720
      x <- 90-sum(len)/2
      for(k in 1:3){txt(x,y,pieces[k],6.15,0,italic=k==2);x <- x+len[k]}
    }
    species_title(91.95,"Lamprey","P. marinus")
    species_title(142.2,"Hagfish","E. atami")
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
