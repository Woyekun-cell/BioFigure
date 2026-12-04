# Garrido-Sanz and Keel (2025), Fig. 4c. Draw the tested published coordinates.
font_size <- c(text=5.6, title=6.2)
ink <- "#1E1E24"
quality_colors <- c("1_High-quality"="#917BAF", "2_Good-quality"="#BEA0CE",
                    "3_Medium-quality"="#9EB9DE")
community_colors <- c(SbRB="#D7AE61", RhizCom="#397674", Soil="#B99190")
support_colors <- c("#9B9B9E", "#67676C", "#343439", "#1B1B20")
measure_colors <- list(
  Completeness=c("#ADADAD","#151515"), Contamination=c("#F9F1F5","#9E397B"),
  "Strain het"=c("#F5F3FA","#3C407D"))
measure_limits <- list(Completeness=c(50,100), Contamination=c(0,10), "Strain het"=c(0,100))
fields <- c("parent","node","branch.length","label","isTip","x","y","MAG_ID","LastTax",
            "Genus","Species","Length","Num contigs","Completeness","Contamination",
            "Strain het","Quality","Comm_adscription")

parse_figure_nodes <- function(file, tree_file=NULL) {
  nodes <- utils::read.csv(file, na.strings=c("NA",""), check.names=FALSE,
                           stringsAsFactors=FALSE, colClasses=c(label="character"))
  if (anyDuplicated(names(nodes)) || !all(fields %in% names(nodes)))
    stop("Missing or duplicated tree input columns")
  numeric_fields <- c("parent","node","branch.length","isTip","x","y")
  if (!all(vapply(nodes[numeric_fields], function(v) is.numeric(v) && all(is.finite(v)), logical(1))))
    stop("Invalid numeric tree field")
  if (anyDuplicated(nodes$node) || any(!nodes$isTip %in% c(0,1)) ||
      any(nodes$node!=as.integer(nodes$node)) || any(!nodes$parent %in% nodes$node))
    stop("Tree node keys and parents must be unique and present")
  root <- nodes$node[nodes$parent==nodes$node]
  edges <- nodes[nodes$node!=nodes$parent,]
  tips <- nodes[nodes$isTip==1,]
  tips <- tips[order(tips$y),]
  if (length(root)!=1L || nrow(tips)<4L || anyDuplicated(tips$y) ||
      !identical(as.integer(tips$y), seq_len(nrow(tips))) || anyNA(tips$label) ||
      anyNA(tips$MAG_ID) || anyDuplicated(tips$label) || anyDuplicated(tips$MAG_ID) ||
      !setequal(tips$node, setdiff(nodes$node, edges$parent)))
    stop("Expected one root and distinct, ordered tip identifiers")
  reachable <- root
  for (i in seq_len(nrow(nodes))) {
    next_nodes <- unique(c(reachable, edges$node[edges$parent %in% reachable]))
    if (length(next_nodes)==length(reachable)) break
    reachable <- next_nodes
  }
  parents <- nodes[match(edges$parent,nodes$node),]
  if (length(reachable)!=nrow(nodes) || any(edges$branch.length<0) ||
      any(abs(edges$x-parents$x-edges$branch.length)>1e-10) ||
      abs(nodes$x[nodes$node==root])>1e-10 || max(nodes$x)<=0)
    stop("Tree coordinates disagree with nonnegative branch lengths or connectivity")
  support <- suppressWarnings(as.numeric(nodes$label[nodes$isTip==0 & nodes$node!=root]))
  if (any(!is.na(support) & (!is.finite(support) | support<0 | support>100)))
    stop("Bootstrap support must be a percentage from 0 to 100")
  vals <- tips[c(names(measure_limits),"Length","Num contigs")]
  if (any(!vapply(vals, function(v) is.numeric(v) && all(is.na(v) | is.finite(v)), logical(1))) ||
      any(as.matrix(vals)<0,na.rm=TRUE) || any(as.matrix(vals[names(measure_limits)])>100,na.rm=TRUE))
    stop("Invalid tip-level annotation measurement")
  if (any(!is.na(tips$Quality) & !tips$Quality %in% names(quality_colors)))
    stop("Unknown quality category")
  members <- strsplit(ifelse(is.na(tips$Comm_adscription),"",tips$Comm_adscription),"_and_",fixed=TRUE)
  if (any(!unlist(members) %in% names(community_colors)) || any(vapply(members,anyDuplicated,integer(1))>0L))
    stop("Unknown or duplicated community category")
  counts <- vapply(names(community_colors), function(group) sum(vapply(members,function(keys) group %in% keys,logical(1))), integer(1))

  if (!is.null(tree_file)) {
    tree <- ape::read.tree(tree_file)
    keys <- paste(edges$parent, edges$node)
    author_order <- match(paste(tree$edge[,1],tree$edge[,2]),keys)
    comparison <- nodes$label[match(seq_along(tree$tip.label),nodes$node)]
    internal_labels <- nodes$label[match(nrow(tips)+seq_len(tree$Nnode),nodes$node)]
    if (anyNA(author_order) || length(keys)!=length(author_order) || !identical(tree$tip.label,comparison) ||
        !isTRUE(all.equal(unname(tree$edge.length),edges$branch.length[author_order],tolerance=1e-10)) ||
        !identical(as.character(tree$node.label[-1]),as.character(internal_labels[-1])))
      stop("Source table disagrees with original Newick topology, lengths, tips or supports")
  }
  list(nodes=nodes,tips=tips,edges=edges,parents=parents,root=root,members=members,
       counts=counts,source_tree_checked=!is.null(tree_file))
}

mm <- function(x) grid::unit(x,"mm")
line <- function(x,y,xend,yend,col=ink,lwd=.62,lty=1) {
  if (!all(lengths(list(x,y,xend,yend)))) return(grid::nullGrob())
  grid::segmentsGrob(mm(x),mm(y),mm(xend),mm(yend),
                    gp=grid::gpar(col=col,lwd=lwd,lty=lty,lineend="butt"))
}
box <- function(x,y,w,h,fill=NA,col=NA) {
  if (!all(lengths(list(x,y,w,h)))) return(grid::nullGrob())
  grid::rectGrob(mm(x),mm(y),mm(w),mm(h),just=c("left","centre"),
                 gp=grid::gpar(fill=fill,col=col,lwd=.68))
}
words <- function(x,y,text,just="left",size=font_size["text"],col=ink,face=1) {
  if (!length(text)) return(grid::nullGrob())
  grid::textGrob(text,mm(x),mm(y),just=just,
                 gp=grid::gpar(fontfamily="Arial",col=col,fontsize=unname(size),fontface=face,lineheight=1.05))
}
dot <- function(x,y,diameter,col) {
  if (!length(diameter)) return(grid::nullGrob())
  grid::circleGrob(mm(x),mm(y),r=mm(diameter/2),gp=grid::gpar(fill=col,col=NA))
}
gradient <- function(values,name) {
  values <- pmax(measure_limits[[name]][1],pmin(measure_limits[[name]][2],values))
  position <- (values-measure_limits[[name]][1])/diff(measure_limits[[name]])
  palette <- grDevices::colorRampPalette(measure_colors[[name]])(101)
  palette[round(position*100)+1L]
}

figure_4c <- function(data) {
  # All columns use one y-coordinate map. Annotations can never reorder the branches.
  n <- nrow(data$tips)
  size_mm <- c(width=136,height=min(222,max(138,32+n*1.86)))
  top <- size_mm["height"]-19.5
  bottom <- 4.4
  row_height <- min(3.7,(top-bottom)/n)
  bottom <- top-n*row_height
  yl <- function(value) top-(value-.5)*row_height
  tree <- c(24.5,52.2)
  scale_x <- function(x) tree[1]+x/max(data$nodes$x)*diff(tree)
  x <- c(quality=54,complete=57.05,contamination=60.1,strain=63.15,length=67.9,contigs=79.65,
         community=91.8,ids=100.6,bracket=108.1,taxon=109.7)
  tile_width <- 2.46
  bar_width <- 8.9
  community_width <- 6.9
  tips <- data$tips
  tip_y <- yl(tips$y)
  y <- yl(data$edges$y)
  yparent <- yl(data$parents$y)
  xnode <- scale_x(data$edges$x)
  xparent <- scale_x(data$parents$x)
  bootstrap <- data$nodes[data$nodes$isTip==0 & data$nodes$node!=data$root,]
  support <- suppressWarnings(as.numeric(bootstrap$label))
  valid <- !is.na(support) & support>=70
  bootstrap <- bootstrap[valid,]
  support <- findInterval(support[valid],c(70,80,90,100))
  marks <- list(
    line(scale_x(tips$x),tip_y,x["ids"]-1,tip_y,col="#BFC1C6",lwd=.38,lty=2),
    line(xparent,yparent,xparent,y,lwd=.60),
    line(xparent,y,xnode,y,lwd=.60),
    dot(scale_x(bootstrap$x),yl(bootstrap$y),c(.55,.68,.81,.97)[support],support_colors[support])
  )
  count_tiles <- 0L
  tiles <- list(quality=unname(quality_colors[tips$Quality]),
                complete=gradient(tips[["Completeness"]],"Completeness"),
                contamination=gradient(tips[["Contamination"]],"Contamination"),
                strain=gradient(tips[["Strain het"]],"Strain het"))
  for (key in names(tiles)) {
    marks <- c(marks,list(box(x[key]-.07,(top+bottom)/2,tile_width+.14,top-bottom,"#FFFFFF"),
                         box(x[key],tip_y,tile_width,row_height,tiles[[key]])))
    count_tiles <- count_tiles+sum(!is.na(tiles[[key]]))
  }
  marks <- c(marks,list(box(x["quality"]-.10,(top+bottom)/2,
                          x["strain"]-x["quality"]+tile_width+.20,top-bottom,col=ink)))

  limits <- c(length=max(10,ceiling(max(tips$Length,na.rm=TRUE)/2e6)*2),
              contigs=max(2500,ceiling(max(tips[["Num contigs"]],na.rm=TRUE)/500)*500))
  metrics <- list(length=tips$Length/1e6,contigs=tips[["Num contigs"]])
  for (key in names(metrics)) {
    ok <- !is.na(metrics[[key]])
    bx <- x[key]
    values <- metrics[[key]][ok]
    label <- if (key=="length") "Length (Mbp)" else "Contigs"
    marks <- c(marks,list(
      box(bx,(top+bottom)/2,bar_width,top-bottom,"#FFFFFF",ink),
      box(bx,tip_y[ok],values/limits[key]*bar_width,row_height*.86,
          if (key=="length") "#66A9CC" else "#64AB94"),
      words(bx+bar_width/2,top+7.35,label,"centre",font_size["title"])
    ))
    cuts <- if (key=="length") c(0,2.5,5,7.5,10) else c(0,500,1000,1500,2000,2500)
    shown <- if (key=="length") c(2.5,7.5) else c(0,1500)
    loc <- bx+cuts/limits[key]*bar_width
    marks <- c(marks,list(
      line(loc,top,loc,top+.72),
      words(bx+shown/limits[key]*bar_width,top+2.17,format(shown,trim=TRUE,
            big.mark=",",scientific=FALSE,drop0trailing=TRUE),"centre")
    ))
  }
  marks <- c(marks,list(
    box(x["community"],(top+bottom)/2,community_width,top-bottom,"#FFFFFF",ink),
    words(x["community"]+community_width/2-.45,top+6.2,"Assigned\ncommunity","centre",font_size["title"]),
    words(x["ids"]+1,top+6.2,"MAG ID",size=font_size["title"]),
    words(x["ids"],tip_y,tips$label,col="#48484D")
  ))
  for (i in seq_along(community_colors)) {
    shown <- vapply(data$members,function(groups) names(community_colors)[i] %in% groups,logical(1))
    marks <- c(marks,list(box(x["community"]+(i-1)*community_width/3,tip_y[shown],
                            community_width/3,row_height,unname(community_colors[i]))))
  }

  # Consecutive identical taxon labels use one bracket, keeping all labeled tip rows.
  taxa <- ifelse(is.na(tips$LastTax),"",tips$LastTax)
  run <- rle(taxa)
  ends <- cumsum(run$lengths)
  starts <- ends-run$lengths+1L
  nonempty <- nzchar(run$values)
  ymid <- (tip_y[starts]+tip_y[ends])/2
  genus <- ifelse(is.na(tips$Genus),"",sub(";$","",tips$Genus))
  species <- ifelse(is.na(tips$Species),"",sub(";$","",tips$Species))
  typography <- ifelse(taxa==genus | taxa==species,3L,1L)
  multi <- run$lengths>1L & nonempty
  marks <- c(marks,list(
    words(x["taxon"],ymid[nonempty],run$values[nonempty],face=typography[starts][nonempty]),
    line(x["bracket"],tip_y[starts[multi]],x["bracket"],tip_y[ends[multi]],lwd=.50),
    line(x["bracket"]-.55,tip_y[starts[multi]],x["bracket"],tip_y[starts[multi]],lwd=.50),
    line(x["bracket"]-.55,tip_y[ends[multi]],x["bracket"],tip_y[ends[multi]],lwd=.50),
    line(x["bracket"],ymid[multi],x["bracket"]+.56,ymid[multi],lwd=.50)
  ))

  left <- c(49,54,60,66)
  high <- top+c(2,7.2,12.6,12.6)
  words_end <- c(49.6,55,60,65.75)
  strips <- x[c("quality","complete","contamination","strain")]+tile_width/2
  marks <- c(marks,list(
    words(left[1:3],high[1:3],c("MAG quality","Completeness (%)","Contamination (%)"),
          "right",font_size["title"]),
    words(left[4],high[4],"Strain het. (%)",size=font_size["title"]),
    line(words_end,high-.3,strips,top+1.1,lwd=.48),
    line(strips,top+1.1,strips,top,lwd=.48)
  ))
  ruler_y <- top-min(26,1.9*n)
  ruler_value <- min(.08,max(data$nodes$x)/5)
  ruler <- ruler_value/max(data$nodes$x)*diff(tree)
  ruler_x <- tree[1]-1.1-ruler
  marks <- c(marks,list(line(ruler_x,ruler_y,ruler_x+ruler,ruler_y,lwd=.9),
                        words(ruler_x+ruler/2,ruler_y+2.0,format(signif(ruler_value,2)),"centre")))

  l <- 3.8
  legend_top <- max(86,top-(top-bottom)*.40)
  support_y <- legend_top-c(3.4,5.9,8.4,10.9)
  marks <- c(marks,list(words(l,legend_top,"Bootstrap",size=font_size["title"]),
                       dot(l+1,support_y,c(.55,.68,.81,.97),support_colors),
                       words(l+2.7,support_y,c("≥0.7","≥0.8","≥0.9","1"))))
  cat_legend <- function(y,title,colors,names) {
    offsets <- c(0,2.75,5.5)
    list(words(l,y,title,size=font_size["title"]),
         box(l,y-3.35-offsets,2.25,1.6,unname(colors)),
         words(l+3.2,y-3.35-offsets,names))
  }
  scale_legend <- function(y,title,values,key) {
    width <- 4.1
    left <- l + seq_along(values)*width-width
    list(words(l,y,title,size=font_size["title"]),
         box(left,y-3.7,width,1.45,gradient(values,key)),
         words(left+width/2,y-6.3,format(values,trim=TRUE,drop0trailing=TRUE),"centre"))
  }
  marks <- c(marks,
             cat_legend(legend_top-19,"MAG quality",quality_colors,c("High","Good","Medium")),
             scale_legend(legend_top-33.4,"Completeness (%)",c(60,70,80,90),"Completeness"),
             scale_legend(legend_top-46.5,"Contamination (%)",c(0,2.5,5,7.5),"Contamination"),
             scale_legend(legend_top-59.6,"Strain het. (%)",c(0,50,100),"Strain het"),
             cat_legend(legend_top-72.7,"Assigned community",community_colors,names(community_colors)))

  graphical <- grid::gTree(children=do.call(grid::gList,marks),name="rhizcom-track-tree")
  plot <- ggplot2::ggplot() +
    ggplot2::annotation_custom(graphical,xmin=0,xmax=size_mm[1],ymin=0,ymax=size_mm[2]) +
    ggplot2::coord_cartesian(xlim=c(0,size_mm[1]),ylim=c(0,size_mm[2]),expand=FALSE) +
    ggplot2::theme_void(base_family="Arial") +
    ggplot2::theme(plot.margin=ggplot2::margin(0,0,0,0),plot.background=ggplot2::element_rect(fill="white",colour=NA))
  labels <- Filter(function(mark) inherits(mark,"text"),marks)
  list(plot=plot,labels=labels,size=size_mm,
       counts=list(nodes=nrow(data$nodes), edges=nrow(data$edges), tips=n, attribute_tiles=count_tiles,
           bar_lengths=sum(!is.na(metrics$length)),bar_contigs=sum(!is.na(metrics$contigs)),
           mixed_membership=sum(lengths(data$members)>1), support_dots=nrow(bootstrap),
           taxon_labels=sum(nonempty),taxon_brackets=sum(multi),community=as.list(data$counts)),
       coordinates=list(row_height_mm=row_height,top_mm=top,bottom_mm=bottom,
                        branch_mm_per_unit=diff(tree)/max(data$nodes$x),
                        row_centers_mm=unname(tip_y),tip_ids=tips$label,
                        length_axis_max=unname(limits["length"]),contig_axis_max=unname(limits["contigs"])),
       source_tree_checked=data$source_tree_checked)
}

render_figure <- function(fig,output) {
  dir.create(output,showWarnings=FALSE,recursive=TRUE)
  empty <- function() {
    withCallingHandlers(print(fig$plot),warning=function(w) stop(conditionMessage(w),call.=FALSE))
  }
  fonts <- systemfonts::match_fonts("Arial")
  if (!grepl("(^|/)Arial\\.ttf$",fonts$path[1])) stop("Arial font unavailable")
  for (entry in fig$labels) {
    glyphs <- setdiff(unique(strsplit(paste(entry$label,collapse=""),"")[[1]]),"\n")
    if (!all(systemfonts::glyph_info(glyphs,path=fonts$path[1])$index>0)) stop("Arial glyph missing")
  }
  png <- file.path(output,"figure.png")
  env_files <- Sys.getenv("BIOFIGURE_SOURCE_FILES")
  if (nzchar(env_files)) {
    files <- strsplit(env_files, .Platform$path.sep, fixed=TRUE)[[1]]
    root <- Sys.getenv("BIOFIGURE_ROOT")
    sys.source(file.path(root,"scripts","figure_style.R"),envir=environment())
    spec <- yaml::read_yaml(files[grepl("design-spec[.]yaml$",files)])
    boxes <- data.frame(id=c("data","legend","labels"),
                        x=c(24,3.6,99.8),y=c(4.2,36,4.2),
                        w=c(74.8,20.2,34.4),h=c(198.5,91,198.5))
    bf_render_png(fig$plot,png,bf_font("Arial"),unlist(spec$text_contract$allowed_text),
                  unname(fig$size[1]),unname(fig$size[2]),unname(fig$size[1]),files,boxes,
                  min_text_pt=5.6,text_size_authorization="Published Fig. 4c has 103 aligned tip rows.",
                  authorization=Sys.getenv("BIOFIGURE_AUTH"),skill_root=root,
                  publication_size_class="custom",size_override_basis=spec$output_size$size_rationale$override_basis)
  } else {
    ragg::agg_png(png,fig$size[1],fig$size[2],units="mm",res=300,background="white")
    tryCatch(empty(),finally=grDevices::dev.off())
  }
  pdf <- file.path(output,"figure.pdf")
  if (capabilities("aqua")) {
    grDevices::quartz(type="pdf",file=pdf,width=fig$size[1]/25.4,height=fig$size[2]/25.4,family="Arial",bg="white")
  } else {
    grDevices::cairo_pdf(pdf,fig$size[1]/25.4,fig$size[2]/25.4,family="Arial",bg="white")
  }
  tryCatch(empty(),finally=grDevices::dev.off())
  jsonlite::write_json(list(counts=fig$counts,coordinates=fig$coordinates,source_tree_checked=fig$source_tree_checked,
       rendered_text=unique(unlist(lapply(fig$labels,function(g) g$label))),
       font=fonts$path[1],width_mm=unname(fig$size[1]),height_mm=unname(fig$size[2]),dpi=300),
       file.path(output,"render-measurements.json"),auto_unbox=TRUE,pretty=TRUE,digits=16)
  writeLines(capture.output(sessionInfo()),file.path(output,"session-info.txt"))
}

if (sys.nframe()==0L) {
  args <- commandArgs(trailingOnly=TRUE)
  if (length(args)<2L || length(args)>3L)
    stop("Usage: Rscript draw_figure.R NODES.csv OUTPUT_DIR [AUTHOR_TREE.nwk]")
  render_figure(figure_4c(parse_figure_nodes(args[1],if (length(args)==3L) args[3] else NULL)),args[2])
}
