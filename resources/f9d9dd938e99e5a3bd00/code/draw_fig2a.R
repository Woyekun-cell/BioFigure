#!/usr/bin/env Rscript
# Nature Communications, doi:10.1038/s41467-026-80284-3, Fig. 2a.
# Run: Rscript draw_fig2a.R [plot_data_directory] [output_directory]
suppressPackageStartupMessages(library(circlize))
args <- commandArgs(trailingOnly = TRUE)
flag <- grep("^--file=", commandArgs(FALSE), value = TRUE)[[1L]]
base <- dirname(normalizePath(sub("^--file=", "", flag)))
data_dir <- if (length(args) >= 1L) args[[1L]] else file.path(base, "plot_data")
out_dir <- if (length(args) >= 2L) args[[2L]] else base
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

read_table <- function(name) read.csv(file.path(data_dir, name), stringsAsFactors = FALSE)
chromosomes <- read_table("chromosomes.csv")
tracks <- read_table("genome_tracks.csv")
links <- read_table("synteny_links.csv")
limits <- setNames(chromosomes$end_bp, chromosomes$chromosome)
labels <- setNames(chromosomes$label, chromosomes$chromosome)
stopifnot(
    nrow(chromosomes) == 15, !anyDuplicated(chromosomes$chromosome),
    nrow(tracks) == 14235, nrow(links) == 175,
    all(tracks$start_bp >= 0 & tracks$end_bp > tracks$start_bp),
    all(tracks$end_bp <= limits[tracks$chromosome]),
    all(tracks$gene_count >= 0 & tracks$gene_count <= 16),
    all(tracks$gc_fraction >= .28 & tracks$gc_fraction <= .64),
    all(tracks$repeat_fraction >= 0 & tracks$repeat_fraction <= 1),
    all(pmax(links$source_start_bp, links$source_end_bp) <= limits[links$source_chromosome]),
    all(pmax(links$target_start_bp, links$target_end_bp) <= limits[links$target_chromosome])
)
tracks_by_chr <- split(tracks, tracks$chromosome)

violet <- "#725096"
sea_blue <- "#286B99"
teal <- "#26877A"
ink <- "#202A32"
repeat_colors <- colorRampPalette(c("#F3F8F5", "#C8E4DB", "#7EBDAF", teal))(101)

draw_histogram <- function(column, y_limits, height, gap, fill, background) {
    circos.trackPlotRegion(
        ylim = y_limits, track.height = height, track.margin = c(0, gap), bg.border = NA,
        panel.fun = function(x, y) {
            chr <- CELL_META$sector.index
            tab <- tracks_by_chr[[chr]]
            cuts <- y_limits[1] + diff(y_limits) * c(0, .33, .66, 1)
            for (j in seq_along(background)) {
                circos.rect(0, cuts[j], limits[[chr]], cuts[j + 1], col = background[j], border = NA)
            }
            step_x <- as.vector(rbind(tab$start_bp, tab$end_bp))
            step_y <- rep(tab[[column]], each = 2)
            circos.lines(step_x, step_y, area = TRUE, baseline = y_limits[1],
                         col = fill, border = NA, straight = TRUE)
        }
    )
}

draw_figure <- function() {
    circos.clear()
    on.exit(circos.clear(), add = TRUE)
    par(family = "Arial", mar = rep(0, 4), xaxs = "i", yaxs = "i", fg = ink)
    circos.par(start.degree = 90, gap.after = c(rep(1.15, 14), 12.5),
               track.margin = c(0, 0), cell.padding = c(0, 0, 0, 0),
               canvas.xlim = c(-1.15, 1.15), canvas.ylim = c(-1.14, 1.14),
               points.overflow.warning = FALSE, unit.circle.segments = 680)
    sectors <- factor(chromosomes$chromosome, levels = chromosomes$chromosome)
    circos.initialize(sectors, xlim = cbind(chromosomes$start_bp, chromosomes$end_bp))
    circos.trackPlotRegion(
        ylim = c(0, 1), track.height = .024, bg.col = violet, bg.border = NA,
        panel.fun = function(x, y) {
            chr <- CELL_META$sector.index
            width <- limits[[chr]]
            at <- seq(0, width - 1.5e6, by = if (width < 20e6) 5e6 else 10e6)
            circos.axis(h = "top", major.at = at, labels = at / 1e6,
                        labels.cex = .76, labels.facing = "clockwise", minor.ticks = 1,
                        major.tick.length = mm_y(1.15), lwd = .68, labels.col = ink, col = ink)
            circos.text(width / 2, 4.15, labels[[chr]], facing = "outside",
                        niceFacing = TRUE, cex = .95, font = 2, col = ink)
        }
    )
    draw_histogram("gene_count", c(0, 16), height = .089, gap = .033,
                   fill = grDevices::adjustcolor(violet, alpha.f = .81),
                   background = c("#F6F3F8", "#EFEBF4", "#E5DEEE"))
    draw_histogram("gc_fraction", c(.28, .64), height = .088, gap = .036,
                   fill = grDevices::adjustcolor(sea_blue, alpha.f = .86),
                   background = c("#F1F7F9", "#E5F0F5", "#D7E7F0"))
    circos.trackPlotRegion(
        ylim = c(0, 1), track.height = .104, track.margin = c(0, .029), bg.border = NA,
        panel.fun = function(x, y) {
            tab <- tracks_by_chr[[CELL_META$sector.index]]
            cols <- repeat_colors[1L + round(tab$repeat_fraction * 100)]
            circos.rect(tab$start_bp, 0, tab$end_bp, 1, col = cols, border = NA)
        }
    )

    # Render wider links first so narrow links remain visible.
    span <- abs(links$source_end_bp - links$source_start_bp) +
        abs(links$target_end_bp - links$target_start_bp)
    for (i in order(span, decreasing = TRUE)) {
        row <- links[i, ]
        a <- sort(c(row$source_start_bp, row$source_end_bp))
        b <- sort(c(row$target_start_bp, row$target_end_bp))
        # The worksheet retains the input order for reverse matches.
        # The visible ribbons represent interval membership without arrowheads or twists.
        circos.link(row$source_chromosome, a, row$target_chromosome, b, rou = .567,
                    h.ratio = .58, col = grDevices::adjustcolor(sea_blue, alpha.f = .46),
                    border = NA)
    }
    text(-.045, c(.994, .889, .768, .645, .536), labels = seq_len(5),
         cex = .87, col = ink, font = 2)
}

width_mm <- 180
height_mm <- 170
ragg::agg_png(file.path(out_dir, "salvia-fig2a.png"), width = width_mm,
              height = height_mm, units = "mm", res = 420,
              pointsize = 8.6, background = "white")
draw_figure()
invisible(dev.off())

pdf_path <- file.path(out_dir, "salvia-fig2a.pdf")
if (Sys.info()[["sysname"]] == "Darwin") {
    quartz(type = "pdf", file = pdf_path, width = width_mm / 25.4,
           height = height_mm / 25.4, family = "Arial", pointsize = 8.6, bg = "white")
} else {
    cairo_pdf(pdf_path, width = width_mm / 25.4, height = height_mm / 25.4,
              family = "Arial", pointsize = 8.6, bg = "white")
}
draw_figure()
invisible(dev.off())
