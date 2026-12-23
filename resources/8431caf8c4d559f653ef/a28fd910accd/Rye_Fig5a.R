# Chen et al., Nature Communications (2026), Fig. 5a. DOI 10.1038/s41467-026-76753-4
# Rscript Rye_Fig5a.R   |   ggplot2 >= 3.5, systemfonts, ragg, Arial
# Author: https://github.com/Wicker-Lab/Rye_centromere_analysis/blob/97acc5caae12c80abfa6eba9c06b5ae72d0de731/Fig_5_a-c_Fig_S23_TE_ageXpos_S25_S28/Figure_5_panels_a_b_c_Figure_S16.R#L6-L97
# Author lines 6-83 run on the original Lo7 v3 inputs. The ID contains the start
# in kb. Use start * 1000 in bp and the same V6 <= 3 Myr filter (7341/7547).
# chromosomes.csv holds sequence lengths and the centromere limits in bp.
# Adapted from the first (Mb) plot. Draw each outline once, and replace the
# device-dependent glyph 108 by a vertical stroke at the exact same start.

# Run with Rscript from any directory. Optional arguments: data directory, output directory.
suppressPackageStartupMessages(library(ggplot2))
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

stem <- "Rye_Fig5a"
w <- 120
h <- 160
make_plot <- function(input) {
  loci <- read_input(input, "copies.csv")
  chrom <- read_input(input, "chromosomes.csv")
  # BioFigure npg-inspired-10, indices 4, 2, 1 and 5.
  pal <- c(Abia="#3C5488", Abigail="#4DBBD5", Cereba="#E64B35", Quinta="#F39B7F")
  order_chr <- paste0(1:7, "R")
  stopifnot(nrow(loci)>0, !anyNA(loci), !anyNA(chrom), !anyDuplicated(loci$copy_id),
            !anyDuplicated(chrom$chromosome), setequal(chrom$chromosome, order_chr),
            setequal(loci$family,names(pal)), all(loci$age_myr >= 0 & loci$age_myr <= 3),
            all(is.finite(loci$start_bp)), all(loci$chromosome %in% order_chr),
            all(chrom$centromere_start_bp >= 0 & chrom$centromere_start_bp < chrom$centromere_end_bp),
            all(chrom$centromere_end_bp <= chrom$length_bp), all(chrom$length_bp <= 1.2e9))
  chrom <- chrom[match(order_chr,chrom$chromosome),]
  chrom$lane <- 7:1
  ref <- match(loci$chromosome, chrom$chromosome)
  stopifnot(all(loci$start_bp >= 0 & loci$start_bp < chrom$length_bp[ref]))
  loci$lane <- chrom$lane[ref]
  loci$family <- factor(loci$family, levels = names(pal))
  loci <- loci[order(loci$family,loci$lane,loci$start_bp,loci$copy_id),]
  key <- function(data, params, size) {
    cent <- identical(as.character(data$colour), "#202933")
    grid::rectGrob(width=grid::unit(3,"mm"),height=grid::unit(if (cent) .55 else 3,"mm"),
                   gp=grid::gpar(fill=data$colour,col=if (cent) NA else "#48555B",lwd=.32))
  }
  ggplot() +
    geom_segment(data=loci,aes(x=start_bp/1e6,xend=start_bp/1e6,
                             y=lane-.304,yend=lane+.304,colour=family),
                 alpha=.4,linewidth=.124,lineend="butt",show.legend=TRUE,key_glyph=key) +
    geom_rect(data=chrom,aes(xmin=0,xmax=length_bp/1e6,ymin=lane-.325,ymax=lane+.325),
              fill=NA,colour="#394650",linewidth=.142) +
    geom_rect(data=chrom,aes(xmin=centromere_start_bp/1e6,xmax=centromere_end_bp/1e6,
                              ymin=lane+.391,ymax=lane+.481),fill="#202933") +
    facet_grid(family~.) +
    scale_colour_manual(values=c(pal,Centromere="#202933"),
       limits=c(names(pal),"Centromere"),labels=c(paste0("RLG_",names(pal)),"Centromere"),
       drop=FALSE, guide=guide_legend(nrow=1,override.aes=list(alpha=1))) +
    scale_x_continuous("Position (Mb)",limits=c(-42,1200),breaks=seq(0,1200,100),
                       labels=as.character(seq(0,1200,100)),expand=c(0,0)) +
    scale_y_continuous(NULL,limits=c(.49,7.54),breaks=1:7,labels=rev(order_chr),expand=c(0,0)) +
    theme_classic(base_size=8,base_family=font) +
    theme(text=element_text(family=font,colour=ink), strip.text=element_blank(),
      strip.background=element_blank(), legend.position="top",legend.title=element_blank(),
      legend.text=element_text(family=font,size=7,colour=ink,margin=margin(l=.85,unit="mm")),
      legend.key.size=grid::unit(3,"mm"),legend.key.spacing.x=grid::unit(3,"mm"),
      legend.margin=margin(0,0,0,0),legend.box.spacing=grid::unit(2.6,"mm"),
      panel.spacing.y=grid::unit(2.1,"mm"),axis.title.x=element_text(size=8,margin=margin(t=1.3,unit="mm")),
      axis.text=element_text(size=8,colour=ink),axis.text.x=element_text(margin=margin(t=.85,unit="mm")),
      axis.text.y=element_text(margin=margin(r=.85,unit="mm")),
      axis.ticks.length=grid::unit(.85,"mm"),axis.ticks=element_line(linewidth=.15,colour=ink),
      axis.line=element_line(linewidth=.17,colour=ink),plot.margin=margin(3,5,2.8,3,"mm"))
}

if (sys.nframe() == 0L) {
  opt <- commandArgs(TRUE)
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
  input <- if (length(opt)) opt[1] else dirname(normalizePath(script))
  out <- if (length(opt) > 1) opt[2] else input
  if (!dir.exists(out)) dir.create(out, recursive = TRUE)
  p <- make_plot(input)
  ragg::agg_png(file.path(out, paste0(stem, ".png")), width = w, height = h,
                units = "mm", res = 600, background = "white")
  print(p)
  invisible(dev.off())
  export_pdf(p, file.path(out, paste0(stem, ".pdf")))
}
