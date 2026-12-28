# BioFigure reusable safeguards. Source into the analysis script; no global theme changes.
bf_skill_root <- local({
  source_file <- tryCatch(sys.frame(1)$ofile, error=function(e) NULL)
  if(is.null(source_file)) normalizePath(getwd()) else normalizePath(file.path(dirname(source_file),'..'))
})
bf_resolve_skill_root <- function(skill_root=NULL) {
  valid<-function(path) is.character(path)&&length(path)==1&&nzchar(path)&&
    file.exists(file.path(path,'static','core','execution-contract.yaml'))&&
    file.exists(file.path(path,'scripts','authorize_render.py'))&&
    file.exists(file.path(path,'scripts','figure_style.R'))
  if(!is.null(skill_root)) {
    if(valid(skill_root)) return(normalizePath(skill_root,mustWork=TRUE))
    stop('BIOFIGURE_SKILL_ROOT must point to an installed BioFigure Skill root')
  }
  configured<-Sys.getenv('BIOFIGURE_SKILL_ROOT',unset='')
  if(nzchar(configured)) {
    if(valid(configured)) return(normalizePath(configured,mustWork=TRUE))
    stop('BIOFIGURE_SKILL_ROOT must point to an installed BioFigure Skill root')
  }
  if(valid(bf_skill_root)) return(normalizePath(bf_skill_root,mustWork=TRUE))
  stop('set BIOFIGURE_SKILL_ROOT or pass skill_root to the installed BioFigure Skill root')
}
# Resolve short names as complete IDs so viridis-10 and viridis-magma remain distinct.
.bf_scientific_scale <- function(id,root) {
  scales <- jsonlite::read_json(file.path(root,'palettes/scientific-scales.json'),simplifyVector=FALSE)
  matches <- Filter(function(p) tolower(id) %in% tolower(c(p$code,paste0('bf-',p$code),p$scheme)),scales)
  if(length(matches)>1) stop('ambiguous scientific scale: ',id)
  if(length(matches)) matches[[1]]
}
bf_palette <- function(palette_id=NULL,kind=NULL,n=NULL,levels=NULL,direction=1,skill_root=NULL) {
  root <- bf_resolve_skill_root(skill_root)
  library <- yaml::read_yaml(file.path(root,'palettes/palette-library.yaml'))
  if(!is.null(kind) && (!is.character(kind)||length(kind)!=1||is.na(kind)||
      !kind %in% c('categorical','sequential','diverging'))) stop('unknown palette kind')
  if(is.null(palette_id)) {
    if(is.null(kind)) stop('declare palette kind or palette_id')
    palette_id <- library$default_palettes[[kind]]
  }
  if(!is.character(palette_id)||length(palette_id)!=1||is.na(palette_id)) stop('invalid palette_id')
  if (grepl('^[bBgG][0-9]{2}$',palette_id)) palette_id <- paste0('bf-',tolower(palette_id))
  found <- Filter(function(p) identical(p$id,palette_id),library$palettes)
  if(!length(found)) {
    scale <- .bf_scientific_scale(palette_id,root)
    if(!is.null(scale)) {
      palette_id <- paste0('bf-',tolower(scale$code))
      found <- list(list(id=palette_id,kind=scale$kind,colors=scale$stops))
    }
  }
  if(length(found)!=1) stop('unknown palette: ',palette_id)
  palette <- found[[1]]
  if(!is.null(kind) && !identical(kind,palette$kind)) stop('palette kind mismatch')
  kind <- palette$kind
  if(!is.numeric(direction)||length(direction)!=1||is.na(direction)||!direction %in% c(-1,1))
    stop('direction must be 1 or -1')
  if(!is.null(levels)) {
    if(kind!='categorical') stop('levels are only for categorical palettes')
    if(!is.character(levels)||!length(levels)||anyNA(levels)||any(!nzchar(trimws(levels)))||anyDuplicated(levels))
      stop('levels must be unique non-empty category labels')
    if(!is.null(n) && (!is.numeric(n)||length(n)!=1||is.na(n)||n!=length(levels))) stop('n must equal length(levels)')
    n <- length(levels)
  }
  colors <- unlist(palette$colors,use.names=FALSE)
  if(!is.null(palette$lookup_table)) {
    path <- normalizePath(file.path(root,palette$lookup_table$path),mustWork=TRUE)
    if(!startsWith(path,paste0(normalizePath(file.path(root,'palettes')),.Platform$file.sep)))
      stop('lookup table must be inside palettes/')
    if(digest::digest(file=path,algo='sha256')!=palette$lookup_table$sha256) stop('palette lookup hash mismatch')
    data <- utils::read.csv(path,stringsAsFactors=FALSE)
    data <- data[data$palette_id==palette_id,,drop=FALSE]
    if(nrow(data)!=palette$lookup_table$rows || any(!is.finite(data$position))||
       !isTRUE(all.equal(data$position,seq(0,1,length.out=nrow(data)),tolerance=1e-12))||
       any(!grepl('^#[0-9A-F]{6}$',data$hex))) stop('invalid palette lookup data')
    colors <- data$hex
  }
  if(is.null(n)) n <- length(colors)
  if(!is.numeric(n)||length(n)!=1||!is.finite(n)||n<1||n>4096||n!=as.integer(n))
    stop('n must be one finite integer from 1 to 4096')
  if(kind=='categorical') {
    if(n>length(colors)) stop('requested colors exceed category capacity; use another named palette or facet')
    colors <- colors[seq_len(n)]
  } else {
    if(n<3) stop('continuous palettes require at least 3 colors')
    if(n!=length(colors) && grepl('^bf-g',palette_id)) {
      # Interpolate on 8-bit channel values, matching the Python previews at half steps.
      pos <- (seq_len(n)-1)*(length(colors)-1)/(n-1)
      i <- pmin(floor(pos),length(colors)-2)
      anchors <- t(grDevices::col2rgb(colors))
      left <- anchors[i+1,,drop=FALSE]
      delta <- anchors[i+2,,drop=FALSE]-left
      colors <- grDevices::rgb(round(left+delta*(pos-i)),maxColorValue=255)
    } else if(n!=length(colors)) colors <- grDevices::rgb(
      round(grDevices::colorRamp(colors,space='Lab')(seq(0,1,length.out=n))),maxColorValue=255)
  }
  if(direction==-1) colors <- rev(colors)
  if(!is.null(levels)) names(colors) <- levels
  colors
}
.bf_colour_mapping <- function(kind,palette_id,limits,center,direction,skill_root) {
  if(!kind %in% c('sequential','diverging')) stop('continuous mapping requires sequential or diverging kind')
  if(!is.numeric(limits)||length(limits)!=2||any(!is.finite(limits))||limits[1]>=limits[2]||!is.finite(diff(limits)))
    stop('continuous colors require finite increasing limits')
  if(kind=='diverging') {
    if(!is.numeric(center)||length(center)!=1||!is.finite(center)||center<=limits[1]||center>=limits[2])
      stop('diverging colors require an explicit interior center')
  } else if(!is.null(center)) stop('center is only for diverging colors')
  colors <- bf_palette(palette_id,kind=kind,n=if(kind=='diverging')257 else 256,
                       direction=direction,skill_root=skill_root)
  positions <- seq(0,1,length.out=length(colors))
  if(kind=='diverging') {
    fraction <- (center-limits[1])/diff(limits)
    positions <- ifelse(positions<=.5,2*positions*fraction,
                        fraction+2*(positions-.5)*(1-fraction))
  }
  list(colors=colors,positions=positions,breaks=limits[1]+positions*diff(limits))
}
.bf_colour_scale <- function(aesthetics,kind,palette_id,levels,limits,center,direction,na.value,skill_root,...) {
  if(kind=='categorical') {
    if(is.null(levels)) stop('categorical scale requires explicit named levels')
    if(!is.null(limits)||!is.null(center)) stop('numeric limits and center are only for continuous scales')
    return(ggplot2::scale_discrete_manual(aesthetics,
      values=bf_palette(palette_id,kind,levels=levels,direction=direction,skill_root=skill_root),
      limits=levels,drop=FALSE,na.value=na.value,...))
  }
  mapping <- .bf_colour_mapping(kind,palette_id,limits,center,direction,skill_root)
  ggplot2::scale_colour_gradientn(colours=mapping$colors,values=mapping$positions,
    limits=limits,na.value=na.value,aesthetics=aesthetics,...)
}
bf_scale_colour <- function(kind,palette_id=NULL,levels=NULL,limits=NULL,center=NULL,
                            direction=1,na.value='#D9DDE2',skill_root=NULL,...) {
  .bf_colour_scale('colour',kind,palette_id,levels,limits,center,direction,na.value,skill_root,...)
}
bf_scale_fill <- function(kind,palette_id=NULL,levels=NULL,limits=NULL,center=NULL,
                          direction=1,na.value='#D9DDE2',skill_root=NULL,...) {
  .bf_colour_scale('fill',kind,palette_id,levels,limits,center,direction,na.value,skill_root,...)
}
bf_colour_function <- function(kind,palette_id=NULL,limits=NULL,center=NULL,direction=1,skill_root=NULL) {
  mapping <- .bf_colour_mapping(kind,palette_id,limits,center,direction,skill_root)
  ramp <- circlize::colorRamp2(mapping$breaks,mapping$colors,space='LAB')
  # Match ggplot2 censoring; clipping must be a declared data transformation.
  fun <- function(x,return_rgb=FALSE,max_value=1) {
    result <- ramp(x,return_rgb=return_rgb,max_value=max_value)
    outside <- !is.na(x) & (x<limits[1] | x>limits[2])
    if(return_rgb && is.matrix(result)) result[outside[!is.na(x)],] <- NA_real_
    else result[outside] <- NA_character_
    result
  }
  attributes(fun) <- attributes(ramp)
  fun
}
bf_font <- function(family='Arial') {
  if (!family %in% c('Arial','Helvetica')) stop('font must be Arial or Helvetica; document scientific glyph exceptions separately')
  fonts <- systemfonts::system_fonts()
  if (!family %in% fonts$family) stop('requested font is not installed')
  resolved <- systemfonts::match_fonts(family)
  info <- systemfonts::font_info(path=resolved$path, index=resolved$index)
  if (info$family[1] != family || !file.exists(resolved$path[1])) stop('font fallback detected')
  systemfonts::string_width('Ag012',path=resolved$path[1],index=resolved$index[1],size=7)
  list(family=family,path=resolved$path[1],index=resolved$index[1])
}
bf_validate_publication_size <- function(width_mm,height_mm,size_class='single-column',size_override_basis=NULL) {
  if(!is.numeric(width_mm)||length(width_mm)!=1||!is.finite(width_mm)||width_mm<=0||
     !is.numeric(height_mm)||length(height_mm)!=1||!is.finite(height_mm)||height_mm<=0)
    stop('final publication width and height must be positive finite millimetres')
  ranges<-list(
    'single-column'=c(89,90,170),
    'one-and-half-column'=c(120,136,170),
    'double-column'=c(180,183,170),
    'custom'=c(50,210,247))
  if(!size_class %in% names(ranges)) stop('unsupported publication size class')
  rule<-ranges[[size_class]]
  if(width_mm<rule[1]||width_mm>rule[2])
    stop(sprintf('%s width must be %g..%g mm',size_class,rule[1],rule[2]))
  if(height_mm>rule[3]) stop(sprintf('%s height exceeds %g mm',size_class,rule[3]))
  if(size_class=='custom' && (is.null(size_override_basis)||!is.character(size_override_basis)||
      length(size_override_basis)!=1||!nzchar(trimws(size_override_basis))))
    stop('custom publication size requires a documented journal or user basis')
  TRUE
}
bf_legend_sizes <- function(size=7, min_text_pt=min(6,size)) {
  stopifnot(is.numeric(size),length(size)==1,is.finite(size),size>=5,
            is.numeric(min_text_pt),length(min_text_pt)==1,is.finite(min_text_pt),
            min_text_pt>=5,min_text_pt<=size)
  label <- max(min_text_pt,round(.88*size*2)/2)
  list(legend_text=label,legend_title=min(size,label+.5))
}
bf_theme <- function(font, size=7, min_text_pt=min(6,size)) {
  key <- bf_legend_sizes(size,min_text_pt)
  ggplot2::theme_classic(base_size=size,base_family=font$family) +
    ggplot2::theme(text=ggplot2::element_text(family=font$family,colour='black',face='plain'),
      axis.text=ggplot2::element_text(size=size,colour='black'),
      axis.title=ggplot2::element_text(size=size,face='bold'),
      axis.line=ggplot2::element_line(colour='#111111',linewidth=.35),
      axis.ticks=ggplot2::element_line(colour='#111111',linewidth=.35),
      axis.ticks.length=grid::unit(1,'mm'),
      panel.grid=ggplot2::element_blank(),
      panel.background=ggplot2::element_rect(fill='white',colour=NA),
      plot.background=ggplot2::element_rect(fill='white',colour=NA),
      legend.background=ggplot2::element_rect(fill='white',colour=NA),
      legend.key=ggplot2::element_rect(fill='white',colour=NA),
      legend.box.spacing=grid::unit(2,'mm'),panel.spacing=grid::unit(3,'mm'),
      legend.position='right',legend.margin=ggplot2::margin(.5,.5,.5,.5,unit='mm'),
      legend.spacing=grid::unit(1.5,'mm'),
      legend.text=ggplot2::element_text(size=key$legend_text,face='plain',colour='#485866'),
      legend.title=ggplot2::element_text(size=key$legend_title,face='plain',colour='#293B4B'),
      legend.key.size=grid::unit(3,'mm'),
      legend.key.width=grid::unit(3,'mm'),legend.key.height=grid::unit(3,'mm'),
      strip.background=ggplot2::element_blank(),
      strip.text=ggplot2::element_text(size=size,face='bold'),
      plot.margin=ggplot2::margin(3,3,3,3,unit='mm'))
}
# Role-specific starting values, not journal mandates or global geom defaults.
# Layer parameters for filled marks. Keep the legend glyph tied to its layer.
bf_outline <- function(mark, palette=NULL, background='white', edge=NULL) {
  widths <- c(bar=.21, pie=.16, violin=.20, box=.19, polygon=.16, legend=.16,
              point=.18, bubble=.16, node=.15, heatmap=.10)
  if(!is.character(mark) || length(mark)!=1L || !mark %in% names(widths))
    stop('unknown outline mark')
  width <- widths[[mark]]
  if(is.null(edge)) {
    weights <- c(.299,.587,.114)
    bg <- sum(grDevices::col2rgb(background)[,1]*weights)
    tone <- if(length(palette)) sum(rowMeans(grDevices::col2rgb(unique(palette)))*weights) else 160
    edge <- if(tone < 96 || (bg < 128 && tone < 192)) '#F5F5F5' else
      if(tone >= 210 && mark!='heatmap') '#000000' else '#808080'
  }
  if(mark %in% c('point','bubble','node'))
    return(list(colour=edge, stroke=width))
  list(colour=edge, linewidth=width)
}
bf_mark_style <- function(role, palette=NULL, background="white", edge=NULL) {
  outline <- function(mark) bf_outline(mark,palette,background,edge)
  styles <- list(
    'replicate-point'=c(list(shape=21,fill_alpha=.77,edge_alpha=1,size=2),outline('point')),
    'hollow-point'=c(list(shape=21,fill_alpha=0,edge_alpha=1,size=2),outline('point')),
    'dense-point'=list(shape=16,alpha=.30,size=.65,stroke=0),
    'individual-line'=list(alpha=.28,linewidth=.28),
    'summary-line'=list(alpha=1,linewidth=.68),
    'uncertainty-band'=list(alpha=.18,colour=NA_character_),
    'distribution-fill'=c(list(fill_alpha=.38,edge_alpha=1),outline('violin')),
    'continuous-bubble'=c(list(shape=21,fill_alpha=1,edge_alpha=1),outline('bubble')),
    'bar-fill'=c(list(fill_alpha=.87,edge_alpha=1),outline('bar')))
  if(!is.character(role)||length(role)!=1||is.na(role)||!role %in% names(styles))
    stop('unknown mark role')
  styles[[role]]
}
bf_fill_alpha <- function(colour,alpha) {
  if(!is.numeric(alpha)||length(alpha)!=1||!is.finite(alpha)||alpha<0||alpha>1)
    stop('alpha must be one finite number in [0,1]')
  # Apply to fill only; leave geom alpha=NA so edges retain their own alpha.
  scales::alpha(colour,alpha)
}
bf_check_mark_layers <- function(plot,contracts) {
  if(!is.list(contracts)||!length(contracts)) stop('mark contracts must be a non-empty list')
  built <- ggplot2::ggplot_build(plot)
  unsupported <- c('GeomSmooth','GeomPointrange','GeomCrossbar','GeomPolygon','GeomSf','GeomHex')
  for(layer in plot$layers) if(any(vapply(unsupported,function(type) inherits(layer$geom,type),logical(1))))
    stop('unsupported compound mark geometry; split point/line/band layers or use a specialist renderer audit')
  indexes <- vapply(contracts,function(x) {
    allowed <- c('layer','role','fill_alpha','edge_alpha','alpha','override_reason')
    if(is.list(x)&&length(setdiff(names(x),allowed))) stop('unknown mark field')
    if(!is.list(x)||!is.numeric(x$layer)||length(x$layer)!=1||!is.finite(x$layer)||
       x$layer<1||x$layer!=as.integer(x$layer)||x$layer>length(plot$layers))
      stop('invalid mark layer index')
    as.integer(x$layer)
  },integer(1))
  if(anyDuplicated(indexes)) stop('duplicate mark layer index')
  mark_geoms <- c('GeomPoint','GeomLine','GeomPath','GeomSegment','GeomCurve','GeomRibbon','GeomViolin','GeomBoxplot','GeomDensity','GeomBar','GeomCol')
  eligible <- which(vapply(plot$layers,function(layer)
    any(vapply(mark_geoms,function(type) inherits(layer$geom,type),logical(1))),logical(1)))
  if(length(setdiff(eligible,indexes))) stop('mark contract must cover all point, line and fill data layers')
  opacity <- function(colour,alpha) {
    result <- ifelse(is.na(colour),0,as.numeric(grDevices::col2rgb(colour,alpha=TRUE)[4,])/255)
    # ggplot2 replaces color alpha when layer alpha is explicit; NA preserves it.
    if(length(alpha)) result[!is.na(alpha)] <- alpha[!is.na(alpha)]
    result[is.na(colour)] <- 0
    result
  }
  for(i in seq_along(contracts)) {
    entry <- contracts[[i]]; role <- entry$role; bf_mark_style(role)
    geom <- plot$layers[[indexes[i]]]$geom; d <- built$data[[indexes[i]]]
    point_roles <- c('replicate-point','hollow-point','dense-point','continuous-bubble')
    geometry_ok <- if(role %in% point_roles) inherits(geom,'GeomPoint') else
      if(role %in% c('individual-line','summary-line')) inherits(geom,'GeomLine')||inherits(geom,'GeomPath')||inherits(geom,'GeomSegment')||inherits(geom,'GeomCurve') else
      if(role=='uncertainty-band') inherits(geom,'GeomRibbon') else
      if(role=='bar-fill') inherits(geom,'GeomBar')||inherits(geom,'GeomCol') else
      inherits(geom,'GeomViolin')||inherits(geom,'GeomBoxplot')||inherits(geom,'GeomDensity')
    if(!geometry_ok) stop(paste('mark role geometry mismatch:',role))
    if(inherits(geom,'GeomBoxplot')) {
      params <- plot$layers[[indexes[i]]]$geom_params
      for(part in c('box_gp','median_gp','whisker_gp','staple_gp')) {
        gp <- params[[part]]
        if(!is.null(gp$colour)||!is.null(gp$alpha)||(!is.null(gp$linewidth)&&any(gp$linewidth<=0)))
          stop('boxplot sub-mark overrides require a specialist grob audit')
      }
    }
    if(!nrow(d)) next
    override <- is.character(entry$override_reason)&&length(entry$override_reason)==1&&
      !is.na(entry$override_reason)&&nzchar(trimws(entry$override_reason))
    if(any(!is.na(d$alpha)&(!is.finite(d$alpha)|d$alpha<0|d$alpha>1))) stop('invalid rendered alpha')
    fill <- if('fill' %in% names(d)) opacity(d$fill,d$alpha) else rep(0,nrow(d))
    edge <- if('colour' %in% names(d)) opacity(d$colour,d$alpha) else rep(0,nrow(d))
    visible <- if(role %in% point_roles) ifelse(d$shape %in% 21:25,pmax(fill,edge),edge) else
      if(role %in% c('individual-line','summary-line')) edge else pmax(fill,edge)
    if(any(visible<=0)) stop('invisible data marks cannot be authorized by an aesthetic override')
    for(key in c('fill_alpha','edge_alpha','alpha')) if(!is.null(entry[[key]])) {
      expected <- entry[[key]]
      if(!is.numeric(expected)||length(expected)!=1||!is.finite(expected)||expected<0||expected>1)
        stop('declared mark alpha must be finite and in [0,1]')
      observed <- if(key=='fill_alpha') fill else if(key=='edge_alpha') edge else d$alpha
      if(!length(observed)||anyNA(observed)||any(abs(observed-expected)>.004))
        stop(paste('rendered mark alpha differs from contract:',key))
    }
    fail <- function(message) if(!override) stop(paste0(role,': ',message),call.=FALSE)
    if(role %in% c('replicate-point','hollow-point','continuous-bubble')) {
      if(any(!d$shape %in% 21:25)) fail('use a fillable outlined point')
      if(any(edge<.9)) fail('edge opacity must remain >=0.9')
      if(any(d$stroke<.15|d$stroke>.35)) fail('thin outline stroke must be 0.15..0.35')
    }
    if(role=='replicate-point'&&any(fill<.55|fill>.85)) fail('fill opacity must be 0.55..0.85')
    if(role=='hollow-point'&&any(fill>.004)) fail('hollow fill must remain absent')
    if(role=='dense-point') {
      point_alpha <- ifelse(d$shape %in% 21:25,fill,edge)
      if(any(point_alpha<.12|point_alpha>.55)) fail('point opacity must be 0.12..0.55')
      if(any(d$shape %in% 21:25 & d$stroke>0)) fail('dense points need no outline or a documented exception')
    }
    if(role=='continuous-bubble'&&any(abs(fill-1)>.004))
      stop('continuous fill opacity must remain 1; a boolean declaration cannot certify the actual colorbar',call.=FALSE)
    if(role=='individual-line'&&any(edge<.15|edge>.45)) fail('line opacity must be 0.15..0.45')
    if(role=='summary-line'&&any(edge<.9)) fail('line opacity must remain >=0.9')
    if(role=='uncertainty-band'&&any(fill<.10|fill>.25)) fail('band opacity must be 0.10..0.25')
    if(role=='distribution-fill'&&any(fill<.20|fill>.50)) fail('fill opacity must be 0.20..0.50')
    if(role=='bar-fill'&&any(fill<.65|fill>.90)) fail('fill opacity must be 0.65..0.90')
    if(role %in% c('distribution-fill','bar-fill')&&any(edge<.9)) fail('edge opacity must remain >=0.9')
  }
  TRUE
}
bf_square_body <- function(nrow,ncol,cell_mm,row_gaps_mm=0,column_gaps_mm=0) {
  stopifnot(nrow>0,ncol>0,cell_mm>0,all(row_gaps_mm>=0),all(column_gaps_mm>=0))
  # Supply one gap for each actual boundary, not a single gap for all boundaries.
  list(width_mm=ncol*cell_mm+sum(column_gaps_mm),height_mm=nrow*cell_mm+sum(row_gaps_mm))
}
bf_assert_cell_metrics <- function(metrics,cell_mode='square',tolerance=.01) {
  if(!cell_mode %in% c('square','dense-overview')) stop('unknown heatmap cell geometry mode')
  if(!is.numeric(tolerance)||length(tolerance)!=1||!is.finite(tolerance)||tolerance<=0||tolerance>.01)
    stop('square cell tolerance must be positive and <=0.01')
  if(!length(metrics)) stop('heatmap needs actual square/dense cell measurements')
  for(x in metrics) {
    sizes<-unlist(x[c('body_width_mm','body_height_mm','cell_width_mm','cell_height_mm')])
    if(length(sizes)!=4||any(!is.finite(sizes)|sizes<=0)) stop('invalid physical heatmap cell sizes')
    if(cell_mode=='dense-overview') {
      if(max(x$matrix_rows,x$matrix_columns)<=200)
        stop('small displayed heatmap requires square cells; dense-overview cannot exempt it')
    } else if(abs(x$cell_width_mm/x$cell_height_mm-1)>tolerance+1e-9)
      stop(sprintf('heatmap cells are not physically square: %.5f x %.5f mm in %s',
        x$cell_width_mm,x$cell_height_mm,x$panel_id))
  }
  invisible(TRUE)
}
bf_ggplot_cell_plan <- function(plot,built,heatmap_required=FALSE,annotation_layers=list()) {
  types<-c('GeomTile','GeomRaster',if(heatmap_required)'GeomRect')
  indexes<-which(vapply(plot$layers,function(l)any(vapply(types,function(z)inherits(l$geom,z),logical(1))),logical(1)))
  if(!length(indexes)) {
    if(heatmap_required) stop('heatmap square-cell audit needs a supported tile/raster/rect layer or native adapter')
    return(list())
  }
  if(!isTRUE(built$layout$coord$is_linear())) stop('square-cell heatmap audit requires rectangular coordinates; use a specialist geometry contract')
  annotation_ids<-vapply(annotation_layers,function(x) {
    if(!is.list(x)||!identical(x$role,'categorical-strip')||!is.numeric(x$layer)||
       length(x$layer)!=1||!is.finite(x$layer)||x$layer!=as.integer(x$layer)||!x$layer %in% indexes)
      stop('annotation tile exemption requires an explicit categorical-strip layer')
    as.integer(x$layer)
  },integer(1))
  if(anyDuplicated(annotation_ids)||!length(setdiff(indexes,annotation_ids)))
    stop('annotation strip declarations cannot remove the heatmap matrix')
  plan<-list()
  for(i in indexes) {
    all_data<-built$data[[i]]
    if(!nrow(all_data)) next
    center<-function(d,axis) if(axis %in% names(d)) d[[axis]] else (d[[paste0(axis,'min')]]+d[[paste0(axis,'max')]])/2
    for(panel in unique(all_data$PANEL)) {
      d<-all_data[all_data$PANEL==panel,,drop=FALSE]
      j<-match(as.character(panel),as.character(built$layout$layout$PANEL))
      z<-built$layout$coord$transform(d,built$layout$panel_params[[j]])
      if(!all(c('xmin','xmax','ymin','ymax') %in% names(z))) stop('square-cell audit lacks transformed cell bounds')
      if(!i %in% annotation_ids && any(z$xmin< -1e-7|z$xmax>1+1e-7|z$ymin< -1e-7|z$ymax>1+1e-7,na.rm=TRUE))
        stop('clipped heatmap cells cannot establish displayed counts; subset data explicitly and redesign the matrix')
      layout<-built$layout$layout[j,,drop=FALSE]
      # Facet gtable names encode column then row, not the panel sequence.
      name<-if(inherits(plot$facet,'FacetNull'))'panel' else paste0('panel-',layout$COL,'-',layout$ROW)
      flip<-inherits(built$layout$coord,'CoordFlip')
      plan[[length(plan)+1L]]<-list(panel_name=name,panel_id=paste0('layer-',i,'-panel-',panel),
        annotation=i %in% annotation_ids,
        rows=length(unique(center(d,if(flip)'x' else 'y'))),
        columns=length(unique(center(d,if(flip)'y' else 'x'))),
        matrix_rows=length(unique(center(d,if(flip)'x' else 'y'))),
        matrix_columns=length(unique(center(d,if(flip)'y' else 'x'))),
        widths=abs(z$xmax-z$xmin),heights=abs(z$ymax-z$ymin))
    }
  }
  plan
}
bf_measure_ggplot_cells <- function(plan,grob,cell_mode='square',tolerance=.01) {
  if(!length(plan)) return(list())
  grid::grid.force()
  result<-lapply(plan,function(x) {
    slot<-which(grob$layout$name==x$panel_name)
    if(length(slot)!=1) stop('square-cell audit cannot locate the final panel viewport')
    s<-grob$layout[slot,,drop=FALSE]
    vp<-paste0(s$name,'.',s$t,'-',s$l,'-',s$b,'-',s$r)
    grid::seekViewport(vp)
    w<-grid::convertWidth(grid::unit(1,'npc'),'mm',valueOnly=TRUE)
    h<-grid::convertHeight(grid::unit(1,'npc'),'mm',valueOnly=TRUE)
    grid::upViewport(0)
    cw<-x$widths*w; ch<-x$heights*h
    if(!length(cw)||length(cw)!=length(ch)||any(!is.finite(c(cw,ch)))||any(c(cw,ch)<=0))
      stop('invalid physical square-cell bounds')
    if(isTRUE(x$annotation)) {
      if(!x$rows %in% 1L&&!x$columns %in% 1L) stop('annotation exemption cannot cover a two-dimensional matrix')
      thickness<-if(x$rows==1L)max(ch) else max(cw)
      if(thickness>3) stop('categorical annotation strip exceeds 3 mm; cannot bypass square matrix cells')
      return(NULL)
    }
    if(cell_mode=='square'&&any(abs(cw/ch-1)>tolerance+1e-9))
      stop(sprintf('heatmap cells are not physically square in %s (first %.5f x %.5f mm)',x$panel_id,cw[1],ch[1]))
    # Uniform cells within a matrix slice; expansions and outer plot margins
    # never enter cell measurements. Native split gaps are handled per slice.
    if(any(abs(cw/cw[1]-1)>1e-6)||any(abs(ch/ch[1]-1)>1e-6))
      stop('nonuniform heatmap cell geometry needs a specialist adapter')
    list(panel_id=x$panel_id,matrix_id=x$panel_id,rows=x$rows,columns=x$columns,
      matrix_rows=x$matrix_rows,matrix_columns=x$matrix_columns,
      body_width_mm=cw[1]*x$columns,body_height_mm=ch[1]*x$rows,
      cell_width_mm=cw[1],cell_height_mm=ch[1],measurement_method='final_body_viewports_mm')
  })
  result<-Filter(Negate(is.null),result)
  bf_assert_cell_metrics(result,cell_mode,tolerance)
  result
}
bf_complexheatmap_cell_metrics <- function(drawn,heatmap_name,cell_mode='square',tolerance=.01) {
  if(grDevices::dev.cur()==1) stop('heatmap cell measurement requires the actual open final export device')
  # row_order()/column_order() are read from the drawn object, never raw data.
  ro<-ComplexHeatmap::row_order(drawn,name=heatmap_name)
  co<-ComplexHeatmap::column_order(drawn,name=heatmap_name)
  if(!is.list(ro)) ro<-list(ro)
  if(!is.list(co)) co<-list(co)
  result<-list()
  for(i in seq_along(ro)) for(j in seq_along(co)) {
    box<-new.env(parent=emptyenv())
    ComplexHeatmap::decorate_heatmap_body(heatmap_name,{
      box$w<-grid::convertWidth(grid::unit(1,'npc'),'mm',valueOnly=TRUE)
      box$h<-grid::convertHeight(grid::unit(1,'npc'),'mm',valueOnly=TRUE)
    },row_slice=i,column_slice=j,envir=environment())
    nr<-length(ro[[i]]); nc<-length(co[[j]])
    result[[length(result)+1L]]<-list(panel_id=paste0(heatmap_name,'-',i,'-',j),matrix_id=heatmap_name,rows=nr,columns=nc,
      matrix_rows=sum(lengths(ro)),matrix_columns=sum(lengths(co)),
      body_width_mm=box$w,body_height_mm=box$h,cell_width_mm=box$w/nc,cell_height_mm=box$h/nr,
      measurement_method='final_body_viewports_mm')
  }
  bf_assert_cell_metrics(result,cell_mode,tolerance)
  result
}
bf_check_boxes <- function(boxes,width_mm,height_mm,allowed_pairs=character()) {
  stopifnot(all(c('id','x','y','w','h') %in% names(boxes)),!anyDuplicated(boxes$id))
  if (any(!is.finite(as.matrix(boxes[c('x','y','w','h')])))) stop('nonfinite layout')
  if (any(boxes$x<0|boxes$y<0|boxes$w<=0|boxes$h<=0|boxes$x+boxes$w>width_mm|boxes$y+boxes$h>height_mm)) stop('layout outside canvas')
  if(nrow(boxes)>1) for(i in seq_len(nrow(boxes)-1)) for(j in (i+1):nrow(boxes)) {
    a<-boxes[i,]; b<-boxes[j,]; key<-paste(sort(c(a$id,b$id)),collapse=':')
    if(min(a$x+a$w,b$x+b$w)>max(a$x,b$x) && min(a$y+a$h,b$y+b$h)>max(a$y,b$y) && !key %in% allowed_pairs) stop(paste('layout overlap',key))
  }
  TRUE
}
bf_assert_scientific_text <- function(text,location='figure text') {
  # This semantic guard is independent of the caller's text allowlist. Keep it
  # narrow: AI can be a gene/group ID, and synthetic/simulation can be study data.
  if(!length(text)) return(invisible(TRUE))
  if(!requireNamespace('stringi',quietly=TRUE)) stop('scientific text normalization requires stringi')
  original<-as.character(text)
  if(anyNA(original)) stop('non-scientific figure text: unresolved NA label')
  normalized<-stringi::stri_trans_nfkc(original)
  normalized<-gsub('[\u200B\u200C\u200D\uFEFF]','',normalized,perl=TRUE)
  normalized<-trimws(stringi::stri_replace_all_regex(normalized,'\\s+',' '))
  patterns<-c(
    '\\bn[[:space:]]*=[[:space:]]*[0-9]+\\b[^;\\n]{0,60}\\bper[[:space:]]+(?:group|condition|treatment)\\b',
    '\\bn[[:space:]]*=[[:space:]]*[0-9]+\\b[[:space:]]*[;,].*\\b(?:day|time|infection|treatment|replicates?)\\b',
    '^[[:space:]]*(?:notes?|footnotes?|caption|footer|备注|注释说明|图注|脚注)[[:space:]]*[:：]',
    '\\b(?:AI|ChatGPT|Codex)[[:space:]]+(?:insights?|notes?|remarks?|comments?)\\b',
    '\\b(?:generated|created|rendered|prepared)[[:space:]]+by[[:space:]]+(?:ChatGPT|OpenAI|Codex|(?:an?[[:space:]]+)?(?:AI|artificial[[:space:]]+intelligence))\\b',
    '\\b(?:generated[[:space:]]+(?:figure|plot|chart)|(?:AI|ChatGPT|Codex)[[:space:]]*[-–—]?[[:space:]]*generated[[:space:]]+(?:figure|plot|chart))\\b',
    '\\bCP[0-4][[:space:]]*[_:=–—-]?[[:space:]]*(?:PASS|FAIL|PENDING|BLOCKED|NOT[_[:space:]-]+VERIFIED)\\b',
    '\\bNOT[_[:space:]-]+VERIFIED\\b',
    '\\b(?:for[[:space:]]+(?:illustration|demonstration)[[:space:]]+only|descriptive[[:space:]]+only)\\b',
    '(?:AI|ChatGPT|Codex|人工智能)[[:space:]]*(?:的[[:space:]]*)?(?:备注|注释|点评|说明|提示|评语|见解)',
    '(?:自动|AI|人工智能)[[:space:]]*生成(?:的)?[[:space:]]*(?:科研)?[[:space:]]*(?:图表|图形|绘图|图(?!像))',
    '(?:科研|研究|生物学)?结论[[:space:]]*未验证',
    '(?:仅|只)[[:space:]]*(?:作|做|供|用于|用作)[[:space:]]*(?:演示|示意|说明)',
    '配对[[:space:]]*(?:尚)?未(?:核(?:验|实)?|验证|确认)')
  rejected<-rep(FALSE,length(normalized))
  for(pattern in patterns) rejected<-rejected|grepl(pattern,normalized,perl=TRUE,ignore.case=TRUE)
  criteria <- gregexpr('\\b(?:FDR|padj|VIP|(?:log2)?FC|fold[ -]?change)[[:space:]]*(?:<=|>=|<|>|=|≤|≥)',
    normalized,perl=TRUE,ignore.case=TRUE)
  rejected <- rejected|vapply(criteria,function(x)sum(x>0)>=2,logical(1))
  if(any(rejected)) stop(paste0('non-scientific figure text or prohibited footer in ',location,': ',
    paste(unique(original[rejected]),collapse=' | ')),call.=FALSE)
  invisible(TRUE)
}
bf_assert_no_canvas_caption <- function(plot) {
  has_text <- function(x) !is.null(x)&&length(x)>0&&!inherits(x,'waiver')&&
    any(is.na(as.character(x))|nzchar(trimws(as.character(x))))
  if(has_text(plot$labels$caption)) stop('canvas caption/footer is forbidden; place the figure legend outside the exported figure')
  if(inherits(plot,'patchwork')) {
    if(has_text(plot$patches$annotation$caption)) stop('canvas caption/footer is forbidden, including patchwork plot_annotation')
    for(child in plot$patches$plots) bf_assert_no_canvas_caption(child)
  }
  invisible(TRUE)
}
bf_assert_no_footer_grob <- function(grob) {
  has_text <- function(x) {
    if(inherits(x,'text')&&length(x$label)&&any(nzchar(as.character(x$label)))) return(TRUE)
    any(vapply(c(x$grobs,as.list(x$children)),has_text,logical(1)))
  }
  footer_name <- function(x) length(x)&&!is.na(x)&&grepl('(^|[-_.])(caption|footer|footnote)([-_.]|$)',x,ignore.case=TRUE)
  visit <- function(x) {
    if(footer_name(x$name)&&has_text(x)) stop('canvas caption/footer grob is forbidden')
    if(inherits(x,'gtable')) for(i in seq_along(x$grobs)) {
      if(footer_name(x$layout$name[i])&&has_text(x$grobs[[i]])) stop('canvas caption/footer layout slot is forbidden')
    }
    if(length(x$grobs)) for(child in x$grobs) visit(child)
    if(length(x$children)) for(child in x$children) visit(child)
  }
  visit(grob)
  invisible(TRUE)
}
bf_assert_scientific_grob_text <- function(grob) {
  bf_assert_no_footer_grob(grob)
  visit<-function(x) {
    if(inherits(x,'text') && length(x$label)) {
      if(is.expression(x$label)) stop('math expression requires separate documented glyph audit')
      bf_assert_scientific_text(x$label,'actual grob text')
    }
    if(length(x$grobs)) for(child in x$grobs) visit(child)
    if(length(x$children)) for(child in x$children) visit(child)
  }
  visit(grob)
  invisible(TRUE)
}
# Advisory only: shared axes, exact replays and specialist panels need visual review.
bf_readout_issues <- function(built, g) {
  issues <- character()
  labels <- unlist(lapply(built$data,function(d) as.character(d$label)),use.names=FALSE)
  numeric_label <- grepl('^[[:space:]]*[+−-]?[0-9][0-9.,eE+−-]*%?[[:space:]]*$',labels)
  if(sum(numeric_label)>=4L)
    issues <- c(issues,'Repeated numeric labels: encode values with marks and move exact values to the data table')
  geoms <- vapply(built$plot$layers,function(layer) class(layer$geom)[1],character(1))
  if(inherits(built$layout$coord,'CoordCartesian') &&
     any(geoms %in% c('GeomPoint','GeomCol','GeomBar','GeomBoxplot','GeomViolin','GeomLine','GeomPath','GeomArea','GeomHistogram','GeomDensity','GeomPointrange')) &&
     !any(geoms %in% c('GeomTile','GeomRaster'))) {
    for (axis in c('x','y')) {
      sides <- if(axis=='x') '^axis-[bt]' else '^axis-[lr]'
      parts <- g$grobs[grepl(sides,g$layout$name)]
      has_axis <- function(part) {
        if(!inherits(part,'absoluteGrob')) return(FALSE)
        marks <- part$children$axis$grobs
        any(vapply(part$children,inherits,logical(1),'polyline')) &&
          any(vapply(marks,inherits,logical(1),'polyline')) &&
          any(vapply(marks,inherits,logical(1),'titleGrob'))
      }
      if(!any(vapply(parts,has_axis,logical(1))))
        issues <- c(issues,paste('Check',axis,'axis line, ticks and labels or confirm a shared/specialist axis'))
    }
  }
  issues
}

bf_prepare <- function(plot,font,allowed_text,allow_headings=FALSE,width_mm=90,height_mm=75,dpi=300,
                       heatmap_required=FALSE,cell_mode='square',cell_tolerance=.01,annotation_layers=list()) {
  bf_assert_scientific_text(allowed_text,'allowed_text')
  bf_assert_no_canvas_caption(plot)
  if(inherits(plot,'patchwork')) stop('patchwork requires composed-grob preflight; the ggplot-only renderer cannot certify a partial assembly')
  measurement_file <- tempfile(fileext='.png')
  ragg::agg_png(measurement_file,width=width_mm,height=height_mm,units='mm',res=dpi,background='white')
  on.exit({grDevices::dev.off(); unlink(measurement_file)},add=TRUE)
  # Inspect the assembled object; theme(text=...) alone does not police geom_text.
  if(!allow_headings && any(vapply(c('title','subtitle','tag'),function(k)
      !is.null(plot$labels[[k]]) && length(plot$labels[[k]])>0,logical(1)))) stop('unrequested title/subtitle/tag')
  built<-withCallingHandlers(ggplot2::ggplot_build(plot),warning=function(w) stop(conditionMessage(w),call.=FALSE))
  cell_plan<-bf_ggplot_cell_plan(plot,built,heatmap_required,annotation_layers)
  for(d in built$data) if('label' %in% names(d) && nrow(d)>0) {
    if(!'family' %in% names(d) || any(is.na(d$family)|d$family!=font$family)) stop('text layer font must be explicit')
  }
  g<-withCallingHandlers(ggplot2::ggplot_gtable(built),warning=function(w) stop(conditionMessage(w),call.=FALSE))
  bf_assert_no_footer_grob(g)
  for(issue in bf_readout_issues(built,g)) warning(issue,call.=FALSE)
  labels<-character(); families<-character(); sizes<-numeric()
  guides<-list(legend_text=numeric(),legend_title=numeric(),title_bold=FALSE)
  visit<-function(x,inherited=grid::gpar(),guide_role=NULL) {
    gp<-inherited
    for(k in names(x$gp)) gp[[k]]<-x$gp[[k]]
    if(inherits(x,'text') && length(x$label)) {
      if(is.expression(x$label)) stop('math expression requires separate documented glyph audit')
      bf_assert_scientific_text(x$label,'actual grob text')
      labels<<-c(labels,as.character(x$label))
      if(is.null(gp$fontfamily)||any(gp$fontfamily!=font$family)) stop('grob font mismatch or unresolved inheritance')
      families<<-c(families,gp$fontfamily); sizes<<-c(sizes,gp$fontsize)
      if(!is.null(guide_role) && any(nzchar(as.character(x$label)))) {
        guides[[guide_role]]<<-c(guides[[guide_role]],gp$fontsize)
        if(guide_role=='legend_title' && any(gp$font %in% c(2,4))) guides$title_bold<<-TRUE
      }
    }
    for(i in seq_along(x$grobs)) {
      role<-guide_role
      if(inherits(x,'gtable')) {
        slot<-x$layout$name[i]
        if(startsWith(slot,'guide-box')) role<-'legend_text'
        if(!is.null(role) && slot=='title') role<-'legend_title'
      }
      visit(x$grobs[[i]],gp,role)
    }
    if(length(x$children)) for(child in x$children) visit(child,gp,guide_role)
  }
  # Repelled text is created by grid's makeContent when the device resolves
  # the panel viewport. Inspect the resulting text children at the export size.
  uses_repel <- any(vapply(plot$layers, function(layer)
    inherits(layer$geom, c('GeomTextRepel', 'GeomLabelRepel')), logical(1)))
  if (uses_repel) {
    g <- grid::grid.force(g)
  }
  visit(g)
  unexpected<-setdiff(labels[nzchar(labels)],allowed_text)
  if(length(unexpected)) stop(paste('unapproved figure text:',paste(unexpected,collapse=' | ')))
  chars<-unique(unlist(strsplit(paste(labels,collapse=''),'',fixed=TRUE)))
  chars<-setdiff(chars,c('\n','\t','\r'))
  if(length(chars) && any(systemfonts::glyph_info(chars,path=font$path,index=font$index)$index==0)) stop('missing glyph in selected font')
  cells<-list()
  if(length(cell_plan)) {
    withCallingHandlers(grid::grid.draw(g),warning=function(w)stop(conditionMessage(w),call.=FALSE))
    cells<-bf_measure_ggplot_cells(cell_plan,g,cell_mode,cell_tolerance)
  }
  list(grob=g,text=unique(labels),font=font,sizes_pt=unique(sizes),guides=guides,
    cell_plan=cell_plan,cell_mode=cell_mode,cell_tolerance=cell_tolerance,heatmap_cells=cells,
    device=list(width_mm=width_mm,height_mm=height_mm,dpi=dpi))
}
bf_check_legend_type <- function(guides,design,scale=1) {
  roles<-design$font_contract$size_roles_pt
  if(is.null(roles$legend_title)) return(invisible(TRUE))
  for(role in c('legend_text','legend_title')) {
    sizes<-guides[[role]]*scale
    if(any(sizes>roles[[role]]+.01 | sizes<design$font_contract$minimum_final_text_pt-.01))
      stop(paste(role,'outside the approved final-size range'))
  }
  if(guides$title_bold && is.null(design$legend$typography_basis) && is.null(design$source_typography_contract))
    stop('use a regular legend title or document legend.typography_basis')
  invisible(TRUE)
}
bf_export_png <- function(prepared,path,width_mm,height_mm,dpi=300,min_panel_mm=c(20,20)) {
  bf_assert_scientific_text(prepared$text,'prepared text')
  bf_assert_scientific_grob_text(prepared$grob)
  if(!identical(prepared$device,list(width_mm=width_mm,height_mm=height_mm,dpi=dpi))) stop('device changed after preflight; prepare again')
  completed <- FALSE
  ragg::agg_png(path,width=width_mm,height=height_mm,units='mm',res=dpi,background='white')
  on.exit({grDevices::dev.off(); if(!completed) unlink(path)},add=TRUE)
  g<-prepared$grob
  # Gtable null units are the available panel space; absolute units include real text/guide widths.
  used_w<-grid::convertWidth(sum(g$widths),'mm',valueOnly=TRUE)
  used_h<-grid::convertHeight(sum(g$heights),'mm',valueOnly=TRUE)
  if(width_mm-used_w<min_panel_mm[1] || height_mm-used_h<min_panel_mm[2]) stop('layout leaves insufficient panel space; reflow legend/labels or resize')
  withCallingHandlers(grid::grid.draw(g),warning=function(w) stop(conditionMessage(w),call.=FALSE))
  cells<-bf_measure_ggplot_cells(prepared$cell_plan,g,prepared$cell_mode,prepared$cell_tolerance)
  completed <- TRUE
  invisible(list(text=prepared$text,font=prepared$font,sizes_pt=prepared$sizes_pt,
      heatmap_cells=cells,width_mm=width_mm,height_mm=height_mm,remaining_panel_mm=c(width_mm-used_w,height_mm-used_h)))
}
bf_label_angle <- function(labels,font,size_pt,pitch_mm,gap_mm=.5) {
  widths<-systemfonts::string_width(labels,path=font$path,index=font$index,size=size_pt,res=72)*25.4/72
  if(max(widths)+gap_mm<=pitch_mm) 0 else 90
}
bf_ghostscript_command <- function() {
  # R_GSCMD is one executable path/name, never a shell command with arguments.
  configured<-trimws(Sys.getenv('R_GSCMD',unset=''))
  if(nchar(configured)>=2 && substr(configured,1,1)%in%c('"',"'") &&
     substr(configured,nchar(configured),nchar(configured))==substr(configured,1,1))
    configured<-substr(configured,2,nchar(configured)-1)
  resolve<-function(value) {
    candidate<-if(file.exists(value))value else unname(Sys.which(value))[1]
    if(!length(candidate)||is.na(candidate)||!nzchar(candidate)||!file.exists(candidate)||dir.exists(candidate))return(NULL)
    normalizePath(candidate,winslash='/',mustWork=TRUE)
  }
  if(nzchar(configured)) {
    command<-resolve(configured)
    if(is.null(command))stop('NEEDS_PDF_DEVICE: R_GSCMD must identify an existing Ghostscript executable; no fallback is allowed')
    return(command)
  }
  for(name in c('gs','gswin64c','gswin32c')) {
    command<-resolve(name)
    if(!is.null(command))return(command)
  }
  stop('NEEDS_PDF_DEVICE: install Ghostscript (gs/gswin64c/gswin32c) or set R_GSCMD to its executable')
}

.bf_pdf_font_faces <- function(font) {
  if(!is.list(font)||!font$family%in%c('Arial','Helvetica')||!is.character(font$path)||
     length(font$path)!=1||!file.exists(font$path))stop('NEEDS_PDF_FONT: resolved Arial/Helvetica font required')
  matched<-systemfonts::match_fonts(rep(font$family,4),italic=c(FALSE,FALSE,TRUE,TRUE),
    weight=c('normal','bold','normal','bold'))
  info<-systemfonts::font_info(path=matched$path,index=matched$index)
  if(nrow(info)!=4||any(info$family!=font$family)||any(!file.exists(matched$path))||
     normalizePath(font$path)!=normalizePath(matched$path[1])||font$index!=matched$index[1])
    stop('NEEDS_PDF_FONT: font file/faces differ from the exact resolved family; substitution is forbidden')
  names<-if(font$family=='Arial')c('ArialMT','ArialMT-Bold','ArialMT-Italic','ArialMT-BoldItalic') else
    c('Helvetica','Helvetica-Bold','Helvetica-Oblique','Helvetica-BoldOblique')
  afm_dir<-file.path(R.home('library'),'grDevices','afm')
  afm<-vapply(c(names,'Symbol'),function(name) {
    files<-file.path(afm_dir,paste0(name,c('.afm','.afm.gz')))
    found<-files[file.exists(files)]
    if(!length(found))stop(paste('NEEDS_PDF_FONT: exact AFM metrics missing for',name))
    found[1]
  },character(1))
  for(i in seq_len(4)) {
    connection<-if(endsWith(afm[i],'.gz'))gzfile(afm[i],open='rt',encoding='latin1') else file(afm[i],open='rt',encoding='latin1')
    header<-tryCatch(readLines(connection,n=32,warn=FALSE),finally=close(connection))
    ps<-sub('^FontName[[:space:]]+','',header[grepl('^FontName[[:space:]]+',header)])
    if(length(ps)!=1||ps!=info$name[i]||!grepl('^[A-Za-z0-9_.-]+$',ps))
      stop('NEEDS_PDF_FONT: AFM PostScript face differs from the actual installed font; substitution is forbidden')
  }
  metrics<-grDevices::Type1Font(family=info$name[1],metrics=unname(afm),encoding='default')
  registered<-grDevices::pdfFonts()[[font$family]]
  same_metrics<-!is.null(registered)&&identical(registered$family,metrics$family)&&
    identical(sub('[.]gz$','',basename(registered$metrics)),sub('[.]gz$','',basename(metrics$metrics)))
  # R retains fonts after a device closes and forbids replacing one already
  # used. Reuse only the exact validated AFM set; never overwrite a substitute.
  if(!same_metrics)do.call(grDevices::pdfFonts,setNames(list(metrics),font$family))
  lapply(seq_len(4),function(i)list(style=c('regular','bold','italic','bold-italic')[i],family=font$family,
    postscript_name=info$name[i],path=normalizePath(matched$path[i],winslash='/',mustWork=TRUE),index=matched$index[i],
    sha256=digest::digest(file=matched$path[i],algo='sha256'),afm_path=normalizePath(afm[i],winslash='/',mustWork=TRUE),
    afm_sha256=digest::digest(file=afm[i],algo='sha256')))
}

bf_complexheatmap_font <- function(font) {
  # Register exact AFMs even when a host has not pre-registered ArialMT.
  # This also covers ComplexHeatmap's temporary pdf(NULL) measurement devices.
  .bf_pdf_font_faces(font)
  invisible(font)
}

bf_pdf_open <- function(path,width_mm,height_mm,font,bg='#FFFFFF') {
  if(!is.numeric(width_mm)||length(width_mm)!=1||!is.finite(width_mm)||width_mm<=0||
     !is.numeric(height_mm)||length(height_mm)!=1||!is.finite(height_mm)||height_mm<=0)
    stop('PDF width_mm and height_mm must be positive finite millimetres')
  if(!is.character(bg)||length(bg)!=1||!toupper(bg)%in%c('WHITE','#FFFFFF'))stop('PDF background must be opaque white')
  if(!is.null(path)&&(!is.character(path)||length(path)!=1||!nzchar(path)))stop('PDF path must be one filename or NULL for measurement')
  faces<-.bf_pdf_font_faces(font)
  if(!is.null(path))bf_ghostscript_command()
  grDevices::pdf(file=path,width=width_mm/25.4,height=height_mm/25.4,family=font$family,
    bg='#FFFFFF',useDingbats=FALSE,paper='special',compress=TRUE)
  invisible(list(device=grDevices::dev.cur(),font_faces=faces,width_mm=width_mm,height_mm=height_mm))
}

.bf_gs_run <- function(command,args) {
  output<-suppressWarnings(system2(command,args=shQuote(args),stdout=TRUE,stderr=TRUE))
  status<-attr(output,'status');if(is.null(status))status<-0L
  if(status!=0L)stop(paste('NEEDS_PDF_DEVICE: Ghostscript failed; close the PDF device and verify R_GSCMD/version:',paste(output,collapse='\n')))
  if(any(grepl("substitut|can't find|cannot find|not found|cannot load|can't load|invalidfont|unknown font|failed to load",output,ignore.case=TRUE)))
    stop(paste('NEEDS_PDF_FONT: Ghostscript reported font/resource substitution:',paste(output,collapse='\n')))
  output
}

.bf_pdf_info <- function(path,command) {
  # Query the actual PDF interpreter, including embedding flags, rather than
  # assuming requested device settings survived export. Unsupported GS fails.
  query<-paste('/BFCtx << >> .PDFInit def BFFile (r) file BFCtx .PDFStream',
    'BFCtx .PDFInfo (BF_PAGES=) print /NumPages get =',
    'BFCtx 0 .PDFPageInfoExt dup /MediaBox get (BF_BOX=) print ==',
    'dup /Fonts known { /Fonts get { (BF_FONT=) print dup /BaseFont get',
    '256 string cvs print (|) print /Embedded get == } forall } { pop } ifelse',
    'BFCtx .PDFClose quit')
  output<-.bf_gs_run(command,c('-q','-dNODISPLAY','-dNOSAFER',paste0('-sBFFile=',path),'-c',query))
  pages<-output[startsWith(output,'BF_PAGES=')];box<-output[startsWith(output,'BF_BOX=')]
  if(length(pages)!=1||length(box)!=1)stop('NEEDS_PDF_DEVICE: Ghostscript cannot audit actual PDF pages and font resources')
  pages<-suppressWarnings(as.integer(sub('BF_PAGES=','',pages,fixed=TRUE)))
  values<-strsplit(chartr('[]','  ',sub('BF_BOX=','',box,fixed=TRUE)), '[[:space:]]+')[[1]]
  values<-suppressWarnings(as.numeric(values[nzchar(values)]))
  if(length(values)!=4||any(!is.finite(values))||length(pages)!=1||is.na(pages))stop('invalid actual PDF page metrics')
  fonts<-lapply(output[startsWith(output,'BF_FONT=')],function(line) {
    fields<-strsplit(sub('BF_FONT=','',line,fixed=TRUE),'|',fixed=TRUE)[[1]]
    if(length(fields)!=2||!fields[2]%in%c('true','false'))stop('invalid actual PDF font embedding audit')
    list(name=fields[1],embedded=fields[2]=='true')
  })
  list(page_count=pages,width_mm=(values[3]-values[1])*25.4/72,
    height_mm=(values[4]-values[2])*25.4/72,fonts=fonts,inspection_log=output)
}

bf_pdf_finalize <- function(path,font,width_mm,height_mm) {
  if(!is.character(path)||length(path)!=1||!file.exists(path))stop('PDF file required; close its device before finalization')
  if(!is.numeric(width_mm)||length(width_mm)!=1||!is.finite(width_mm)||width_mm<=0||
     !is.numeric(height_mm)||length(height_mm)!=1||!is.finite(height_mm)||height_mm<=0)
    stop('PDF width_mm and height_mm must be positive finite millimetres')
  path<-normalizePath(path,winslash='/',mustWork=TRUE);command<-bf_ghostscript_command()
  faces<-.bf_pdf_font_faces(font);input_hash<-digest::digest(file=path,algo='sha256')
  initial<-.bf_pdf_info(path,command)
  if(initial$page_count!=1)stop('standalone figure PDF must contain exactly one page')
  # Base R writes whole-point page edges. Only repair that quantization;
  # never crop an arbitrary input PDF into a different declared figure size.
  initial_error_pt<-c(width=(initial$width_mm-width_mm)*72/25.4,height=(initial$height_mm-height_mm)*72/25.4)
  if(any(abs(initial_error_pt)>1.0001))stop('input PDF size differs from requested size beyond base-R whole-point quantization')
  embedded<-tempfile('bf-embedded-',tmpdir=dirname(path),fileext='.pdf')
  fontmap<-tempfile('bf-fontmap-',tmpdir=dirname(path))
  on.exit(unlink(c(embedded,fontmap)),add=TRUE)
  # Hex strings preserve parentheses, backslashes, Unicode and spaces in paths.
  hex<-function(value)paste(sprintf('%02x',as.integer(charToRaw(enc2utf8(value)))),collapse='')
  writeLines(vapply(faces,function(face)paste0('/',face$postscript_name,' <',hex(face$path),'> ;'),character(1)),fontmap,useBytes=TRUE)
  execution<-.bf_gs_run(command,c('-q','-dNOPAUSE','-dBATCH','-dNOSAFER','-dNOPLATFONTS',
    '-sDEVICE=pdfwrite','-dAutoRotatePages=/None','-dEmbedAllFonts=true','-dSubsetFonts=true',
    paste0('-sFONTMAP=',normalizePath(fontmap,winslash='/',mustWork=TRUE)),
    paste0('-sFONTPATH=',paste(unique(vapply(faces,function(x)dirname(x$path),character(1))),collapse=.Platform$path.sep)),
    paste0('-dDEVICEWIDTHPOINTS=',format(width_mm*72/25.4,digits=16,scientific=FALSE,trim=TRUE)),
    paste0('-dDEVICEHEIGHTPOINTS=',format(height_mm*72/25.4,digits=16,scientific=FALSE,trim=TRUE)),'-dFIXEDMEDIA',
    paste0('-sOutputFile=',embedded),'-c','<< /NeverEmbed [] >> setdistillerparams','-f',path))
  if(!file.exists(embedded)||file.info(embedded)$size<=0)stop('PDF font embedding produced no artifact')
  actual<-.bf_pdf_info(normalizePath(embedded,winslash='/',mustWork=TRUE),command)
  if(actual$page_count!=1)stop('standalone figure PDF must contain exactly one page')
  # pdfwrite serializes these edges to0.01pt. Bound the error to one half
  # serialization unit plus0.0001pt for the PDF interpreter's float output.
  error_pt<-c(width=(actual$width_mm-width_mm)*72/25.4,height=(actual$height_mm-height_mm)*72/25.4)
  if(any(abs(error_pt)>.0051))stop('actual PDF MediaBox differs beyond half of the0.01pt serialization unit')
  allowed<-vapply(faces,`[[`,'','postscript_name')
  if(!length(actual$fonts)||any(!vapply(actual$fonts,function(x)isTRUE(x$embedded),logical(1)))||
     any(!vapply(actual$fonts,function(x)sub('^[A-Z]{6}[+]','',x$name)%in%allowed,logical(1))))
    stop('NEEDS_PDF_FONT: every actual PDF font must be an embedded exact Arial/Helvetica face')
  if(digest::digest(file=path,algo='sha256')!=input_hash)stop('PDF changed during finalization; original file retained')
  if(!file.copy(embedded,path,overwrite=TRUE))stop('cannot save verified embedded-font PDF')
  invisible(c(actual,list(path=path,sha256=digest::digest(file=path,algo='sha256'),ghostscript=command,
    font_faces=faces,mediabox_error_pt=as.list(error_pt),max_mediabox_error_pt=.0051,
    execution_log=execution,scope='Actual PDF technical audit; separate final visual inspection required.')))
}

# Call after closing all devices and before inspecting the new render.
bf_bind_exports <- function(receipt, companions=character()) {
  png<-receipt$artifact
  if(!identical(receipt$status,'PASS') || !identical(receipt$backend,'R') ||
     !identical(png$sha256,digest::digest(file=png$path,algo='sha256')))
    stop('current render receipt and unchanged PNG required')
  files<-unname(normalizePath(c(png$path,companions),mustWork=TRUE))
  if(anyDuplicated(files) || any(!tolower(tools::file_ext(files[-1])) %in% c('pdf','svg','tiff','tif')))
    stop('expected distinct PDF, SVG or TIFF companion paths')
  receipt$exports<-lapply(files,function(p)list(path=p,format=tolower(tools::file_ext(p)),
    sha256=digest::digest(file=p,algo='sha256')))
  jsonlite::write_json(receipt,paste0(png$path,'.render.json'),auto_unbox=TRUE,pretty=TRUE,digits=NA,null='null')
  invisible(receipt)
}

# One call prepares and exports the same object, then binds the result to its inputs.
# Receipts are technical evidence; they do not certify aesthetics or actual viewing.
bf_render_png <- function(plot,path,font,allowed_text,width_mm,height_mm,target_width_mm,
                          source_files,boxes,allowed_pairs=character(),dpi=300,
                          heading_authorization=NULL,min_text_pt=6,text_size_authorization=NULL,
                          authorization=NULL,skill_root=NULL,
                          publication_size_class='single-column',size_override_basis=NULL) {
  if(is.null(authorization)||!is.character(authorization)||length(authorization)!=1||!file.exists(authorization))
    stop('current single-use render authorization is required')
  resolved_skill_root<-bf_resolve_skill_root(skill_root)
  spec_files<-source_files[grepl('\\.ya?ml$',source_files,ignore.case=TRUE)]
  if(length(spec_files)!=1) stop('bind exactly one current Design Spec for render authorization')
  auth_script<-file.path(resolved_skill_root,'scripts','authorize_render.py')
  py<-Sys.getenv('PYTHON','python3')
  auth_args<-c(auth_script,'--design-spec',spec_files,'--output',authorization,'--consume',
    unlist(lapply(source_files[source_files!=spec_files],function(x)c('--source',x))))
  auth_status<-suppressWarnings(system2(py,shQuote(auth_args),stdout=FALSE,stderr=FALSE))
  if(!identical(auth_status,0L)) stop('render authorization rejected or already consumed')
  receipt_path<-paste0(path,'.render.json')
  if(file.exists(receipt_path)) unlink(receipt_path)
  design<-yaml::read_yaml(spec_files[[1]])
  if(!is.null(design$text_contract$footer_policy)&&!identical(design$text_contract$footer_policy,'outside-only'))
    stop('canvas caption/footer policy must be outside-only')
  for(key in c('allow_caption','allow_footer','allow_footnotes'))
    if(!is.null(design$text_contract[[key]])&&!identical(design$text_contract[[key]],FALSE))
      stop('canvas caption/footer cannot be enabled by the text contract')
  # New mark contracts are opt-in for archived specs; new point/line tasks
  # declare them during design. Historical exports keep their original scope.
  if(!is.null(design$mark_style_contract$layers))
    bf_check_mark_layers(plot,design$mark_style_contract$layers)
  declared_text<-unlist(design$text_contract$allowed_text,use.names=FALSE)
  if(!setequal(allowed_text,declared_text))
    stop('allowed_text differs from authorized Design Spec text_contract')
  stopifnot(length(source_files)>0,all(file.exists(source_files)),
            is.finite(target_width_mm),target_width_mm>0,min_text_pt>=5,
            all(c('data','labels','legend') %in% boxes$id))
  if(!any(basename(source_files)=='figure_style.R') ||
     !any(grepl('\\.[Rr]$',source_files) & basename(source_files)!='figure_style.R') ||
     !any(grepl('\\.ya?ml$',source_files))) stop('bind plot.R, figure_style.R and design-spec.yaml in source_files')
  if(min_text_pt<6 && (is.null(text_size_authorization)||!is.character(text_size_authorization)||
      length(text_size_authorization)!=1||!nzchar(trimws(text_size_authorization)))) stop('text below 6 pt requires documented journal/user basis')
  bf_check_boxes(boxes,width_mm,height_mm,allowed_pairs)
  allow_headings<-!is.null(heading_authorization) && is.character(heading_authorization) &&
    length(heading_authorization)==1 && nzchar(trimws(heading_authorization))
  cells_contract<-design$heatmap_cell_contract
  cell_mode<-if(is.null(cells_contract))'square' else cells_contract$shape
  cell_tolerance<-if(is.null(cells_contract)) .01 else cells_contract$max_relative_error
  prepared<-bf_prepare(plot,font,allowed_text,allow_headings,width_mm,height_mm,dpi,
    heatmap_required=!is.null(cells_contract),cell_mode=cell_mode,cell_tolerance=cell_tolerance,
    annotation_layers=if(is.null(cells_contract$annotation_layers))list() else cells_contract$annotation_layers)
  target_height_mm<-height_mm*target_width_mm/width_mm
  bf_validate_publication_size(target_width_mm,target_height_mm,publication_size_class,size_override_basis)
  minimum<-min(prepared$sizes_pt)*target_width_mm/width_mm
  bf_check_legend_type(prepared$guides,design,target_width_mm/width_mm)
  if(!is.finite(minimum)||minimum<min_text_pt) stop('text too small at final target width; redesign canvas and cells')
  declared<-design$output_size
  if(!is.list(declared)||!isTRUE(all.equal(as.numeric(declared$width_mm),as.numeric(target_width_mm)))||
     !isTRUE(all.equal(as.numeric(declared$height_mm),as.numeric(target_height_mm)))||
     !identical(declared$size_class,publication_size_class)||
     !identical(declared$size_basis,'final_physical_output'))
    stop('final target size differs from the authorized Design Spec')
  bound<-function(p) list(path=normalizePath(p,mustWork=TRUE),sha256=digest::digest(file=p,algo='sha256'))
  sources<-lapply(source_files,bound)
  exported<-bf_export_png(prepared,path,width_mm,height_mm,dpi)
  if(length(exported$heatmap_cells)) exported$heatmap_cells<-lapply(exported$heatmap_cells,function(x) {
    for(k in c('body_width_mm','body_height_mm','cell_width_mm','cell_height_mm'))
      x[[k]]<-x[[k]]*target_width_mm/width_mm
    x
  })
  if(!identical(sources,lapply(source_files,bound))) stop('source changed during rendering')
  auth_doc<-jsonlite::fromJSON(authorization,simplifyVector=FALSE)
  consumed_marker<-paste0(authorization,'.consumed')
  if(!file.exists(consumed_marker)||trimws(readLines(consumed_marker,warn=FALSE)[1])!=auth_doc$authorization_id)
    stop('render authorization consumption record missing')
  receipt<-list(schema_version=1,status='PASS',backend='R',renderer='ggplot2',artifact=bound(path),sources=sources,
    inspection_binding_policy='render-receipt-sha256-v1',
    authorization_consumption=list(consumed=TRUE,authorization_id=auth_doc$authorization_id,
      marker=bound(consumed_marker),authorization_file=bound(authorization),
      preparation_receipt=auth_doc$bound$receipt),
    font=c(bound(font$path),list(family=font$family)),
    checks=list(font=TRUE,text_allowlist=TRUE,scientific_text_only=TRUE,footer_free=TRUE,layout=TRUE,target_size=TRUE,
      cell_geometry=length(exported$heatmap_cells)>0),
    heatmap_cells=exported$heatmap_cells,heatmap_cell_policy_id='heatmap-cells-v1',
    rendered_text=unname(as.list(prepared$text)),text_policy_id='scientific-content-only-v1',
    footer_policy_id='no-canvas-footer-v1',
    target_min_text_pt=minimum,min_text_pt=min_text_pt,text_size_authorization=text_size_authorization,target_width_mm=target_width_mm,
    target_size=list(width_mm=target_width_mm,height_mm=target_height_mm,
      size_class=publication_size_class,size_basis='final_physical_output',
      override_basis=size_override_basis),
    device=list(width_mm=width_mm,height_mm=height_mm,dpi=dpi),
    boxes=boxes,heading_authorization=heading_authorization,
    scope='technical preflight only; separate actual inspection and critics required')
  jsonlite::write_json(receipt,receipt_path,auto_unbox=TRUE,pretty=TRUE,digits=NA)
  invisible(receipt)
}

# Read the exact semantic mapping selected by the palette CLI or prepare.
bf_read_palette <- function(path,levels=NULL,skill_root=NULL) {
  root <- bf_resolve_skill_root(skill_root)
  decision <- jsonlite::read_json(path,simplifyVector=FALSE)
  if('palette_decision' %in% names(decision)) decision <- decision[['palette_decision']]
  if(!is.list(decision) || !identical(decision$library_sha256,
      digest::digest(file=file.path(root,'palettes/palette-library.yaml'),algo='sha256')))
    stop('palette decision missing or palette library hash mismatch')
  if(identical(decision$kind,'categorical')) {
    labels <- unlist(decision$levels,use.names=FALSE)
    mapping <- decision$mapping
    valid <- function(x) is.character(x) && length(x)>0 && !anyNA(x) &&
      all(nzchar(trimws(x))) && !anyDuplicated(x)
    if(!is.list(decision$levels) || !all(lengths(decision$levels)==1) ||
       !all(vapply(decision$levels,is.character,logical(1))) || !valid(labels) ||
       !is.list(mapping) || !valid(names(mapping)) || !setequal(names(mapping),labels))
      stop('palette mapping must match unique non-empty declared labels')
    if(!all(vapply(mapping,function(x)is.character(x)&&length(x)==1&&
                   grepl('^#[0-9A-Fa-f]{6}$',x),logical(1))))
      stop('palette mapping requires #RRGGBB values')
    colors <- unlist(mapping,use.names=TRUE)
    if(anyDuplicated(toupper(colors))) stop('duplicate category colors')
    if(is.null(levels)) levels <- labels
    if(!valid(levels)) stop('levels must be unique non-empty category labels')
    unknown <- setdiff(levels,labels)
    if(length(unknown)) stop('unknown palette labels: ',paste(unknown,collapse=', '))
    return(colors[levels])
  }
  if(!is.null(levels)) stop('levels are only for categorical palettes')
  if(!is.character(decision$kind)||length(decision$kind)!=1||
     !decision$kind %in% c('sequential','diverging')||!is.character(decision$palette_id)||
     length(decision$palette_id)!=1||is.na(decision$palette_id))
    stop('missing or unknown continuous palette decision')
  scale <- .bf_scientific_scale(decision$palette_id,root)
  if(!is.null(scale) && !identical(decision$scale_sha256,
      digest::digest(file=file.path(root,'palettes/scientific-scales.json'),algo='sha256'))) {
    # The original six-scale catalog is valid only for an exact replay of all saved stops.
    original <- '739039b24126bcbd030e58f184fb0e2bcc48b0eb9dcbc3229bddc8b345214288'
    if(!identical(decision$scale_sha256,original) || !grepl('^bf-g0[1-6]$',decision$palette_id) ||
       !identical(decision$stops,as.list(bf_palette(decision$palette_id,kind=decision$kind,
          n=if(decision$kind=='diverging')257 else 256,direction=decision$direction,skill_root=root))))
      stop('continuous scale hash mismatch')
  }
  bf_colour_function(kind=decision$kind,palette_id=decision$palette_id,
    limits=unlist(decision$limits,use.names=FALSE),center=decision$center,
    direction=decision$direction,skill_root=root)
}
