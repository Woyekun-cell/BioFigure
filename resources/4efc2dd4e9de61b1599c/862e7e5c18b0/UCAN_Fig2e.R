# Shi et al. | Nature Communications 2025 | Fig. 2e | 10.1038/s41467-025-67047-2
# https://www.nature.com/articles/s41467-025-67047-2/figures/2
# https://github.com/rusher321/UCAN_Microbiome/blob/6adf3fd539f62abb58917b7358056156143d508b/script/fig2/fig2.Circo.R#L130-L215
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-025-67047-2/MediaObjects/41467_2025_67047_MOESM6_ESM.xlsx
# https://static-content.springer.com/esm/art%3A10.1038%2Fs41467-025-67047-2/MediaObjects/41467_2025_67047_MOESM3_ESM.xlsx
# Fig2 P3:V75 has the final 73 species. Join I3:M80 on the species key for laterality. Match all to supplementary table 2C using 47 names and 26 MGYG-HGUT identifiers. Repair p_ctinobacteriota per panel.
# Adapt fig2.Circo.R lines 130-215 with the authors published ordered effect matrix instead of model objects. Use three circlize heatmaps with one common order and the original UU and UU_T sign definitions. Use measured inward labels and separate keys.
# Published estimates only. Blank outer sectors indicate no Fig2c match. Only the five represented phyla are keyed. No models or significance tests rerun.
# Requires Arial, ggplot2, grid, ragg, systemfonts, circlize, gridGraphics
# Run with Rscript from any directory. Optional arguments: data directory, output directory.
suppressPackageStartupMessages({library(ggplot2);library(grid)})
font <- "Arial"
ink <- "#1E303F"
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
  txt <- function(x,y,label,pt=axis_pt,adj=.5,col=ink,angle=0,bold=FALSE) {
    put(textGrob(as.character(label),X(x),Y(y),hjust=adj,vjust=.5,rot=angle,
       gp=gpar(fontfamily=font,fontsize=pt,col=col,fontface=if(bold)"bold" else "plain",lineheight=.96)))
  }
  plot <- function(p=NULL) {
    if(is.null(p)) p <- ggplot()
    p + annotation_custom(gTree(children=do.call(gList,g)),xmin=0,xmax=w,ymin=0,ymax=h) +
      coord_cartesian(xlim=c(0,w),ylim=c(0,h),expand=FALSE,clip="on") +
      theme_void(base_family=font) + theme(plot.margin=unit(rep(0,4),"mm"),
        plot.background=element_rect(fill="white",colour=NA),legend.position="none")
  }
  tools_env <- environment()
  parent.env(tools_env) <- parent.frame()
  tools_env
}

stem <- "UCAN_Fig2e"
w <- 190
h <- 193
axis_pt <- 6.65
key_pt <- 6.25
layout_boxes <- data.frame(id=c("data","labels","legend"),x=c(3,3,1),y=c(8,1,1),w=c(184,184,188),h=c(184,189,118))

suppressPackageStartupMessages(library(circlize))
make_plot <- function(folder) {
  a <- read_input(folder,"species.csv")
  tracks <- c("UU","UU_L","UU_R","UM","UM_L","UM_R")
  stopifnot(!anyDuplicated(a$species),!anyDuplicated(a$source_id),
            identical(sort(a$plot_order),seq_len(nrow(a))))
  a <- a[order(a$plot_order),]
  qdat <- as.matrix(a[,tracks]); rownames(qdat) <- a$species
  stopifnot(all(is.finite(qdat)),all(qdat[,"UU"]*qdat[,"UM"]>0),
            all(a$location==ifelse(is.na(a$UU_T),"None",ifelse(a$UU_T>0,"Right","Left"))))
  ph <- c(Actinobacteriota="#CC6677",Bacteroidota="#9E8DC9",Firmicutes="#3D829C",
          Fusobacteriota="#52A676",Proteobacteria="#B5905B")
  where <- c(Right="#3C5488",Left="#DE9226",None="#FFFFFF")
  stopifnot(all(a$phylum %in% names(ph)),all(a$location %in% names(where)))
  ec <- ifelse(a$UU>0,"#AC3F32","#006C76")
  # Continuous, piecewise-linear color ramps. The two sides have the same slope
  # in the near-zero range. There is no clipping at the original upper limit.
  br <- c(-1,-.5,0,.5,1,2,4)
  effects <- colorRamp2(br,c("#006270","#69B9BE","#FCFAF6","#F7B596","#E77F62","#BE453B","#762242"))
  if(min(qdat)<min(br)||max(qdat)>max(br)) stop("Extend the shared scale to cover all estimates.")
  m <- nrow(a)
  geometry <- new.env(parent=emptyenv())
  # Three aligned author tracks. Source data already fixes species order.
  # Suppress the default rownames and fit the labels using the track coordinates.
  rings <- function() {
    par(mar=c(0,0,0,0),xaxs="i",yaxs="i",xpd=NA,lend="butt")
    circos.clear()
    on.exit(circos.clear())
    circos.par(start.degree=-7.5,gap.after=15,cell.padding=c(0,0,0,0),
      track.margin=c(.004,.004),canvas.xlim=c(-1.046,1.046),canvas.ylim=c(-1.03,1.15))
    circos.heatmap(a[,"location",drop=FALSE],col=where,track.height=.031,cluster=FALSE,
                   cell.border="white",cell.lwd=.25)
    circos.heatmap(a[,"phylum",drop=FALSE],col=ph,track.height=.032,cluster=FALSE,
                   cell.border="white",cell.lwd=.22)
    circos.heatmap(qdat,col=effects,track.height=.185,cluster=FALSE,rownames.side="none",
                   cell.border="#FFFFFF90",cell.lwd=.23,bg.border="#63727A",bg.lwd=.40)
    sec <- get.all.sector.index()[1]
    meta <- function(v,t) get.cell.meta.data(v,sector.index=sec,track.index=t)
    for(j in 1:3)stopifnot(identical(meta("row_order",j),seq_len(m)))
    coord <- circlize::circlize(meta("cell_middle",3),rep(0,m),sector.index=sec,track.index=3)
    geometry$angle <- as.numeric(coord[,1]) %% 360
    geometry$x <- grconvertX(0,"user","ndc")*w
    geometry$y <- (1-grconvertY(0,"user","ndc"))*h
    radius <- (grconvertX(1,"user","ndc")-grconvertX(0,"user","ndc"))*w
    geometry$inner <- coord[1,2]*radius
    geometry$levels <- unlist(lapply(1:3,function(t){
      k <- if(t==3)6 else 1
      meta("cell.top.radius",t)-(seq_len(k)-.5)*meta("track.height",t)/k
    }))*radius
  }
  art <- grid.grabExpr({grid.newpage();gridGraphics::grid.echo(rings,newpage=FALSE)},
                       width=w/25.4,height=h/25.4)
  cx <- geometry$x; cy <- geometry$y; theta <- geometry$angle
  # Labels are right-aligned to the near edge on the east, left-aligned on
  # the west. Limit the text width by each spoke's narrowest angular pitch.
  rad <- geometry$inner-1.35
  span <- systemfonts::string_width(a$species,family=font,size=axis_pt,res=1440)*25.4/1440
  free <- rad-span
  if(any(free<17) || min(2*free*tan(pi*345/(360*m))) < axis_pt*25.4/72*.93)
    stop("Insufficient inner clearance. Increase the ring radius or reduce the label size.")
  angle <- theta*pi/180
  west <- theta>90 & theta<270
  with(page(),{
    put(art)
    for(j in seq_len(m)) {
      # Center the full Arial ascent and descent envelope at the 90-degree flip.
      put(textGrob(a$species[j],X(cx+rad*cos(angle[j])),Y(cy-rad*sin(angle[j])),
        hjust=if(west[j])0 else 1,vjust=.38,rot=theta[j]-if(west[j])180 else 0,
        gp=gpar(fontfamily=font,fontsize=axis_pt,col=ec[j])))
    }
    txt(cx+geometry$levels,cy,c("Location","Phylum",tracks),key_pt,angle=90)
    legend <- function(x,y,title,nms,cols){
      txt(x,y,title,6.45,0,bold=TRUE)
      yy <- y+4.1*seq_along(nms)
      box(x,yy-1.28,2.55,2.55,unname(cols),"#FFFFFF",.15)
      txt(x+3.85,yy,nms,key_pt,0)
    }
    legend(3.6,3.6,"Phylum",names(ph),ph)
    legend(w-29.5,3.6,"Side enrichment",c("Right-sided","Left-sided"),where[1:2])
    txt(cx,cy-14.2,"Estimate",6.55,bold=TRUE)
    box(cx-1.45,cy-10.7+22*(0:219)/220,2.9,.135,effects(seq(4,-1,length.out=220)))
    v <- seq(-1,4); pos <- cy+11.3-(v+1)*4.4
    seg(cx+1.45,pos,cx+2.3,pos,ink,.36)
    txt(cx+3.35,pos,sub("^-","−",v),key_pt,0)
    txt(cx-2.9,cy-10.65,"Tumor",key_pt,1,"#AC3F32")
    txt(cx-2.9,cy+11.25,"NAT",key_pt,1,"#006C76")
    plot()
  })
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  # Use an in-memory device for circular layout measurements.
  grDevices::pdf(NULL)
  p <- tryCatch(make_plot(input), finally = invisible(grDevices::dev.off()))
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
