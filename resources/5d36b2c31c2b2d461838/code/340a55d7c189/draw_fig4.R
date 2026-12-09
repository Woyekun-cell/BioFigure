# Su et al., Nature Communications (2024), Fig. 4A–B.
# Rscript draw_fig4.R [fig4-pies.csv] [fig4-tree.csv] [out-directory]
# Inputs are measurements of the published PDF paths, not original counts.
suppressPackageStartupMessages(library(ggplot2))
args <- commandArgs(trailingOnly = TRUE)
script <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)))
here <- dirname(script)
input <- if (length(args) >= 1) normalizePath(args[1]) else file.path(here,"fig4-pies.csv")
tree_input <- if (length(args) >= 2) normalizePath(args[2]) else file.path(here,"fig4-tree.csv")
out <- if (length(args) >= 3) args[3] else here
dir.create(out, recursive = TRUE, showWarnings = FALSE)
pies <- read.csv(input, check.names = FALSE, na.strings = "", fileEncoding = "UTF-8")
tree <- read.csv(tree_input, check.names = FALSE)
classes <- c("NNC","NIC","ISM","Intergenic","FSM")
pal <- c(FSM="#332288",ISM="#CC6677",NIC="#AA7711",NNC="#117733",Intergenic="#4477AA")
ink <- "#23303C"
font <- "Arial"
width_mm <- 134
height_mm <- 152
pitch_x <- 8.55
pitch_y <- 4.2
first_x <- 20.4
first_y <- 43
max_radius <- 1.66
stopifnot(all(c("panel","row","column","dataset","method","mode","event_ratio_from_area",classes) %in% names(pies)),
          all(c("merge","vertex","x_column","height_fraction") %in% names(tree)),
          setequal(unique(pies$panel),c("A","B")), !anyDuplicated(pies[c("row","column")]),
          !anyNA(pies[c("panel","row","column","dataset","method","event_ratio_from_area",classes)]))
stopifnot(identical(sort(unique(pies$row)),1:25), identical(sort(unique(pies$column)),1:11),
          nrow(pies)==275L, all(pies$event_ratio_from_area > 0 & pies$event_ratio_from_area <= 1),
          all(abs(rowSums(pies[classes])-1)<1e-8), all(as.matrix(pies[classes])>=0),
          all(table(tree$merge)==4L),nrow(tree)==40L)
pies$mode[is.na(pies$mode)] <- ""
pies$x <- first_x + (pies$column-1)*pitch_x
pies$y <- first_y + (pies$row-1)*pitch_y + 4.5*(pies$panel=="B")
pies$r <- max_radius*sqrt(pies$event_ratio_from_area)
stopifnot(max(pies$r)*2<min(pitch_x,pitch_y))

# Start at the top and move clockwise, following the measured source order.
polygons <- do.call(rbind, lapply(seq_len(nrow(pies)),function(i) {
  a <- pies[i,]
  values <- as.numeric(a[classes])
  cuts <- pi/2 - 2*pi*c(0,cumsum(values))
  do.call(rbind,lapply(which(values>0),function(j) {
    theta <- seq(cuts[j],cuts[j+1],length.out=max(3,ceiling(180*values[j])+1))
    data.frame(x=c(a$x,a$x+a$r*cos(theta)), y=c(a$y,a$y-a$r*sin(theta)),
               part=paste(i,j,sep=":"),class=classes[j])
  }))
}))
poly_key <- unique(polygons[c("part","class")])
poly_grob <- grid::polygonGrob(
  x=polygons$x/width_mm,y=1-polygons$y/height_mm,
  id=match(polygons$part,poly_key$part),default.units="npc",
  gp=grid::gpar(fill=unname(pal[poly_key$class]),col=NA)
)
tree <- tree[order(tree$merge,tree$vertex),]
tree$x <- first_x + (tree$x_column-1)*pitch_x
tree$y <- 17.5 - 14.8*tree$height_fraction
methods <- unique(pies[c("column","method","mode","x")])
stopifnot(nrow(methods)==11)
methods$label <- ifelse(methods$mode=="",methods$method,paste0(methods$method," (",methods$mode,")"))
methods$y <- 39
dataset <- unique(pies[c("row","dataset","panel","y")])
stopifnot(nrow(dataset)==25)
short <- dataset[!grepl(" hESC ",dataset$dataset),]
long <- dataset[grepl(" hESC ",dataset$dataset),]
long$line1 <- sub(" rep[0-9]+$","",long$dataset)
long$line2 <- sub("^.* (rep[0-9]+)$","\\1",long$dataset)
groups <- aggregate(y~panel,dataset,min)
guides <- data.frame(ratio=c(1,.6,.2), y=c(62.3,67.7,72.9), label=c("100%","60%","20%"))
size_key <- grid::circleGrob(x=112.6/width_mm,y=1-guides$y/height_mm,
  r=grid::unit(max_radius*sqrt(guides$ratio),"mm"), default.units="npc",
  gp=grid::gpar(fill="white",col=ink,lwd=.64))
swatches <- data.frame(label=names(pal),color=unname(pal),y=86+seq(0,18,by=4.5))

plot <- ggplot() +
  geom_path(data=tree, aes(x,y,group=merge),linewidth=.37,colour="#4F5968",lineend="round") +
  annotation_custom(poly_grob) +
  geom_text(data=methods,aes(x=x+.1,y,label=label),family=font,colour=ink,
            angle=60,hjust=0,vjust=.5,size=6.35/.pt) +
  geom_text(data=short,aes(x=15.8,y,label=dataset),family=font,colour=ink,hjust=1,size=6.6/.pt) +
  geom_text(data=long,aes(x=15.8,y=y-.89,label=line1),family=font,colour=ink,hjust=1,size=6.35/.pt) +
  geom_text(data=long,aes(x=15.8,y=y+.89,label=line2),family=font,colour=ink,hjust=1,size=6.35/.pt) +
  geom_text(data=groups,aes(x=1.8,y=y-.1,label=panel),family=font,colour=ink,hjust=0,size=9/.pt,fontface="bold") +
  annotate("text",x=110.8,y=56.4,label="Relative events",hjust=0,family=font,colour=ink,
           size=7.1/.pt,fontface="bold") +
  annotation_custom(size_key) +
  geom_text(data=guides,aes(x=115.7,y,label=label),family=font,colour=ink,hjust=0,size=6.6/.pt) +
  annotate("text",x=110.8,y=80.3,label="Isoform type",hjust=0,family=font,colour=ink,
           size=7.1/.pt,fontface="bold") +
  geom_rect(data=swatches,aes(xmin=111.3,xmax=114.3,ymin=y-1.5,ymax=y+1.5,fill=color)) +
  geom_text(data=swatches,aes(x=116,y,label=label),family=font,colour=ink,hjust=0,size=6.6/.pt) +
  scale_fill_identity() +
  scale_x_continuous(limits=c(0,width_mm),expand=c(0,0)) +
  scale_y_reverse(limits=c(height_mm,0),expand=c(0,0)) +
  coord_fixed() + cowplot::theme_nothing(font_family=font) +
  theme(plot.background=element_rect(fill="white",colour=NA))

png <- file.path(out,"figure4.png")
pdf <- file.path(out,"figure4.pdf")
authorization <- Sys.getenv("BIOFIGURE_RENDER_AUTHORIZATION")
if (nzchar(authorization)) {
  skill <- normalizePath(Sys.getenv("BIOFIGURE_SKILL_ROOT"),mustWork=TRUE)
  helper <- file.path(skill,"scripts","figure_style.R")
  sys.source(helper,envir=environment())
  spec <- file.path(here,"evidence","design-spec.yaml")
  allowed <- unlist(yaml::read_yaml(spec)$text_contract$allowed_text,use.names=FALSE)
  regions <- data.frame(id=c("data","labels","legend"),x=c(18,1,109),
                        y=c(41,41,54),w=c(89,16,23),h=c(110,110,52))
  bf_render_png(plot,png,bf_font(font),allowed,width_mm,height_mm,width_mm,
    c(script,input,tree_input,helper,spec,file.path(here,"evidence","source-lock.json")),
    boxes=regions,heading_authorization="Published A/B panel letters and two shared legend headings.",
    min_text_pt=6.3,authorization=authorization,skill_root=skill,publication_size_class="one-and-half-column")
} else {
  ggsave(png,plot,width=width_mm,height=height_mm,units="mm",dpi=300,device=ragg::agg_png,bg="white")
}
if (capabilities("aqua")) {
  grDevices::quartz(type="pdf",file=pdf,width=width_mm/25.4,height=height_mm/25.4,family=font,bg="white")
} else {
  grDevices::cairo_pdf(pdf,width=width_mm/25.4,height=height_mm/25.4,family=font)
}
tryCatch(print(plot),finally=invisible(grDevices::dev.off()))
