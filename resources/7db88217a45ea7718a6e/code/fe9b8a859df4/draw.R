# Nature (2026), Fig. 4d. Gschwind et al. doi:10.1038/s41586-026-10781-4
# Rscript draw.R [plot-data.csv] [output-directory]
# Data: https://static-content.springer.com/esm/art%3A10.1038%2Fs41586-026-10781-4/MediaObjects/41586_2026_10781_MOESM3_ESM.zip
# Table 3: Combined K562 data (training); Table 17: assay metadata by file accession.
# Source code: https://github.com/EngreitzLab/ENCODE-Distal-Regulation-Paper/blob/ea036d2414d094da92111c501fd717421928d344/crispr_analyses/workflow/scripts/crispr_benchmarking/assaying_enhancer_activity.Rmd#L107-L194
suppressPackageStartupMessages(library(ggplot2))
file <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)))
here <- dirname(file)
args <- commandArgs(trailingOnly = TRUE)
input <- if (length(args)) normalizePath(args[1]) else file.path(here, "plot-data.csv")
out <- if (length(args) > 1) args[2] else here
dir.create(out, recursive = TRUE, showWarnings = FALSE)
font <- "Arial"
stopifnot(systemfonts::font_info(family = font)$family[1] == font)
data <- read.csv(input, check.names = FALSE)
assays <- subset(data, row_type == "assay")
baseline <- subset(data, row_type == "reference" & target == "Distance to TSS")$auprc
assays <- assays[order(assays$rank), ]
stopifnot(length(baseline) == 1L, nrow(assays) == 523L,
          identical(assays$rank, seq_len(nrow(assays))), !anyDuplicated(assays$accession),
          all(diff(assays$auprc) <= 0), all(assays$auprc >= 0 & assays$auprc <= 1))
detail <- subset(assays, rank <= 10 | target == "H3K27ac")
stopifnot(nrow(detail) == 11L, tail(detail$rank, 1) == 33L,
          all(detail$lower95 <= detail$auprc & detail$auprc <= detail$upper95))
palette <- c("DNase-seq" = "#009E73", "TF ChIP-seq" = "#0072B2", "Histone ChIP-seq" = "#D55E00")
stopifnot(all(detail$assay %in% names(palette)))

# Physical coordinates keep the two 0–1 rulers and the ordinal rank gap explicit.
width <- 183
height <- 72
bottom <- 15
top <- 63
overview_x <- function(rank) 14 + 53*(rank-1)/(nrow(assays)-1)
overview_y <- function(value) bottom + (top-bottom)*value
detail_x <- function(value) 108 + 70*value
detail$y <- c(seq(60, 24, by = -4), 17.8)
detail$name <- sprintf("%s (%d)", detail$target, detail$rank)
ticks <- seq(0, 1, by = .25)
tick_names <- c("0", "0.25", "0.50", "0.75", "1.00")
ink <- "#27333A"
axis <- "#52626A"
muted <- "#7D8F95"

line <- function(x, y, xend, yend, colour = axis, size = .18, type = "solid") {
  data.frame(x, y, xend, yend, colour, size, type)
}
# The rectangle includes every rank represented on the right, including rank 33.
zoom <- data.frame(left = 13.6, right = overview_x(35) + .5,
                   low = overview_y(.49), high = overview_y(.65))
axes <- rbind(
  line(14,bottom,67,bottom), line(14,bottom,14,top),
  line(detail_x(0),bottom,detail_x(1),bottom),
  line(14,overview_y(ticks),13.1,overview_y(ticks)),
  line(overview_x(c(1,250,523)),bottom,overview_x(c(1,250,523)), bottom-.9),
  line(detail_x(ticks), bottom, detail_x(ticks), bottom-.9),
  line(14,overview_y(baseline),67,overview_y(baseline),colour = muted,size = .23,type = "22"),
  line(detail_x(baseline),bottom,detail_x(baseline),62.7,colour = ink,size = .25,type = "22"),
  line(zoom$right,zoom$high,71.7,62.5,colour="#B1BDC1",size=.15,type="22"),
  line(zoom$right,zoom$low,71.7,16.1,colour="#B1BDC1",size=.15,type="22"),
  line(detail_x(detail$lower95),detail$y,detail_x(detail$upper95),detail$y,ink,.34),
  line(detail_x(detail$lower95),detail$y-.54,detail_x(detail$lower95),detail$y+.54,ink,.27),
  line(detail_x(detail$upper95),detail$y-.54,detail_x(detail$upper95),detail$y+.54,ink,.27),
  line(107.1,20.1,108.7,21.0,ink,.20), line(107.1,20.85,108.7,21.75,ink,.20)
)
detail_rects <- data.frame(left = detail_x(0),right = detail_x(detail$auprc),
                           low = detail$y-1.5, high = detail$y+1.5, fill = unname(palette[detail$assay]))
key_x <- c(80,109,139)
rects <- rbind(detail_rects, data.frame(left=key_x,right=key_x+2.6,low=1.4,high=4,fill=unname(palette)))
label <- function(x, y, label, align = .5, size = 7, face = "plain", angle = 0) {
  data.frame(x, y, label, align, size, face, angle)
}
labels <- rbind(
  label(12.2,overview_y(ticks),tick_names,1), label(overview_x(c(1,250,523)),12.1,c("1","250","523")),
  label(detail_x(ticks),12.1,tick_names),label(106.3,detail$y,detail$name,1,7.4),
  label(4,39,"AUPRC",.5,8,"bold",90),label(40.5,7.6,"Assay rank",.5,8,"bold"),
  label(detail_x(.5),7.6,"AUPRC",.5,8,"bold"),
  label(detail_x(baseline),65.7,"Distance to TSS",.5,7.3),
  label(key_x+3.8,2.7,names(palette),0,7)
)
figure <- ggplot() +
  geom_rect(data = zoom, aes(xmin=left, xmax=right, ymin=low, ymax=high),
            fill = NA, colour = muted, linewidth=.25) +
  geom_rect(data = rects, aes(xmin=left, xmax=right, ymin=low, ymax=high, fill=fill)) +
  geom_segment(data = axes, aes(x=x,y=y,xend=xend,yend=yend,colour=colour,linetype=type,linewidth=size)) +
  geom_point(data = assays, aes(x=overview_x(rank),y=overview_y(auprc)),
             colour=ink, size=.76, shape=16, alpha=.52) +
  geom_text(data = labels, aes(x=x,y=y,label=label,hjust=align,size=size/.pt,fontface=face,angle=angle),
            colour=ink,family=font) +
  scale_x_continuous(limits=c(0,width),expand=c(0,0)) +
  scale_y_continuous(limits=c(0,height),expand=c(0,0)) +
  scale_fill_identity() + scale_colour_identity() + scale_linetype_identity() +
  scale_linewidth_identity() + scale_size_identity() +
  coord_fixed() + theme_void(base_family=font) +
  theme(plot.background=element_rect(fill="white",colour=NA))
png <- file.path(out,"figure.png")
pdf <- file.path(out,"figure.pdf")
auth <- Sys.getenv("BIOFIGURE_RENDER_AUTHORIZATION")
if (nzchar(auth)) {
  root <- Sys.getenv("BIOFIGURE_SKILL_ROOT")
  helper <- file.path(root,"scripts","figure_style.R")
  sys.source(helper,envir=environment())
  spec <- file.path(here,"evidence","design-spec.yaml")
  allowed <- unlist(yaml::read_yaml(spec)$text_contract$allowed_text,use.names=FALSE)
  boxes <- data.frame(id=c("data","labels","legend"),x=c(14,72,80),y=c(9,9,67),
                      w=c(53,35,92),h=c(48,48,4.5))
  bf_render_png(figure,png,bf_font(font),allowed,width,height,width,
                c(file,input,helper,spec,file.path(here,"evidence","source-lock.json")),
                boxes=boxes,min_text_pt=7,authorization=auth,skill_root=root,
                publication_size_class="double-column")
} else {
  ggsave(png,figure,width=width,height=height,units="mm",dpi=300,device=ragg::agg_png,bg="white")
}
if (capabilities("aqua")) {
  grDevices::quartz(type="pdf",file=pdf,width=width/25.4,height=height/25.4,family=font,bg="white")
} else {
  grDevices::cairo_pdf(pdf,width=width/25.4,height=height/25.4,family=font,bg="white")
}
tryCatch(print(figure),finally=invisible(grDevices::dev.off()))
