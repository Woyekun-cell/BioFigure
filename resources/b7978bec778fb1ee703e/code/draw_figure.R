# Rebuild the publication's horizontal sample stacks from exact Fig1,b values.
stack_layout <- function(data, groups, classes) {
  required <- c("Sample","Name","Replicate","Class","Abundance")
  stopifnot(all(required %in% names(data)), !anyDuplicated(groups), !anyDuplicated(classes),
    !anyNA(data[required]), length(groups)>0, length(classes)>0,
    setequal(unique(data$Name),groups), setequal(unique(data$Class),classes),
    is.numeric(data$Abundance),all(is.finite(data$Abundance)&data$Abundance>=0),
    !anyDuplicated(data[c("Sample","Class")]))
  samples <- unique(data[c("Sample","Name","Replicate")])
  stopifnot(!anyDuplicated(samples$Sample),!anyDuplicated(samples[c("Name","Replicate")]),
            nrow(data)==nrow(samples)*length(classes))
  totals <- tapply(data$Abundance,data$Sample,sum)
  stopifnot(all(totals<=100+1e-8))
  samples <- samples[order(match(samples$Name,groups),samples$Replicate),]
  # Reverse the legend sequence for the horizontal stack, as in the published panel.
  d <- data[order(match(data$Sample,samples$Sample),match(data$Class,rev(classes))),]
  d$end <- ave(d$Abundance,d$Sample,FUN=cumsum)
  d$start <- d$end-d$Abundance
  d$sample_index <- match(d$Sample,samples$Sample)
  d$group_index <- match(d$Name,groups)
  list(rows=d,samples=samples,totals=totals)
}

class_colors <- setNames(
  c("#25725d","#439b5b","#7bc369","#abd69a","#d8e8b0","#cccda7","#bfb77b",
    "#7e9998","#92B2B2","#83bbbf","#61acc1","#58a0c4","#7087c3","#8973b4","#512972"),
  c("Acidobacteriae","Actinobacteria","Alphaproteobacteria","Bacilli","Bacteroidia",
    "Bdellovibrionia","Blastocatellia","Chlamydiae","Clostridia","Desulfuromonadia",
    "Fimbriimonadia","Gammaproteobacteria","Myxococcia","Planctomycetes","Verrucomicrobiae"))
group_labels <- setNames(c("Soil","Soil wash",1:6,"Recovered","SbRB"),
  c("Soil","SoilWash",paste0("Cycle",1:6),"Recovered","SbRB"))
width_mm <- 128
height_mm <- 126

make_panel <- function(data, groups=group_labels, palette=class_colors, letter="b",
                       succession=intersect(paste0("Cycle", 1:6), names(groups)),
                       axis_label="CSS-normalized\nrelative abundance (%)",
                       category_label="Class", succession_label="Succession cycle") {
  ss <- stack_layout(data,names(groups),names(palette))
  d <- ss$rows
  x0 <- 17
  xspan <- 73
  y0 <- 106
  ymin <- 24
  gap <- 1.0
  bar <- (y0-ymin-(length(groups)-1)*gap)/nrow(ss$samples)
  d$top <- y0-(d$sample_index-1)*bar-(d$group_index-1)*gap
  d$bottom <- d$top-bar
  d$left <- x0+d$start*xspan/100
  d$right <- x0+d$end*xspan/100
  d$Class <- factor(d$Class,levels=names(palette))
  y_groups <- tapply((d$top+d$bottom)/2,d$group_index,mean)
  pos <- x0+xspan*seq(0,100,25)/100

  ncol_key <- ceiling(length(palette)/5)
  if (ncol_key>3L) stop("Reserve more legend width for this category count")
  key <- data.frame(Class=factor(names(palette),levels=names(palette)),
                    x=6.4+(seq_along(palette)-1L)%/%5L*42.8,
                    y=15.7-(seq_along(palette)-1L)%%5L*3.15)
  text <- data.frame(x=c(11,x0+xspan/2,pos,rep(92,length(groups)),5.2,key$x+2.15),
    y=c(122.0,119.7,rep(111.4,length(pos)),unname(y_groups),20.1,key$y),
    label=c(letter,axis_label,seq(0,100,25),unname(groups),category_label,names(palette)),
    size=c(10.3,9.0,rep(8.1,length(pos)),rep(8.0,length(groups)),8.2,rep(7.5,nrow(key))),
    angle=0,hjust=c(.5,.5,rep(.5,length(pos)),rep(0,length(groups)),0,rep(0,nrow(key))),
    face=c("bold",rep("plain",2+length(pos)+length(groups)+nrow(key))))
  p <- ggplot2::ggplot() +
    ggplot2::geom_segment(data=data.frame(x=pos[-1]),ggplot2::aes(x=x,xend=x),
      y=ymin,yend=y0,colour="#B2B2B2",linewidth=.26,linetype="dashed") +
    ggplot2::geom_rect(data=d[d$Abundance>0,],ggplot2::aes(xmin=left,xmax=right,ymin=bottom,ymax=top,fill=Class),colour=NA) +
    ggplot2::annotate("segment",x=x0,xend=x0+xspan,y=y0,yend=y0,colour="#131313",linewidth=.4) +
    ggplot2::annotate("segment",x=x0,xend=x0,y=ymin,yend=y0,colour="#131313",linewidth=.4) +
    ggplot2::geom_segment(data=data.frame(x=pos),ggplot2::aes(x=x,xend=x),y=y0,yend=y0+1.4,
      colour="#131313",linewidth=.32) +
    ggplot2::geom_rect(data=key,ggplot2::aes(xmin=x-.93,xmax=x+.93,ymin=y-.93,ymax=y+.93,fill=Class),colour=NA) +
    ggplot2::scale_fill_manual(values=palette,drop=FALSE) +
    ggplot2::coord_cartesian(xlim=c(0,width_mm),ylim=c(0,height_mm),expand=FALSE) +
    ggplot2::theme_void(base_family="Arial") +
    ggplot2::theme(plot.margin=ggplot2::margin(0,0,0,0),legend.position="none")
  if (length(succession)) {
    yy <- unname(y_groups[match(succession,names(groups))])
    stopifnot(!anyNA(yy))
    p <- p+ggplot2::annotate("segment",x=96.5,xend=96.5,y=min(yy)-1.15,yend=max(yy)+1.15,
       colour="#353535",linewidth=.26)
    text <- rbind(text,data.frame(x=100.4,y=mean(range(yy)),label=succession_label,size=8.0,
      angle=90,hjust=.5,face="plain"))
  }
  p <- p+ggplot2::geom_text(data=text,ggplot2::aes(x=x,y=y,label=label,size=size,hjust=hjust,
    angle=angle,fontface=face),family="Arial",size.unit="pt",lineheight=.98,colour="#151519") +
    ggplot2::scale_size_identity()
  list(plot=p,allowed=unique(as.character(text$label)),segments=d,totals=ss$totals)
}

export_panel <- function(panel,out,style_path="",authorization="",sources=character()) {
  dir.create(out,showWarnings=FALSE,recursive=TRUE)
  if (nzchar(style_path)) {
    style <- new.env()
    sys.source(style_path,style)
    font <- style$bf_font("Arial")
    boxes <- data.frame(id=c("data","labels","legend"),
      x=c(17,91.5,3.5),y=c(24,24,1.5),w=c(73,23,122),h=c(82,82,20))
    style$bf_render_png(panel$plot,file.path(out,"figure.png"),font,panel$allowed,
      width_mm,height_mm,width_mm,min_text_pt=7,dpi=300,boxes=boxes,
      source_files=sources,authorization=authorization,publication_size_class="one-and-half-column")
  } else {
    ragg::agg_png(file.path(out,"figure.png"),width_mm,height_mm,units="mm",res=300,background="white")
    print(panel$plot)
    grDevices::dev.off()
  }
  pdf <- file.path(out,"figure.pdf")
  if (capabilities("aqua")) grDevices::quartz(type="pdf",file=pdf,width=width_mm/25.4,
     height=height_mm/25.4,family="Arial",bg="white")
  else grDevices::cairo_pdf(pdf,width_mm/25.4,height_mm/25.4,family="Arial",bg="white")
  print(panel$plot)
  grDevices::dev.off()
  writeLines(capture.output(sessionInfo()),file.path(out,"session-info.txt"))
}

if (sys.nframe()==0L) {
  args <- commandArgs(trailingOnly=TRUE)
  stopifnot(length(args)>=2L)
  data <- read.csv(args[[1]],check.names=FALSE)
  panel <- make_panel(data)
  stopifnot(nrow(panel$segments)==600L,length(panel$totals)==40L,min(panel$totals)>49,max(panel$totals)<100)
  style <- Sys.getenv("BIOFIGURE_STYLE_R")
  auth <- Sys.getenv("BIOFIGURE_RENDER_AUTHORIZATION")
  export_panel(panel,args[[2]],style,auth,args[-c(1,2)])
}
