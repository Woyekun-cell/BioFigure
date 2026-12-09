#!/usr/bin/env Rscript
# Visual reconstruction of Chandora et al. (2026), Fig. 2c.
# Author chromosome coordinates and figure-derived encodings are labeled in the input tables.
args <- commandArgs(TRUE)
script <- grep("^--file=", commandArgs(FALSE), value = TRUE)[[1L]]
root <- dirname(normalizePath(sub("^--file=", "", script)))
data_dir <- if (length(args) >= 1L) args[[1L]] else file.path(root, "plot_data")
out_dir <- if (length(args) >= 2L) args[[2L]] else root
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

load_csv <- function(name) read.csv(file.path(data_dir, name), stringsAsFactors = FALSE)
chr <- load_csv("chromosomes.csv")
win <- load_csv("tracks_visual.csv")
bundles <- load_csv("homoeolog_bundles_visual.csv")
keys <- c("A", "B", "C", "G", "H", "I")
read_visual <- function(stem, suffixes = keys) {
    z <- as.matrix(win[paste0(stem, suffixes)])
    stopifnot(all(is.finite(z) & z >= 0 & z <= 1))
    z
}
proportions <- read_visual("composition_visual_")
heights <- read_visual("count_height_visual_")
ltr <- read_visual("ltr_height_visual_", c(keys, "nonspecific"))

k <- match(win$chromosome, chr$chromosome)
stopifnot(nrow(chr) == 53, !anyDuplicated(chr$chromosome), !anyNA(k),
          all(win$end_bp > win$start_bp), all(win$end_bp <= chr$length_bp[k]),
          all(chr$angle_end > chr$angle_start), all(chr$subgenome %in% 1:6),
          all(win$enrichment_color_class %in% 0:6),
          all(abs(rowSums(proportions) - 1) < 1e-4 | rowSums(proportions) == 0),
          all(rowSums(ltr) <= 1.00005),
          setequal(bundles$homeolog_group, seq_len(9)),
          all(bundles$radius_outer > bundles$radius_inner))

scale_per_bp <- (chr$angle_end[k] - chr$angle_start[k]) / chr$length_bp[k]
lo <- chr$angle_start[k] + win$start_bp * scale_per_bp
hi <- chr$angle_start[k] + win$end_bp * scale_per_bp

# BioFigure-derived earth-toned palette, indexed by SG1–SG6.
sub_colors <- c("#CF9D27", "#286B99", "#725096", "#B9503D", "#26877A", "#667888")
bundle_colors <- c("#76AABC", "#C89950", "#75A486", "#A884AA", "#C36D61",
                   "#AC8BC6", "#D6A0A7", "#D49263", "#C2AD57")
ink <- "#202A32"
pale <- "#F2F3F2"
non_specific <- "#9AA2A8"
ref_diameter <- 568.9

x <- function(angle, radius) sin(angle * pi / 180) * radius
y <- function(angle, radius) cos(angle * pi / 180) * radius

tiles <- function(a, b, ri, ro, colors) {
    keep <- which(ro > ri)
    if (!length(keep)) return(invisible(NULL))
    n <- length(a)
    a <- a[keep]
    b <- b[keep]
    ri <- rep_len(ri, n)[keep]
    ro <- rep_len(ro, n)[keep]
    mid <- (a + b) / 2
    points_x <- rbind(x(a, ro), x(mid, ro), x(b, ro), x(b, ri), x(mid, ri), x(a, ri), NA)
    points_y <- rbind(y(a, ro), y(mid, ro), y(b, ro), y(b, ri), y(mid, ri), y(a, ri), NA)
    polygon(as.vector(points_x), as.vector(points_y),
            col = rep_len(colors, n)[keep], border = NA)
}

arc_track <- function(lower, upper, colors) {
    for (i in seq_len(nrow(chr))) {
        a <- seq(chr$angle_start[i], chr$angle_end[i], length.out = 27)
        theta <- c(a, rev(a))
        radius <- rep(c(upper, lower), each = length(a))
        polygon(x(theta, radius), y(theta, radius),
                col = rep_len(colors, nrow(chr))[i], border = NA)
    }
}

stacked <- function(matrix, baseline, span, colors) {
    lower <- rep(baseline, nrow(matrix))
    for (column in seq_len(ncol(matrix))) {
        upper <- lower + span * matrix[, column]
        tiles(lo, hi, lower, upper, colors[column])
        lower <- upper
    }
}

draw_bundles <- function() {
    for (group in seq_along(bundle_colors)) {
        z <- bundles[bundles$homeolog_group == group, ]
        gap <- c(TRUE, diff(z$angle_degrees) > .41)
        for (slice in split(z, cumsum(gap))) {
            if (nrow(slice) >= 2) {
                a <- c(slice$angle_degrees, rev(slice$angle_degrees))
                rad <- c(slice$radius_outer, rev(slice$radius_inner))
                polygon(x(a, rad), y(a, rad), col = bundle_colors[group], border = NA)
            }
        }
    }
}

tangent <- function(theta) {
    drag <- -theta + 360 * round(theta / 360)
    ifelse(drag < -90, drag + 180, ifelse(drag > 90, drag - 180, drag))
}

genome_labels <- function() {
    for (i in seq_len(nrow(chr))) {
        s <- chr[i, ]
        a <- mean(c(s$angle_start, s$angle_end))
        text(x(a, 1.100), y(a, 1.100), s$chromosome,
             srt = tangent(a), col = ink, cex = .83)
        # Major labels are shown at 0 and 40 Mb; the intermediate 20-Mb positions retain ticks.
        marks <- seq(0, s$length_bp - 3e6, by = 20e6)
        tick_angle <- s$angle_start + (s$angle_end - s$angle_start) * marks / s$length_bp
        labelled <- marks %% 40e6 == 0
        segments(x(tick_angle, 1.002), y(tick_angle, 1.002),
                 x(tick_angle, ifelse(labelled, 1.015, 1.010)),
                 y(tick_angle, ifelse(labelled, 1.015, 1.010)), col = ink, lwd = .46)
        for (j in which(labelled)) {
            t <- tick_angle[j]
            text(x(t, 1.041), y(t, 1.041), marks[j] / 1e6,
                 srt = tangent(t), cex = .73, col = ink)
        }
    }
}

draw <- function() {
    par(family = "Arial", mar = rep(0, 4), xaxs = "i", yaxs = "i", lend = 1)
    plot.new()
    plot.window(c(-1.16, 1.16), c(-1.24, 1.15), asp = 1)

    # Chromosome assignment, enrichment, and relative abundance.
    arc_track(550 / ref_diameter, 1, sub_colors[chr$subgenome])
    arc_track(512 / ref_diameter, 546 / ref_diameter, pale)
    tiles(lo, hi, 512 / ref_diameter, rep(546 / ref_diameter, nrow(win)),
          c(pale, sub_colors)[win$enrichment_color_class + 1])
    arc_track(474 / ref_diameter, 507 / ref_diameter, pale)
    stacked(proportions, 474 / ref_diameter, 33 / ref_diameter, sub_colors)

    # Independent count profiles with a common visual height scale.
    bases <- c(434.65, 395.55, 357.7, 319.35, 281.25, 243.3) / ref_diameter
    bar_span <- 34 / ref_diameter
    for (i in seq_along(bases)) {
        base <- bases[i]
        arc_track(base - .0011, base, grDevices::adjustcolor(sub_colors[i], alpha.f = .24))
        tiles(lo, hi, base, base + heights[, i] * bar_span, sub_colors[i])
    }
    stacked(ltr, 198.1 / ref_diameter, 30.9 / ref_diameter, c(sub_colors, non_specific))
    draw_bundles()
    genome_labels()

    legend_x <- seq(-.41, .40, length.out = 6)
    rect(legend_x - .031, -1.174, legend_x - .009, -1.153,
         col = sub_colors, border = NA)
    text(legend_x + .001, -1.164, paste0(keys, "Do"), adj = 0, cex = .83, col = ink)
}

width_mm <- 173
height_mm <- 178
png_path <- file.path(out_dir, "channel-millet-fig2c.png")
ragg::agg_png(png_path, width = width_mm, height = height_mm, units = "mm",
              res = 420, pointsize = 8.6, background = "white")
draw()
invisible(dev.off())

pdf_path <- file.path(out_dir, "channel-millet-fig2c.pdf")
if (Sys.info()[["sysname"]] == "Darwin") {
    quartz(type = "pdf", file = pdf_path, width = width_mm / 25.4, height = height_mm / 25.4,
           family = "Arial", pointsize = 8.6, bg = "white")
} else {
    cairo_pdf(pdf_path, width = width_mm / 25.4, height = height_mm / 25.4,
              family = "Arial", pointsize = 8.6, bg = "white")
}
draw()
invisible(dev.off())
