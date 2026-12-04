# Standalone BioFigure layout for the published plotted hg19 positions.
# Run: Rscript draw_gallery.R data/Fig3-source.xlsx results
# Place the verified Roadmap interval extract next to the workbook.

cx <- function(angle, radius) radius * cos(angle * pi / 180)
cy <- function(angle, radius) radius * sin(angle * pi / 180)

plot_gallery <- function(data) {
  if (is.null(data$segments)) stop("Place chromhmm-segments.tsv next to the workbook for the full four-tissue track")
  sector <- data$sectors
  chr <- sector$chr
  palette <- setNames(c("#457697","#8B564C","#2A897E","#866C9F","#A47944"),chr)
  kind <- c("Epistasis"="#187D70","eQTLs"="#72549B","Chromatin interactions"="#A7B0BE")
  edge <- "#343B47"
  outer <- "#65727D"
  score_cols <- c(occurrence="#2477A1",partners="#B83B6B")
  legend_list <- setNames(data$chromhmm$color,data$chromhmm$state)
  x <- function(c,p) {
    i <- match(c,chr)
    (p-sector$start[i])/(sector$end[i]-sector$start[i])
  }

  before <- graphics::par(no.readonly=TRUE)
  on.exit(graphics::par(before),add=TRUE)
  graphics::par(mar=rep(0,4),family="Arial",ps=6.5,lwd=.55,
                xaxs="i",yaxs="i",xpd=NA,bg="white")
  circlize::circos.clear()
  on.exit(circlize::circos.clear(),add=TRUE)
  circlize::circos.par(start.degree=65,gap.after=c(rep(5,length(chr)-1),48),
    clock.wise=TRUE,cell.padding=rep(0,4),track.margin=c(0,0),unit.circle.segments=920,
    canvas.xlim=c(-1.42,2.42),canvas.ylim=c(-1.24,1.24),points.overflow.warning=FALSE)
  circlize::circos.initialize(factor(chr,levels=chr),xlim=cbind(0,rep(1,length(chr))),
                              sector.width=sector$end-sector$start)

  next_radius <- 1
  track <- function(lo,hi,ylim=c(0,1),fill=NA,border=NA) {
    circlize::circos.trackPlotRegion(ylim=ylim,track.height=hi-lo,
      track.margin=c(0,next_radius-hi),bg.col=fill,bg.border=border,bg.lwd=.6)
    next_radius <<- lo
  }
  thickness <- function(a,half_width) list(lo=pmax(0,a-half_width),hi=pmin(1,a+half_width))
  p_cutoff <- -log10(5e-8)

  # Keep LD-only reference positions in their own slim outside lane.
  track(.985,1,fill="#F1F3F5")
  for (c in chr) {
    t <- data$gwas[data$gwas$chr==c & data$gwas$source=="FUMA Reference Panel",]
    if (!nrow(t)) next
    a <- thickness(x(c,t$pos),.0019)
    circlize::circos.rect(a$lo,0,a$hi,1,sector.index=c,col=t$color,border=NA)
  }

  track(.788,.976,ylim=c(0,14),border=outer)
  for (c in chr) {
    t <- data$gwas[data$gwas$chr==c & data$gwas$source=="GWAS" & is.finite(data$gwas$score),]
    t <- t[order(!t$r2_censored),]
    circlize::circos.lines(c(0,1),rep(p_cutoff,2),sector.index=c,col="#56616E",lty=2,lwd=.61)
    if (nrow(t)) {
      circlize::circos.points(x(c,t$pos),t$score,sector.index=c,pch=21,
        cex=ifelse(t$r2_censored,.27,.39),col=ifelse(t$r2_censored,NA,"#303942"),
        bg=ifelse(t$r2_censored,"#A5ADB79E",t$color))
    }
  }

  tissues <- c("LV","RV","RA","Fetal")
  track(.676,.779,ylim=c(0,4),border=outer)
  for (c in chr) {
    bounds <- sector[sector$chr==c,]
    for (i in seq_along(tissues)) {
      t <- data$segments[data$segments$chr==c & data$segments$tissue==tissues[i],]
      lo <- x(c,pmax(t$start0,bounds$start))
      hi <- x(c,pmin(t$end0,bounds$end))
      ok <- hi>lo
      circlize::circos.rect(lo[ok],i-1+.07,hi[ok],i-.07,sector.index=c,
        col=legend_list[as.character(t$state[ok])],border=NA)
    }
  }

  for (key in c("partners","occurrence")) {
    if (key=="partners") track(.618,.667,border=outer) else track(.560,.609,border=outer)
    for (c in chr) {
      t <- data[[key]][data[[key]]$chr==c,]
      if (!nrow(t)) next
      a <- x(c,t$pos)
      circlize::circos.segments(a,0,a,t$value,sector.index=c,col=score_cols[key],lwd=.63)
    }
  }

  track(.497,.551,fill=unname(palette))
  for (c in chr) {
    circlize::circos.text(.5,.54,c,sector.index=c,facing="inside",niceFacing=TRUE,
                         col="#FFFFFF",font=2,cex=1)
  }
  for (key in c("clumps","loci")) {
    if (key=="clumps") track(.466,.486,fill="#ECEFF2") else track(.433,.455,fill="#ECEFF2")
    for (c in chr) {
      t <- data[[key]][data[[key]]$chr==c,]
      if (!nrow(t)) next
      circlize::circos.rect(x(c,t$start),0,x(c,t$end),1,sector.index=c,border=NA,
        col=if(key=="clumps") "#363D48" else "#209277")
    }
  }
  group_order <- c("Chromatin interactions","eQTLs","Epistasis")
  edges <- data$links
  for (i in order(match(edges$type,group_order))) {
    r <- edges[i,]
    interval <- r$type=="Chromatin interactions"
    alpha <- if (interval) .47 else if(r$type=="Epistasis") .48 else .30
    color <- grDevices::adjustcolor(kind[r$type],alpha.f=alpha)
    a <- x(r$from_chr,c(r$from_start,r$from_end))
    b <- x(r$to_chr,c(r$to_start,r$to_end))
    circlize::circos.link(r$from_chr,if(interval) a else a[1],
                         r$to_chr,if(interval) b else b[1],rou=.433,
                         h.ratio=.54,col=color,border=if(interval) NA else color,lwd=if(interval) .2 else .53)
  }
  draw_genes(data,x,edge)
  draw_keys(data,kind,palette,score_cols)
  invisible(list(loci=nrow(data$loci),clumps=nrow(data$clumps),sectors=nrow(sector),
    links=as.list(table(edges$type)),state_intervals=nrow(data$segments),gene_labels=nrow(data$genes),
    gwas_points=sum(is.finite(data$gwas$score) & data$gwas$source=="GWAS"),
    gwas_missing=sum(is.na(data$gwas$score) & data$gwas$source=="GWAS"),
    reference_rim=sum(data$gwas$source=="FUMA Reference Panel"),
    coordinate_system="hg19",threshold=p_cutoff))
}

draw_genes <- function(data,x,ink) {
  g <- data$genes
  bounds <- data$sectors[match(g$chr,data$sectors$chr),]
  from <- x(g$chr,pmax(g$start,bounds$start))
  to <- x(g$chr,pmin(g$end,bounds$end))
  angle <- function(c,p) circlize::circlize(p,.5,sector.index=c)[1,1]
  first <- mapply(angle,g$chr,from)
  last <- mapply(angle,g$chr,to)
  center <- (first+last)/2
  right <- cx(center,1)>=0
  label_y <- cy(center,1.10)
  for (side in c(FALSE,TRUE)) {
    ids <- which(right==side)
    ids <- ids[order(label_y[ids])]
    spaced <- label_y[ids]
    if (length(ids)>1) {
      for (i in 2:length(ids)) spaced[i] <- max(spaced[i],spaced[i-1]+.068)
    }
    label_y[ids] <- spaced-mean(spaced-label_y[ids])
  }
  for (i in seq_len(nrow(g))) {
    ends <- c(first[i],last[i])
    if (g$strand[i]<0) ends <- rev(ends)
    if (abs(diff(ends))<.7) ends <- center[i]+c(-.35,.35)*sign(diff(ends))
    path <- seq(ends[1],ends[2],length.out=50)
    lines(cx(path,1.030),cy(path,1.030),lwd=1.68,col=ink)
    stalk <- ends[2]-sign(diff(ends))*1.20
    polygon(cx(c(stalk,ends[2],stalk),c(1.017,1.030,1.043)),
            cy(c(stalk,ends[2],stalk),c(1.017,1.030,1.043)),col=ink,border=NA)
    direction <- if (right[i]) 1 else -1
    outer_x <- 1.125*direction
    lines(c(cx(center[i],1.052),cx(center[i],1.086),outer_x),
          c(cy(center[i],1.052),cy(center[i],1.086),label_y[i]),col="#626B77",lwd=.46)
    text(outer_x+direction*.025,label_y[i],g$gene[i],adj=c(if(right[i]) 0 else 1,.5),
         col=ink,cex=.94)
  }
}

draw_keys <- function(data,kind,palette,score_cols) {
  x <- 1.46
  ink <- "#222B37"
  label <- function(y,text,xpos=x,weight=1,cex=1) {
    graphics::text(xpos,y,text,adj=c(0,.5),col=ink,font=weight,cex=cex)
  }
  swatch <- function(y,color,xpos=x,w=.060) {
    graphics::rect(xpos,y-.019,xpos+w,y+.019,col=color,border=NA)
  }
  label(1.11,"Interactions",weight=2,cex=1.11)
  for (i in seq_along(kind)) {
    y <- 1.11-i*.073
    segments(x,y,x+.063,y,col=kind[i],lwd=1.10)
    label(y,names(kind)[i],x+.090)
  }
  label(.78,"Tracks, outer to inner",weight=2,cex=1.11)
  rows <- c("Mapped genes","LD reference sites","GWAS −log10(P)","ChromHMM: fetal heart, RA, RV, LV",
            "Interacting variant count","Occurrence frequency","Chromosome windows","LD clumps","Lo-siRF loci")
  rowcols <- c("#343B47","#BCA777","#CC6156","#818D52",unname(score_cols[c("partners","occurrence")]),
               palette[1],"#363D48","#209277")
  for (i in seq_along(rows)) {
    y <- .78-i*.063
    swatch(y,rowcols[i])
    label(y,rows[i],x+.09,cex=.94)
  }
  y <- .105
  segments(x,y,x+.065,y,col="#56616E",lty=2,lwd=.75)
  label(y,"GWAS P = 5 × 10^-8",x+.09,cex=.93)
  label(.002,"LD r²",weight=2)
  ld <- c("#009CC2","#79D5B8","#F4DC8B","#D7191C")
  for (i in seq_along(ld)) swatch(-.058,ld[i],x+.119*(i-1),.119)
  for (i in seq_len(5)) label(-.118,formatC(.5+.1*i,format="f",digits=1),x+.119*(i-1),cex=.92)
  label(-.250,"ChromHMM states",weight=2,cex=1.10)
  for (i in seq_len(nrow(data$chromhmm))) {
    offset <- if (i<=8L) 0 else .43
    line <- (i-1)%%8L
    y <- -.320-.069*line
    swatch(y,data$chromhmm$color[i],x+offset,.048)
    if (substr(data$chromhmm$color[i],1,7)=="#FFFFFF") {
      rect(x+offset,y-.019,x+offset+.048,y+.019,border="#9199A4",lwd=.50)
    }
    label(y,data$chromhmm$label[i],x+offset+.067,cex=.94)
  }
}

main <- function() {
  args <- commandArgs(trailingOnly=TRUE)
  stopifnot(length(args)==2L)
  script <- sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE)[1])
  source(file.path(dirname(normalizePath(script)),"read_plot_data.R"))
  data <- read_plot_data(args[1])
  out <- args[2]
  dir.create(out,recursive=TRUE,showWarnings=FALSE)
  draw_device <- function(open) {
    open()
    on.exit(grDevices::dev.off(),add=TRUE)
    plot_gallery(data)
  }
  audit <- draw_device(function() ragg::agg_png(file.path(out,"figure.png"),
    width=183,height=118,units="mm",res=300,background="white"))
  draw_device(function() {
    f <- file.path(out,"figure.pdf")
    if (capabilities("aqua")) {
      grDevices::quartz(type="pdf",file=f,width=183/25.4,height=118/25.4,family="Arial",bg="white")
    } else {
      grDevices::cairo_pdf(f,width=183/25.4,height=118/25.4,family="Arial",bg="white")
    }
  })
  jsonlite::write_json(audit,file.path(out,"audit.json"),pretty=TRUE,auto_unbox=TRUE)
}

if (sys.nframe()==0L) main()
