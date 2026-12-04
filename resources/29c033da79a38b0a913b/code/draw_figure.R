# Garrido-Sanz and Keel (2025), Fig. 2a. Vector redrawing from published weights.
prepare_alluvial <- function(table, stages, capacity=100, id_order=NULL, stage_order=list()) {
  stopifnot(is.data.frame(table), all(c("ASV","Sample","Abundance","Class") %in% names(table)),
            length(stages) >= 2, !anyNA(stages), all(nzchar(stages)), !anyDuplicated(stages),
            length(capacity) == 1L, is.finite(capacity), capacity > 0)
  id <- as.character(table$ASV)
  stage <- as.character(table$Sample)
  taxon <- as.character(table$Class)
  weight <- table$Abundance
  stopifnot(length(id) > 0, !anyNA(id), all(nzchar(id)), !anyNA(taxon), all(nzchar(taxon)),
            setequal(stage,stages), is.numeric(weight),
            !any(is.nan(weight) | is.infinite(weight) | weight < 0,na.rm=TRUE),
            !anyDuplicated(data.frame(id,stage)),
            length(id) == length(unique(id))*length(stages),
            !anyDuplicated(unique(data.frame(id,taxon))$id))
  if(is.null(id_order)) id_order <- sort(unique(id),decreasing=TRUE,method="radix")
  stopifnot(setequal(id_order,id), !anyDuplicated(id_order), !anyDuplicated(names(stage_order)),
            !length(stage_order) || (!is.null(names(stage_order)) && all(names(stage_order) %in% stages)))
  detected <- !is.na(weight) & weight > 0
  present <- data.frame(id=id[detected],stage=stage[detected],class=taxon[detected],
                        weight=weight[detected], stringsAsFactors=FALSE)
  nodes <- lapply(stages,function(s) {
    rows <- present[present$stage == s, ]
    preferred <- stage_order[[s]]
    stopifnot(!anyDuplicated(preferred),all(preferred %in% rows$id))
    ranks <- c(preferred,setdiff(id_order,preferred))
    rows <- rows[order(match(rows$id,ranks)), ]
    rows$hi <- cumsum(rows$weight)
    rows$lo <- rows$hi-rows$weight
    stopifnot(sum(rows$weight) <= capacity+1e-8)
    rows
  })
  names(nodes) <- stages
  edges <- lapply(seq_len(length(stages)-1L),function(i) {
    left <- nodes[[i]]
    right <- nodes[[i+1L]]
    joined <- match(left$id,right$id)
    list(from=left[!is.na(joined),],to=right[joined[!is.na(joined)],])
  })
  list(nodes=nodes,edges=edges,capacity=capacity,
       abundance=vapply(nodes,function(rows) sum(rows$weight),numeric(1)),
       detected=vapply(nodes,nrow,integer(1)),missing=sum(is.na(weight)),measured_zero=sum(weight == 0,na.rm=TRUE))
}

ring_sectors <- function(counts, denominator) {
  stopifnot(is.numeric(counts), length(counts) >= 2L, !is.null(names(counts)),
            !anyNA(names(counts)), all(nzchar(names(counts))), !anyDuplicated(names(counts)),
            all(is.finite(counts)), all(counts >= 0), all(counts == floor(counts)),
            length(denominator) == 1L, is.finite(denominator), denominator > 0, sum(counts) == denominator)
  end <- cumsum(counts)/denominator
  data.frame(key=names(counts),count=unname(counts),start=c(0,head(end,-1)),end=end,
             stringsAsFactors=FALSE)
}

mm <- function(x) grid::unit(x,"mm")
ink <- "#191B1B"
figure_palette <- c(
  Actinobacteria="#7CB98D",Alphaproteobacteria="#7BC369",Bacilli="#C4E2B9",Bacteroidia="#D8E8B0",
  Bdellovibrionia="#CCCDA7",Fimbriimonadia="#9BCFCD",Gammaproteobacteria="#61ACC1",
  Gemmatimonadetes="#58A0C4",Myxococcia="#9BABD5",Planctomycetes="#AD9DCB",Verrucomicrobiae="#866A9D",
  earlier_cycles="#ABD69A",source_detected="#7DAFAC",not_traced="#2E7272")
text_mm <- function(x,y,words,size=7.7,just="centre",colour=ink,face=1) {
  grid::textGrob(words,mm(x),mm(y),just=just,
                 gp=grid::gpar(fontfamily="Arial",fontsize=size,col=colour,fontface=face,lineheight=1.04))
}
line_mm <- function(x0,y0,x1,y1,colour=ink,lwd=.7) {
  grid::segmentsGrob(mm(x0),mm(y0),mm(x1),mm(y1),gp=grid::gpar(col=colour,lwd=lwd,lineend="butt"))
}

flow_grobs <- function(flow,palette,xrange,centres,bar_height) {
  stopifnot(length(centres) == length(flow$nodes), all(diff(centres) < -bar_height),
            length(xrange) == 2, diff(xrange) > 0,
            all(unique(unlist(lapply(flow$nodes,`[[`,"class"))) %in% names(palette)))
  scale_x <- function(x) xrange[1]+x*diff(xrange)/flow$capacity
  ribbons <- list()
  t <- seq(0,1,length.out=32)
  bend <- 3*t^2-2*t^3
  for (i in seq_along(flow$edges)) {
    from <- flow$edges[[i]]$from
    to <- flow$edges[[i]]$to
    ys <- centres[i]-bar_height/2
    yt <- centres[i+1]+bar_height/2
    y <- ys+t*(yt-ys)
    for(j in seq_len(nrow(from))) {
      lo <- from$lo[j]+bend*(to$lo[j]-from$lo[j])
      hi <- from$hi[j]+bend*(to$hi[j]-from$hi[j])
      ribbons[[length(ribbons)+1L]] <- grid::polygonGrob(mm(scale_x(c(lo,rev(hi)))),mm(c(y,rev(y))),
        gp=grid::gpar(fill=palette[[from$class[j]]],col=NA,alpha=.62))
    }
  }
  bars <- lapply(seq_along(flow$nodes),function(i) {
    n <- flow$nodes[[i]]
    if(!nrow(n)) return(grid::nullGrob())
    grid::rectGrob(mm(scale_x((n$lo+n$hi)/2)),mm(rep(centres[i],nrow(n))),
      mm(n$weight*diff(xrange)/flow$capacity),mm(bar_height),
      gp=grid::gpar(fill=unname(palette[n$class]),col="#1B2020",lwd=.38,linejoin="mitre"))
  })
  do.call(grid::grobTree,c(ribbons,bars))
}

ring_grobs <- function(ring,palette,centre,radius,inner=.65) {
  stopifnot(all(ring$key %in% names(palette)), radius > 0, inner > 0, inner < 1)
  parts <- lapply(which(ring$count > 0),function(i) {
    angle <- pi/2-2*pi*seq(ring$start[i],ring$end[i],
                           length.out=max(3L,ceiling(180*(ring$end[i]-ring$start[i]))))
    x <- radius*cos(angle)
    y <- radius*sin(angle)
    grid::polygonGrob(mm(centre[1]+c(x,inner*rev(x))),mm(centre[2]+c(y,inner*rev(y))),
      gp=grid::gpar(fill=palette[[ring$key[i]]],col=NA))
  })
  do.call(grid::grobTree,parts)
}

plate <- function(data_dir,palette) {
  data <- read.csv(file.path(data_dir,"fig2a-alluvial.csv"),check.names=FALSE)
  printed <- read.csv(file.path(data_dir,"printed-counts.csv"))
  stopifnot(!anyDuplicated(printed$key), all(is.finite(printed$count)), all(printed$count >= 0))
  stages <- c("SoilWash","Cycle6","SbRB")
  ids <- unique(data$ASV)
  stopifnot(all(grepl("^ASV[0-9]+$",ids)))
  id_order <- ids[order(as.integer(sub("^ASV","",ids)),decreasing=TRUE)]
  # The publication arranged the visible SbRB strata independently of the other stages.
  # These label-free placements are resolved by class and the published percentage widths.
  sbrb_order <- c("ASV1954","ASV1943","ASV1942","ASV8733","ASV3478","ASV51","ASV3455",
                  "ASV3443","ASV28","ASV39","ASV22","ASV4588","ASV2240","ASV1950")
  flow <- prepare_alluvial(data,stages,id_order=id_order,stage_order=list(SbRB=sbrb_order))
  counts <- setNames(printed$count,printed$key)
  ring_keys <- c("earlier_cycles","source_detected","not_traced")
  final <- flow$nodes$Cycle6
  source_ids <- union(flow$nodes$SoilWash$id,flow$nodes$SbRB$id)
  stopifnot(all(source_ids %in% final$id), counts[["source_detected"]] == length(source_ids),
            all(counts[stages] >= flow$detected), counts[["Cycle6"]] == flow$detected[["Cycle6"]])
  ring <- ring_sectors(counts[ring_keys],counts[["Cycle6"]])
  stopifnot(nrow(data)==1392L, flow$missing==870L,
            all(round(flow$abundance,2)==c(4.08,100,84.69)), final$class[final$id=="ASV1"]=="Bacteroidia",
            identical(final$id[match(c("ASV1","ASV2"),final$id)],c("ASV1","ASV2")))
  width <- 180
  height <- 80
  xrange <- c(19.4,99.0)
  centres <- c(64.7,43.3,22.0)
  bar <- 6.8
  axis_y <- 69.0
  ruler <- function(val) xrange[1]+val*diff(xrange)/flow$capacity
  breaks <- seq(0,100,25)
  text_rows <- ruler(flow$abundance)+2.2
  pct <- ifelse(abs(flow$abundance-100)<1e-8, "100%",sprintf("%.2f%%",flow$abundance))
  fractions <- paste0(flow$detected,"/",format(counts[stages],big.mark=",",trim=TRUE))
  classes <- names(palette)[names(palette) %in% data$Class]
  legend_x <- rep(c(3.0,39.9,70.5,109.0),each=3)[seq_along(classes)]
  legend_y <- rep(c(10.3,6.8,3.3),length.out=length(classes))
  circ <- c(146.0,36.6)
  summary <- setNames(sprintf("%s ASVs (%.1f%%)",ring$count,100*ring$count/sum(ring$count)),ring$key)
  captions <- c(paste0("Detected in\npropagation cycles:\n",summary[["earlier_cycles"]]),
                paste0("Detected in\nsoil wash or SbRB:\n",summary[["source_detected"]]),
                paste0("Not detected in\nsoil wash/SbRB or cycles:\n",summary[["not_traced"]]))
  x_genus <- function(id) {
    selected <- final[final$id==id,]
    ruler((selected$lo+selected$hi)/2)
  }
  marks <- grid::grobTree(
    flow_grobs(flow,palette,xrange,centres,bar),
    ring_grobs(ring,palette,circ,12.1),
    line_mm(xrange[1],axis_y,xrange[2],axis_y),
    line_mm(xrange[1],centres[3]-bar/2-.8,xrange[1],axis_y),
    line_mm(xrange[1]-.9,centres,xrange[1],centres),
    line_mm(ruler(breaks),axis_y,ruler(breaks),axis_y+1.35),
    text_mm(0.8,77.75,"a",9.5,"left",face=2),
    text_mm(mean(xrange),77.1,"CSS-normalized relative abundance (%)",9),
    text_mm(ruler(breaks),72.6,as.character(breaks),8.2),
    text_mm(16.8,centres,c("Soil wash","RhizCom","SbRB"),8.2,"right"),
    text_mm(text_rows,centres+1.5,pct,7.7,"left"),
    text_mm(text_rows,centres-1.9,fractions,7.7,"left","#666C6E"),
    line_mm(70.0,56.0,x_genus("ASV2"),centres[2]+.15,"#7C8080"),
    line_mm(89.6,58.3,x_genus("ASV1"),centres[2]+.10,"#7C8080"),
    text_mm(70.3,58.25,"Serratia",7.7,face=3),
    text_mm(90.0,60.55,"Flavobacterium",7.7,face=3),
    line_mm(c(160,129.4,135.4),c(50.1,31.9,52.3),
            c(156.45,132.8,138.9),c(46.0,35.7,48.0),"#777E80"),
    text_mm(c(165.0,121.5,129.2),c(57.2,27.4,59.6),captions,7.7,
            colour=c("#588445","#3B8582","#2E7272")),
    text_mm(3.0,14.45,"Class",8.2,"left"),
    grid::rectGrob(mm(legend_x+1.05),mm(legend_y),mm(2.1),mm(2.1),
      gp=grid::gpar(fill=unname(palette[classes]),col=NA)),
    text_mm(legend_x+3.8,legend_y,classes,7.8,"left")
  )
  list(plot=cowplot::ggdraw()+cowplot::draw_grob(marks), flow=flow, ring=ring,
       width=width,height=height, source_overlap=length(intersect(flow$nodes$SoilWash$id,flow$nodes$SbRB$id)))
}

main <- function(args) {
  if(!length(args) %in% c(2L,3L,5L))
    stop("Usage: Rscript draw_figure.R INPUT_DIR OUTPUT_DIR [DESIGN_SPEC [SKILL_ROOT AUTHORIZATION]]")
  dir.create(args[2],recursive=TRUE,showWarnings=FALSE)
  if(length(args)>=3L) {
    spec <- yaml::read_yaml(args[3])
    stopifnot(identical(unlist(spec$palette_semantics),figure_palette))
  }
  fig <- plate(args[1],figure_palette)
  png <- file.path(args[2],"figure.png")
  pdf <- file.path(args[2],"figure.pdf")
  scene <- ggplot2::ggplotGrob(fig$plot)
  if(length(args)==5L) {
    source(file.path(args[4],"scripts/figure_style.R"),local=TRUE)
    font <- bf_font("Arial")
    auth <- jsonlite::read_json(args[5])
    sources <- c(args[3],vapply(auth$bound$sources,`[[`,"","path"))
    boxes <- data.frame(id=c("data","labels","legend","ring"),
      x=c(19.4,0,2.5,107.3), y=c(17.9,18.3,1.8,21.6),
      w=c(80.0,18.8,136.0,72.0), h=c(51.2,51.0,14.0,42.5))
    bf_render_png(fig$plot,png,font,unlist(spec$text_contract$allowed_text),fig$width,fig$height,
      fig$width,sources,boxes,min_text_pt=7.7,authorization=args[5],skill_root=args[4],
      publication_size_class="double-column")
    bf_pdf_open(pdf,fig$width,fig$height,font)
    grid::grid.newpage()
    grid::grid.draw(scene)
    grDevices::dev.off()
    pdf_audit <- bf_pdf_finalize(pdf,font,fig$width,fig$height)
    jsonlite::write_json(pdf_audit,file.path(args[2],"pdf-device.json"),auto_unbox=TRUE,pretty=TRUE)
  } else {
    ragg::agg_png(png,fig$width,fig$height,units="mm",res=300,background="white")
    grid::grid.newpage()
    grid::grid.draw(scene)
    grDevices::dev.off()
    if(capabilities("aqua")) {
      grDevices::quartz(type="pdf",file=pdf,width=fig$width/25.4,height=fig$height/25.4,family="Arial",bg="white")
    } else {
      grDevices::cairo_pdf(pdf,fig$width/25.4,fig$height/25.4,family="Arial",bg="white")
    }
    grid::grid.newpage()
    grid::grid.draw(scene)
    grDevices::dev.off()
  }
  metrics <- list(stages=as.list(fig$flow$abundance),detections=as.list(fig$flow$detected),
                  missing=fig$flow$missing,positive_strata=sum(fig$flow$detected),
                  ribbons=vapply(fig$flow$edges,function(e)nrow(e$from),integer(1)),
                  source_overlap=fig$source_overlap,ring=fig$ring,
                  width_mm=fig$width,height_mm=fig$height,dpi=300)
  jsonlite::write_json(metrics,file.path(args[2],"render-measurements.json"),auto_unbox=TRUE,pretty=TRUE,digits=14)
  writeLines(capture.output(sessionInfo()),file.path(args[2],"session-info.txt"))
}

if(sys.nframe()==0L) main(commandArgs(TRUE))
