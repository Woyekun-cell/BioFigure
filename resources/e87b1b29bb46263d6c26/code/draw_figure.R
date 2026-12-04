# Render the publication's existing cladogram coordinates and tip-by-sample abundance marks.
# The polar geometry follows the source ggtree/geom_fruit pattern without re-inferring the tree.

abundance_radius <- function(value,edge,area) edge+area*sqrt(value)

fan_model <- function(input, samples, phyla, origin=c(842,1540), radius=449, opening=45,
                      first_ring=474, ring_step=9.8, dot_edge=1.45, dot_area=3.9) {
  columns <- c("node","parent","x","y","isTip","label","branch.length","Sample","Abundance","Order2","Phylum")
  if (!all(columns %in% names(input))) stop("Missing source topology, tip or ring fields")
  if (anyDuplicated(samples$sample) || anyDuplicated(phyla$phylum) ||
      any(!grepl("^#[0-9A-Fa-f]{6}$",c(samples$color,phyla$color)))) stop("Invalid keyed palette")
  nodes <- unique(input[c("node","parent","x","y","isTip","label","branch.length","Phylum")])
  if (anyNA(nodes$node) || anyDuplicated(nodes$node) || !all(nodes$isTip %in% c(0,1)) ||
      any(!is.finite(nodes$x)) || any(!is.finite(nodes$y)) || any(!is.finite(nodes$branch.length)) ||
      any(nodes$branch.length < 0)) stop("Invalid or discordant source nodes")
  nodes <- nodes[order(nodes$node),]
  roots <- which(nodes$parent==nodes$node)
  parent_index <- match(nodes$parent,nodes$node)
  edge <- which(nodes$parent!=nodes$node)
  if (length(roots)!=1L || anyNA(parent_index) || nodes$x[roots]!=0 ||
      any(nodes$x[edge]<=nodes$x[parent_index[edge]]) ||
      !setequal(nodes$node[nodes$isTip==0],nodes$parent[edge])) stop("Invalid rooted parent topology")
  tips <- nodes[nodes$isTip==1,]
  if (nrow(tips)<3L || anyNA(tips$label) || any(!nzchar(tips$label)) || anyDuplicated(tips$label) ||
      !all(sort(tips$y)==seq_len(nrow(tips))) ||
      length(unique(tips$x))!=1L || any(!tips$Phylum %in% phyla$phylum)) stop("Invalid source tip ranks or taxonomy")
  marks <- input[input$isTip==1,c("node","Sample","Abundance","Order2")]
  absent <- is.na(marks$Sample) & is.na(marks$Abundance) & is.na(marks$Order2)
  marks <- marks[!absent,]
  mark_order <- match(marks$Sample,samples$sample)
  if (anyNA(mark_order) || anyNA(marks$Order2) || any(marks$Order2!=mark_order) ||
      anyDuplicated(marks[c("node","Sample")]) || any(!is.finite(marks$Abundance)) ||
      any(marks$Abundance<0)) stop("Invalid abundance join or ring order")
  marks <- marks[marks$Abundance>0,]
  marks <- marks[order(marks$node,marks$Order2),]
  node_lookup <- match(marks$node,nodes$node)
  span <- (360-opening)*pi/180
  theta <- function(y) (y-.5)/nrow(tips)*span
  angle <- theta(nodes$y)
  radii <- nodes$x*radius/tips$x[1]
  polar <- function(r,a) data.frame(x=origin[1]+r*cos(a),y=origin[2]-r*sin(a))
  starts <- polar(radii[parent_index[edge]],angle[edge])
  ends <- polar(radii[edge],angle[edge])
  radial <- data.frame(x=starts$x,y=starts$y,xend=ends$x,yend=ends$y,node=nodes$node[edge])
  connectors <- do.call(rbind,lapply(edge,function(i) {
    a <- angle[parent_index[i]]
    b <- angle[i]
    points <- seq(a,b,length.out=max(2,ceiling(abs(a-b)*450)+1))
    cbind(polar(radii[parent_index[i]],points),node=nodes$node[i])
  }))
  tip_runs <- rle(tips$Phylum[order(tips$y)])
  ends_at <- cumsum(tip_runs$lengths)
  band <- do.call(rbind,lapply(seq_along(ends_at),function(i) {
    interval <- c(ends_at[i]-tip_runs$lengths[i],ends_at[i])*span/nrow(tips)
    a <- seq(interval[1],interval[2],length.out=max(2,ceiling(diff(interval)*240)))
    cbind(rbind(polar(radius,a),polar(radius+9,rev(a))),run=i,
          color=phyla$color[match(tip_runs$values[i],phyla$phylum)])
  }))
  abundance <- cbind(polar(first_ring+(marks$Order2-1)*ring_step,angle[node_lookup]),
                     marks,once=seq_len(nrow(marks)),
                     color=samples$color[marks$Order2],r=abundance_radius(marks$Abundance,dot_edge,dot_area))
  support_value <- suppressWarnings(as.numeric(nodes$label))
  supported <- which(nodes$isTip==0 & !is.na(support_value) & support_value>=70)
  support <- cbind(polar(radii[supported],angle[supported]),node=nodes$node[supported],
                   value=support_value[supported])
  list(nodes=nodes,tips=tips,radial=radial,connectors=connectors,band=band,abundance=abundance,
       support=support,polar=polar,first_ring=first_ring,ring_step=ring_step,opening=opening,
       dot_edge=dot_edge,dot_area=dot_area)
}

discs <- function(points, steps=24L) {
  k <- rep(seq_len(nrow(points)),each=steps)
  a <- rep(seq(0,2*pi,length.out=steps+1L)[seq_len(steps)],nrow(points))
  data.frame(x=points$x[k]+points$r[k]*cos(a),y=points$y[k]+points$r[k]*sin(a),
             mark=k,color=points$color[k])
}

fan_data_layers <- function(model,branch_width=.165,branch_ink="#111111") {
  node_discs <- transform(model$support,r=rep(2.55,nrow(model$support)),color=rep("#505C9B",nrow(model$support)))
  list(
    ggplot2::geom_path(data=model$connectors,ggplot2::aes(x,y,group=node),linewidth=branch_width,color=branch_ink,lineend="round"),
    ggplot2::geom_segment(data=model$radial,ggplot2::aes(x,y,xend=xend,yend=yend),linewidth=branch_width,color=branch_ink),
    ggplot2::geom_polygon(data=model$band,ggplot2::aes(x,y,group=run,fill=color),color=NA),
    ggplot2::geom_polygon(data=discs(node_discs),ggplot2::aes(x,y,group=mark,fill=color),color=NA),
    ggplot2::geom_polygon(data=discs(model$abundance),ggplot2::aes(x,y,group=mark,fill=color),color=NA)
  )
}

read_input <- function(directory,name) {
  read.csv(file.path(directory,name),stringsAsFactors=FALSE,check.names=FALSE,na.strings=c("","NA"))
}

plot_fan <- function(model,samples,phyla,callouts,arcs,frame=c(0,1529,850,2369)) {
  ink <- "#171719"
  labels <- callouts[c("label","x","y","hjust","face")]
  labels$size <- 7.3
  labels$label <- sub(" & related bacteria","\n& related bacteria",labels$label,fixed=TRUE)
  labels$label <- sub(" & Caenimonas"," &\nCaenimonas",labels$label,fixed=TRUE)
  labels$label <- sub(" & Burkholderiaceae"," &\nBurkholderiaceae",labels$label,fixed=TRUE)
  labels$label <- sub(" & Roseomonas"," &\nRoseomonas",labels$label,fixed=TRUE)
  labels$label <- sub(" & Rurimicrobium"," &\nRurimicrobium",labels$label,fixed=TRUE)

  legend_labels <- function(label,x,y,hjust=0,size=7.3,face="plain") {
    data.frame(label=label,x=x,y=y,hjust=hjust,face=face,size=size,stringsAsFactors=FALSE)
  }
  size_keys <- c(.5,1,2,3,5,7,10)
  size_y <- c(987,1014,1044,1075,1109,1145,1183)
  size_discs <- data.frame(x=13,y=size_y,r=abundance_radius(size_keys,model$dot_edge,model$dot_area),color=ink)
  key_y <- 1969+(seq_len(nrow(phyla))-1)*26.5
  sample_x <- c(1159,1187,1215,1243,1270,1298,1326,1353,1382,1408)
  sample_y <- c(1649,1673,1698,rep(1649,7))
  sample_discs <- data.frame(x=sample_x,y=sample_y,r=8.9,color=samples$color)
  sample_label <- legend_labels(samples$display,
    c(sample_x[1:3]-15,sample_x[4:9],sample_x[10]-8),sample_y+c(0,0,5,rep(25,7)),
    c(rep(1,3),rep(.5,6),0))
  labels <- rbind(labels,legend_labels("e",2,875,0,10.8,"bold"),
                  legend_labels("Relative\nabundance (%)",5,937),
                  legend_labels(as.character(size_keys),37,size_y),
                  legend_labels("Phylum",5,1938),legend_labels(phyla$phylum,36,key_y),
                  legend_labels("Bootstrap support ≥70%",360,2341),
                  legend_labels("Phylum",1232,1777), legend_labels("7",871,1524,.5),
                  legend_labels("Succession\ncycle",1313,1726,.5), sample_label)

  fan_arcs <- do.call(rbind,lapply(seq_len(nrow(arcs)),function(i) {
    a <- seq(arcs$lo_deg[i],arcs$hi_deg[i],length.out=max(3,ceiling((arcs$hi_deg[i]-arcs$lo_deg[i])*1.4))) * pi/180
    cbind(model$polar(586,a),id=i,color=arcs$color[i])
  }))
  x0 <- 842+model$first_ring+(seq_along(sample_x)-1)*model$ring_step
  links <- do.call(rbind,lapply(seq_along(sample_x),function(i) {
    t <- seq(0,1,length.out=40)
    data.frame(x=(1-t)^3*x0[i]+3*(1-t)^2*t*x0[i]+3*(1-t)*t^2*sample_x[i]+t^3*sample_x[i],
               y=(1-t)^3*1546+3*(1-t)^2*t*1585+3*(1-t)*t^2*(sample_y[i]-40)+t^3*(sample_y[i]-9),id=i)
  }))
  phylum_link <- data.frame(x=c(1169,1181,1191,1204,1215,1228),y=c(1855,1836,1813,1792,1783,1781))
  callout_lines <- callouts[!is.na(callouts$line_start_x),]
  # Leave a short break in the two leaders that pass behind the adjacent genus label.
  overlap <- callout_lines$label %in% c("Emticicia","Dyadobacter")
  break_lines <- function(y,ends) {
    cross <- callout_lines[overlap,]
    f <- (y-cross$line_start_y)/(cross$line_end_y-cross$line_start_y)
    cross[[paste0("line_",ends,"_x")]] <- cross$line_start_x+f*(cross$line_end_x-cross$line_start_x)
    cross[[paste0("line_",ends,"_y")]] <- y
    cross
  }
  callout_lines <- rbind(callout_lines[!overlap,],break_lines(2168,"end"),break_lines(2140,"start"))
  guides <- rbind(size_discs,sample_discs,data.frame(x=344,y=2341,r=7.6,color="#505C9B"),
                  data.frame(x=x0,y=1546,r=2.9,color=ink),
                  data.frame(x=1169,y=1855,r=2.8,color=ink))
  rects <- data.frame(y=key_y,color=phyla$color)
  p <- ggplot2::ggplot() + fan_data_layers(model) +
    ggplot2::geom_path(data=fan_arcs,ggplot2::aes(x,y,group=id,color=color),linewidth=1.02,lineend="butt") +
    ggplot2::geom_segment(data=callout_lines,ggplot2::aes(x=line_start_x,y=line_start_y,xend=line_end_x,yend=line_end_y),linewidth=.13,color=ink) +
    ggplot2::geom_path(data=links,ggplot2::aes(x,y,group=id),linewidth=.14,color=ink) +
    ggplot2::geom_path(data=phylum_link,ggplot2::aes(x,y),linewidth=.14,color=ink) +
    ggplot2::geom_segment(data=data.frame(x=c(846,1242),xend=c(891,1382),y=c(1540,1694)),
                         ggplot2::aes(x,y,xend=xend,yend=y),linewidth=.13,color=ink) +
    ggplot2::geom_polygon(data=discs(guides),ggplot2::aes(x,y,group=mark,fill=color),color=NA) +
    ggplot2::geom_rect(data=rects,ggplot2::aes(ymin=y-7.5,ymax=y+7.5,fill=color),xmin=5,xmax=21,color=NA) +
    ggplot2::geom_text(data=labels,ggplot2::aes(x,y,label=label,size=size,hjust=hjust,fontface=face),
                       color=ink,family="Arial",lineheight=.91) +
    ggplot2::scale_fill_identity() + ggplot2::scale_color_identity() + ggplot2::scale_size_identity() +
    ggplot2::scale_y_reverse() +
    ggplot2::coord_fixed(xlim=frame[1:2],ylim=frame[3:4],expand=FALSE,clip="off") +
    ggplot2::theme_void(base_family="Arial") +
    ggplot2::theme(plot.margin=ggplot2::margin(0,0,0,0),plot.background=ggplot2::element_rect(fill="white",colour=NA))
  # geom_text sizes are in millimetres by default.
  p$layers[[length(p$layers)]]$data$size <- labels$size / ggplot2::.pt
  list(plot=p,labels=labels,scene_counts=c(nodes=nrow(model$nodes),tips=nrow(model$tips),
     edges=nrow(model$radial),abundance=nrow(model$abundance),support=nrow(model$support)))
}

render_fan <- function(figure,output,style_file) {
  width <- 180
  height <- 170
  dir.create(output,showWarnings=FALSE,recursive=TRUE)
  style <- new.env()
  if (nzchar(style_file)) sys.source(style_file,style)
  font <- if (nzchar(style_file)) style$bf_font("Arial")$path else systemfonts::match_fonts("Arial")$path
  glyphs <- setdiff(unique(strsplit(paste0(figure$labels$label,collapse=""),"",fixed=TRUE)[[1]]),"\n")
  glyph_ok <- all(systemfonts::glyph_info(glyphs,path=font)$index>0)
  stopifnot(grepl("Arial[.]ttf$",font),glyph_ok)
  draw <- function() {
    on.exit(grDevices::dev.off(),add=TRUE)
    grid::grid.newpage()
    g <- ggplot2::ggplotGrob(figure$plot)
    if (nzchar(style_file)) {
      style$bf_assert_no_canvas_caption(figure$plot)
      style$bf_assert_scientific_grob_text(g)
    }
    grid::grid.draw(g)
  }
  withCallingHandlers({
    ragg::agg_png(file.path(output,"figure.png"),width,height,units="mm",res=300,background="white")
    draw()
    if (capabilities("aqua")) grDevices::quartz(type="pdf",file=file.path(output,"figure.pdf"),
       width=width/25.4,height=height/25.4,family="Arial",bg="white") else
       grDevices::cairo_pdf(file.path(output,"figure.pdf"),width=width/25.4,height=height/25.4,family="Arial",bg="white")
    draw()
  },warning=function(w) stop(conditionMessage(w),call.=FALSE))
  jsonlite::write_json(list(width_mm=width,height_mm=height,dpi=300,font=font,font_check=TRUE,glyph_check=glyph_ok,
    minimum_text_pt=min(figure$labels$size),maximum_text_pt=max(figure$labels$size),
    scientific_grob_text_checked=nzchar(style_file),rendered_text=as.list(unique(figure$labels$label)),
    counts=as.list(figure$scene_counts)),file.path(output,"render-measurements.json"),auto_unbox=TRUE,pretty=TRUE)
  writeLines(capture.output(sessionInfo()),file.path(output,"session-info.txt"))
}

if (sys.nframe()==0L) {
  args <- commandArgs(trailingOnly=TRUE)
  if (length(args)!=2L) stop("Usage: Rscript --vanilla draw_figure.R INPUT_DIR OUTPUT_DIR")
  read <- function(name) read_input(args[1],name)
  samples <- read("sample-colors.csv")
  phyla <- read("phylum-colors.csv")
  figure <- plot_fan(fan_model(read("fig1e-source.csv"),samples,phyla),samples,phyla,
                     read("callouts.csv"),read("callout-arcs.csv"))
  render_fan(figure,args[2],Sys.getenv("BIOFIGURE_STYLE_R"))
}
