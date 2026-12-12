# Nugent et al., Nature Methods 2025, Fig. 5g. DOI 10.1038/s41592-025-02702-6.
# Run: Rscript draw.R [plot-data.csv] [output-directory]. Requires ggplot2, ragg,
# systemfonts and an installed Arial face. The CSV holds per-base author counts
# and regions mapped to the author's NCBI MANE GRCh38 v1.3 Ensembl GTF.
# Source: https://github.com/rasilab/nugent_2024/tree/79141480167a3168c1b678ff6b3650ec2b9d3fc5
suppressPackageStartupMessages(library(ggplot2))
args <- commandArgs(trailingOnly = TRUE)
script <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
root <- dirname(script)
input <- if (length(args) >= 1L) args[1] else file.path(root, "plot-data.csv")
out <- if (length(args) >= 2L) args[2] else root
dir.create(out, recursive = TRUE, showWarnings = FALSE)
font <- "Arial"
font_table <- systemfonts::system_fonts()
if (!font %in% font_table$family) stop("Arial font is required.")
d <- read.csv(input, check.names = FALSE)
guides <- c("FLUC", "GCN1", "FLUC", "GCN1")
treatments <- c("DMSO", "DMSO", "HHT", "HHT")
fields <- tolower(paste0("sg", guides, "_", treatments, "_mono"))
stopifnot(all(c("gene","transcript","position_nt","region",fields) %in% names(d)),
          setequal(unique(d$gene), c("JUN","MYC")), !anyNA(d), !anyDuplicated(d[c("gene","position_nt")]))
width_mm <- 136
height_mm <- 62
hue <- c(FLUC="#52667A", GCN1="#BE562D")
ink <- "#27343E"
row_base <- c(46.4,37.35,24.9,15.85)
peak_height <- 6.9
gene_order <- c("JUN","MYC")
window_end <- sapply(gene_order, function(g) max(d$position_nt[d$gene == g & d$region == "CDS"]))
# Identical nt-to-mm scale for both genes and their annotation bars.
scale_nt <- 102 / sum(window_end)
origin <- c(JUN=23, MYC=23 + window_end[[1]]*scale_nt + 7)
tracks <- tick_list <- block_list <- list()
for (gene in gene_order) {
  data <- d[d$gene == gene, ]
  data <- data[order(data$position_nt), ]
  stopifnot(identical(data$position_nt, seq_len(nrow(data))), length(unique(data$transcript)) == 1L)
  visible <- data$region %in% c("5UTR", "CDS")
  stopifnot(all(visible == (data$position_nt <= window_end[[gene]])))
  x <- origin[[gene]] + data$position_nt*scale_nt
  for (j in seq_along(fields)) {
    counts <- data[[fields[j]]]
    stopifnot(all(is.finite(counts) & counts >= 0), max(counts) > 0)
    selected <- visible & counts > 0
    heights <- peak_height * counts[selected] / max(counts)
    tracks[[length(tracks)+1L]] <- data.frame(x=x[selected], bottom=row_base[j],
        top=row_base[j] + heights, colour=unname(hue[guides[j]]))
  }
  ticks <- c(0,800,1600)
  ticks <- ticks[ticks <= window_end[[gene]]]
  tick_list[[gene]] <- data.frame(x=origin[[gene]] + scale_nt*ticks,
                                  label=format(ticks,big.mark=",",trim=TRUE,scientific=FALSE))
  cds_start <- min(data$position_nt[data$region=="CDS"])
  cuts <- origin[[gene]] + scale_nt*c(0,cds_start-.5,window_end[[gene]]+.5)
  block_list[[gene]] <- data.frame(left=head(cuts,-1), right=tail(cuts,-1),
      label=c("5′ UTR","CDS"),fill=c("#ABB5BE","#566876"),text=c(ink,"white"))
}
signal <- do.call(rbind,tracks)
ticks <- do.call(rbind,tick_list)
blocks <- do.call(rbind,block_list)
genes <- data.frame(gene=gene_order,x0=unname(origin),x1=unname(origin+scale_nt*window_end))
baselines <- merge(genes, data.frame(y=row_base))
guide_text <- data.frame(y=row_base+peak_height/2, text=guides, color=unname(hue[guides]))
drug_text <- data.frame(y=c(mean(row_base[1:2]),mean(row_base[3:4]))+peak_height/2,
                        text=c("DMSO","HHT"))
brackets <- data.frame(y0=row_base[c(2,4)]-.15,y1=row_base[c(1,3)]+peak_height)
plot <- ggplot() +
  geom_segment(data=baselines,aes(x=x0,xend=x1,y=y,yend=y),colour="#BBC3CA",linewidth=.12) +
  geom_segment(data=signal,aes(x=x,xend=x,y=bottom,yend=top,colour=colour),linewidth=.235,lineend="butt") +
  geom_segment(data=brackets,aes(x=13.2,xend=13.2,y=y0,yend=y1),colour="#AAB4BA",linewidth=.20) +
  geom_segment(data=ticks,aes(x=x,xend=x,y=15.25,yend=14.5),colour=ink,linewidth=.17) +
  geom_rect(data=blocks,aes(xmin=left,xmax=right,ymin=6.3,ymax=9.45,fill=fill)) +
  geom_text(data=blocks,aes(x=(left+right)/2,y=7.9,label=label,colour=text),family=font,size=6.3/.pt) +
  geom_text(data=genes,aes(x=(x0+x1)/2,y=57,label=gene),family=font,fontface="bold.italic",colour=ink,size=8/.pt) +
  geom_text(data=guide_text,aes(x=18.15,y=y,label=text,colour=color),family=font,size=6.5/.pt) +
  geom_text(data=drug_text,aes(x=12.4,y=y,label=text),family=font,fontface="bold",hjust=1,colour=ink,size=6.5/.pt) +
  geom_text(data=ticks,aes(x=x,y=12.55,label=label),family=font,colour=ink,size=6.5/.pt) +
  annotate("text",x=18.15,y=57,label="sgRNA",family=font,colour=ink,size=6.5/.pt) +
  annotate("text",x=2.2,y=34.5,label="Relative P-site density",angle=90,family=font,colour=ink,size=7/.pt) +
  annotate("text",x=77,y=2.65,label="Transcript position (nt)",family=font,colour=ink,size=7/.pt) +
  scale_colour_identity() + scale_fill_identity() +
  coord_fixed(xlim=c(0,width_mm),ylim=c(0,height_mm),expand=FALSE) +
  theme_void(base_family=font) +
  theme(plot.margin=margin(0,0,0,0),plot.background=element_rect(fill="white",colour=NA))
png <- file.path(out,"figure.png")
pdf <- file.path(out,"figure.pdf")
authorization <- Sys.getenv("BIOFIGURE_RENDER_AUTHORIZATION")
if (nzchar(authorization)) {
  skill <- normalizePath(Sys.getenv("BIOFIGURE_SKILL_ROOT"))
  helper <- file.path(skill,"scripts","figure_style.R")
  sys.source(helper,envir=environment())
  design <- file.path(root,"evidence","design-spec.yaml")
  labels <- unlist(yaml::read_yaml(design)$text_contract$allowed_text,use.names=FALSE)
  boxes <- data.frame(id=c("data","labels","legend"),x=c(23,.2,4.15),y=c(7,7,6.5),
                      w=c(109,3.5,18.3),h=c(40,40,48))
  bf_render_png(plot,png,bf_font(font),labels,width_mm,height_mm,width_mm,
                c(script,normalizePath(input),helper,design,file.path(root,"evidence","source-lock.json")),
                boxes=boxes,heading_authorization="The gene names and shared guide identifier label biological axes.",
                min_text_pt=6.3,authorization=authorization,skill_root=skill,
                publication_size_class="one-and-half-column")
} else {
  ggsave(png,plot,width=width_mm,height=height_mm,units="mm",dpi=300,device=ragg::agg_png,bg="white")
}
if (capabilities("aqua")) {
  grDevices::quartz(type="pdf",file=pdf,width=width_mm/25.4,height=height_mm/25.4,family=font,bg="white")
} else {
  grDevices::cairo_pdf(pdf,width=width_mm/25.4,height=height_mm/25.4,family=font,bg="white")
}
tryCatch(print(plot), finally=invisible(grDevices::dev.off()))
