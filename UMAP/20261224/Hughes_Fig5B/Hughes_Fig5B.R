# Hughes et al., Nature Communications (2024), Fig. 5B, doi:10.1038/s41467-024-50099-1
# Run: Rscript --vanilla Hughes_Fig5B.R [input_dir] [output_dir] [optional_path_to_sc1meta.rds]
# Put Hughes_Fig5B.csv and Hughes_Fig5B_labels.csv in the same folder as this script.
# Source: https://github.com/BioinformaticsMUSC/HughesEtAl_Npas4Cocaine/blob/0785ea5e036185a8e19e23842dedd260c6b54577/06_Relabel_And_InitialViz.r#L65-L106
# Coordinates: shinyApp/sc1meta.rds at the same commit. No UMAP is fitted here.
# The original Cell levels are retained. Short Int_ names are for display only.
# The small CSV controls the palette and the proposed label locations in UMAP units.
# Review them for a different embedding; these placements are specific to this panel.
suppressPackageStartupMessages({
  library(ggplot2)
  library(ggrepel)
  library(ggrastr)
})
stem <- "Hughes_Fig5B"
w <- h <- 90
font <- "Arial"
if (!font %in% systemfonts::system_fonts()$family) stop("Arial is required.")
read_tab <- function(path) read.csv(path, stringsAsFactors=FALSE, check.names=FALSE)

read_panel <- function(folder, original=NULL) {
  key <- read_tab(file.path(folder,paste0(stem,"_labels.csv")))
  if (is.null(original)) {
    d <- read_tab(file.path(folder,paste0(stem,".csv")))
    d <- d[order(d$plot_order),]
    stopifnot(identical(d$plot_order,seq_len(nrow(d))))
  } else {
    d <- as.data.frame(readRDS(original))
    d$source_row <- seq_len(nrow(d))
    d <- d[order(d$Genotype, d$source_row),]
    d$Cell <- as.character(d$Cell)
  }
  stopifnot(nrow(d)==52743L, !anyDuplicated(d$sampleID), !anyDuplicated(d$source_row),
            identical(sort(d$source_row),seq_len(nrow(d))),
            all(is.finite(d$UMAP_1)),all(is.finite(d$UMAP_2)),
            nrow(key)==20L, !anyDuplicated(key$Cell), !anyDuplicated(key$label),
            all(grepl("^#[A-Fa-f0-9]{6}$",key$colour)), setequal(d$Cell,key$Cell),
            all(key$placement %in% c("inside","adjacent","leader")))
  # Recompute the authors' coordinate medians. A median can fall between two islands.
  # Select a real point of the same population nearest the median for each leader.
  key <- key[order(key$anchor_row),]
  loc <- split(seq_len(nrow(d)), d$Cell)
  for (i in seq_len(nrow(key))) {
    j <- loc[[key$Cell[i]]]
    mx <- median(d$UMAP_1[j]); my <- median(d$UMAP_2[j])
    stopifnot(length(j)==key$N[i],abs(mx-key$median_x[i])<1e-10,abs(my-key$median_y[i])<1e-10)
    k <- j[which.min((d$UMAP_1[j]-mx)^2+(d$UMAP_2[j]-my)^2)]
    stopifnot(d$source_row[k]==key$anchor_row[i],abs(d$UMAP_1[k]-key$anchor_x[i])<1e-10,
              abs(d$UMAP_2[k]-key$anchor_y[i])<1e-10)
  }
  list(points=d,key=key)
}

make_plot <- function(folder, original=NULL) {
  z <- read_panel(folder, original)
  k <- z$key
  near <- k[k$placement!="leader",]
  away <- k[k$placement=="leader",]
  ink <- "#151D29"
  pt <- 7
  # The PNG uses the authors' ggrastr point layer. The PDF uses the same
  # geometry as native points to avoid flipped raster layers on Quartz.
  ggplot(z$points,aes(UMAP_1,UMAP_2)) +
    ggrastr::geom_point_rast(aes(colour=Cell),shape=16,size=.399,stroke=0,alpha=.88,
                             raster.dpi=600,dev="ragg") +
    scale_colour_manual(values=setNames(k$colour,k$Cell),guide="none") +
    geom_text(data=near,aes(x=label_x,y=label_y,label=label),inherit.aes=FALSE,
              size=pt/.pt,family=font,colour=ink) +
    ggrepel::geom_text_repel(data=away,aes(x=anchor_x,y=anchor_y,label=label),
                  inherit.aes=FALSE, family=font,colour=ink,size=pt/.pt,
                  nudge_x=away$label_x-away$anchor_x,nudge_y=away$label_y-away$anchor_y,
                  seed=512, max.overlaps=Inf, max.iter=2000, max.time=Inf,
                  box.padding=grid::unit(.40,"mm"),point.padding=grid::unit(.25,"mm"),
                  point.size=.28,segment.colour="#596676",segment.size=.24,
                  min.segment.length=0) +
    annotate("segment",x=-14.48,y=-14.50,xend=c(-11.20,-14.48),yend=c(-14.50,-11.22),
             colour=ink,linewidth=.28,lineend="square") +
    annotate("text",x=-12.71,y=-15.31,label="UMAP 1",size=pt/.pt,family=font,colour=ink) +
    annotate("text",x=-15.30,y=-12.74,label="UMAP 2",angle=90,size=pt/.pt,family=font,colour=ink) +
    coord_fixed(ratio=1,xlim=c(-16.4,16.6),ylim=c(-16.5,16.5),expand=FALSE) +
    theme_void(base_family=font) +
    theme(legend.position="none",plot.background=element_rect(fill="white",colour=NA),
          plot.margin=grid::unit(rep(0,4),"mm"))
}

export_pdf <- function(p,path) {
  if (capabilities("aqua")) {
    quartz(type="pdf",file=path,width=w/25.4,height=h/25.4,family=font,bg="white")
  } else {
    cairo_pdf(filename=path,width=w/25.4,height=h/25.4,family=font,bg="white")
  }
  on.exit(dev.off())
  p$layers[[1]] <- geom_point(aes(colour=Cell),shape=16,size=.399,stroke=0,alpha=.88)
  print(p)
}
if (sys.nframe()==0L) {
  args <- commandArgs(TRUE)
  script <- sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE)[1])
  folder <- if(length(args)) args[1] else dirname(normalizePath(script))
  output <- if(length(args)>1) args[2] else folder
  if(!dir.exists(output)) dir.create(output,recursive=TRUE)
  p <- make_plot(folder,if(length(args)>2) args[3] else NULL)
  ragg::agg_png(file.path(output,paste0(stem,".png")),width=w,height=h,units="mm",res=600,background="white")
  print(p)
  invisible(dev.off())
  export_pdf(p,file.path(output,paste0(stem,".pdf")))
}
