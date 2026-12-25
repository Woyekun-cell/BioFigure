# Annaldasula et al. | Bioinformatics 2021 | Fig. 1D-E | 10.1093/bioinformatics/btab103
# https://pmc.ncbi.nlm.nih.gov/articles/PMC8479675/#btab103-F1
# https://github.molgen.mpg.de/MayerGroup/IsoTV/blob/master/scripts/visualization.py
# https://github.molgen.mpg.de/MayerGroup/IsoTV/blob/master/scripts/visualization_helpers.py
# https://github.molgen.mpg.de/MayerGroup/IsoTV/archive/refs/heads/master.zip
# Execute the IsoTV preprocessArguments and prepareAnnotation helpers, the plotAnnotation coordinate stage and the published amino acid classification. Recover vector functional tracks at the original paths and adapt plotSequenceAnalysis layout in R.
# Panels D and E only. Exclude expression bars A to C. PTM centers, domains, secondary structure, exon separators and profiles come from the author tutorial vector output. No new prediction or statistical analysis.
# Rscript --vanilla PDK2_Fig1DE.R [input_directory] [output_directory]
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


stem <- "PDK2_Fig1DE"
w <- 183
h <- 117
axis_pt <- 7.55
key_pt <- 6.65
pal <- c(ink = "#192F40",
         long = "#275B80",
         short = "#A04E35",
         phos = "#087E70",
         glyco = "#7059B0",
         myr = "#C74652",
         hydrophobic = "#F7FAFC",
         special = "#704AA4",
         polar = "#DAA12A",
         negative = "#CF5745",
         positive = "#388AC4",
         helix = "#138E87",
         sheet = "#D8764E",
         other = "#F7FAFC")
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

# The top row lengths are exon lengths on IsoTV's compressed coordinate.
# Biological and display boundaries are separate fields in exons.csv.
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(21,1,105),
                           y=c(5,1,78),w=c(160,181,76),h=c(105,115,31))
make_plot <- function(folder) {
  ex <- read_input(folder,"exons.csv")
  aa <- read_input(folder,"residues.csv")
  pt <- read_input(folder,"ptm.csv")
  dm <- read_input(folder,"domains.csv")
  ids <- c("TCONS_00023420","TCONS_00023419")
  stopifnot(!anyDuplicated(ex[c("transcript","letter")]),
            !anyDuplicated(aa[c("transcript","aa_position")]),
            !anyDuplicated(pt),!anyDuplicated(dm),
            all(aa$ss3 %in% c("H","E","C")), all(aa$aa_class %in% c("H","S","L","N","P")),
            all(aa$ptm_density_rel>=0 & aa$ptm_density_rel<=1),
            all(aa$disorder_profile>=0 & aa$disorder_profile<=1),
            all(sapply(list(ex,aa,pt,dm),function(d)setequal(ids,d$transcript))))
  scene <- helpers(page())
  evalq({
    L <- 22.55; R <- 179.8; dx <- (R-L)/407
    A <- function(x)L+dx*x
    G <- function(x)L+(R-L)*x/max(ex$bp_display_end)
    pc <- c(Phosphorylation=pal[["phos"]],Glycosylation=pal[["glyco"]],Myristoylation=pal[["myr"]])
    ac <- setNames(pal[c("hydrophobic","special","polar","negative","positive")],c("H","S","L","N","P"))
    sc <- setNames(pal[c("helix","sheet","other")],c("H","E","C"))
    # Runs avoid distracting white hairlines between adjacent identical residues.
    band <- function(v,scheme,y,ht) {
      b <- rle(v)
      ends <- cumsum(b$lengths)
      box(L,y,dx*length(v),ht,scheme[[1]])
      for(j in seq_along(ends))box(A(ends[j]-b$lengths[j]),y,
          dx*b$lengths[j],ht,scheme[b$values[j]])
      box(L,y,dx*length(v),ht,NA,"#70848F",.29)
    }
    for (k in 1:2) {
      id <- ids[k]
      col <- unname(pal[c("long","short")[k]])
      tr <- ex[ex$transcript==id,]; tr <- tr[order(tr$bp_display_start),]
      b <- aa[aa$transcript==id,]; b <- b[order(b$aa_position),]
      sites <- pt[pt$transcript==id,]; sites <- sites[order(sites$midpoint_0),]
      d <- dm[dm$transcript==id,];d <- d[order(d$aa_start_plot),]
      n <- nrow(b)
      stopifnot(identical(b$aa_position,seq_len(n)),n==c(407,199)[k],
                max(tr$aa_display_end)==n,all(d$aa_end_plot<=n),
                all(sites$midpoint_0<n),all(sites$modification %in% names(pc)))
      y <- c(7.4,16.75)[k]
      txt(L,y-4.09,id,axis_pt,0,col,bold=TRUE)
      lo <- G(tr$bp_display_start); hi <- G(tr$bp_display_end)
      seg(min(lo),y,max(hi),y,col,.81)
      for (j in seq_len(nrow(tr))){
        box(lo[j],y-1.66,hi[j]-lo[j],3.32,col,ink,.37)
        txt((lo[j]+hi[j])/2,y,tr$letter[j],key_pt,.5,"white",bold=TRUE)
        if(j>1){
          mid <- mean(c(lo[j],hi[j-1]))
          box(mid-.72,y-.65,1.44,1.30,"white")
          for(t in c(-.50,.50))seg(mid+t-.24,y+1.25,mid+t+.24,y-1.25,col,.67)
        }
      }
      # Residue tracks have identical origin and pitch on both rows.
      z <- c(23.8,71.6)[k]
      end <- A(n)
      lab <- function(offset,label)txt(L-1.9,z+offset,label,axis_pt,1)
      lab(2.03,"Exon");lab(7.55,"PTM density");lab(13.58,"PTM")
      lab(18.44,"Amino acid");lab(22.56,"Structure")
      lab(28.47,"Domain");lab(36.06,"Disorder")
      lab(42.04,"Position (aa)")
      box(L,z,end-L,3.99,tint(col,.13),tint(col,.60),.4)
      for(j in seq_len(nrow(tr))) {
        tx <- A(tr$aa_display_start[j]);tx2 <- A(tr$aa_display_end[j])
        if(j>1){
          seg(tx,z,tx,z+4,col,.54)
          seg(tx,z+4.1,tx,z+10.74,"#BDCACF",.36)
          seg(tx,z+31.75,tx,z+39.36,"#BDCACF",.36)
        }
        txt((tx+tx2)/2,z+2.03,tr$letter[j],axis_pt,.5,col,bold=TRUE)
      }
      profile <- function(yn,val,height){
        x <- A(b$aa_position-.5); yd <- z+yn; y <- yd-val*height
        poly(c(L,x,end,end,L),c(y[1],y,tail(y,1),yd,yd),tint(col,.16))
        linepath(x,y,col,.72)
        seg(L,yd,end,yd,"#546976",.4)
      }
      profile(10.47,b$ptm_density_rel,5.73)
      seg(L,z+15.65,end,z+15.65,"#5D707B",.72)
      # Keep the exact site midpoints. Alternate head height in dense clusters.
      tiers <- rep(0,nrow(sites))
      px <- A(sites$midpoint_0)
      for(j in seq_along(px)){
        prev <- which(seq_along(px)<j & (px[j]-px)<1.16)
        tiers[j] <- min(setdiff(0:4,tiers[prev]))
        stopifnot(tiers[j]<4)
        top <- z+14.17-.86*tiers[j]; fill <- pc[sites$modification[j]]
        seg(px[j],z+15.65,px[j],top,fill,.74)
      }
      for(j in seq_along(px)){
        rr <- if(min(abs(px[j]-px[-j]))<.95).43 else .615
        dot(px[j],z+14.17-.86*tiers[j],rr,pc[sites$modification[j]],ink,.31)
      }
      band(b$aa_class,ac,z+16.90,3.08)
      band(b$ss3,sc,z+21.01,3.1)
      for(j in seq_len(nrow(d))){
        x <- A(d$aa_start_plot[j]); x1 <- A(d$aa_end_plot[j])
        box(x,z+25.4,x1-x,6.14,tint(col,.19),col,.48)
        labels <- if(j==1)c("Mitochondrial branched-chain","alpha-ketoacid dehydrogenase kinase") else
            c("Histidine kinase, DNA gyrase B","and HSP90-like ATPase")
        for (u in 1:2)txt(mean(c(x,x1)),z+27.12+2.59*(u-1),labels[u],key_pt)
      }
      profile(39.42,b$disorder_profile,7.18)
      for(a in seq(0,n,by=50)){
        seg(A(a),z+39.42,A(a),z+40.24,ink,.47)
        txt(A(a),z+42.04,a,key_pt)
      }
      seg(L,z+4,L,z+15.65,"#778D98",.41)
      seg(end,z+4,end,z+15.65,"#778D98",.41)
      seg(L,z+32.15,L,z+39.42,"#778D98",.41)
      seg(end,z+32.15,end,z+39.42,"#778D98",.41)
    }
    legendX <- c(105.2,133.9,155.3)
    for (k in 1:3)txt(legendX[k],78.0,c("PTM class","Amino acid","Secondary structure")[k],key_pt,0)
    for(j in 1:3){
      x <- legendX[1];y <- 83.2+5.1*(j-1)
      seg(x+1.1,y+1.07,x+1.1,y-.34,pc[j],.75)
      dot(x+1.1,y-.34,.65,pc[j],ink,.33)
      txt(x+3.3,y,names(pc)[j],key_pt,0)
      key(legendX[3],y,sc[j],c("Alpha helix","Beta sheet","Other")[j],3.05)
    }
    for(j in 1:5)key(legendX[2],83.2+5.1*(j-1),ac[j],
                     c("Hydrophobic","Special","Polar","Negative","Positive")[j],2.55)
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
