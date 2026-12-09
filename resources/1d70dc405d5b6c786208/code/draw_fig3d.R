#!/usr/bin/env Rscript
# Fig. 3d, Li et al., Nature Genetics 56, 2562–2573.
# See evidence/provenance.json for which measurements come from the publication image.
argv <- commandArgs(trailingOnly = TRUE)
file_arg <- grep("^--file=", commandArgs(FALSE), value = TRUE)
home <- dirname(normalizePath(sub("^--file=", "", file_arg[[1]])))
data_dir <- if (length(argv) >= 1L) argv[[1]] else file.path(home, "plot_data")
out_dir <- if (length(argv) >= 2L) argv[[2]] else home
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

read_inputs <- function(file) {
    read.csv(file.path(data_dir, file), check.names = FALSE, stringsAsFactors = FALSE)
}

chr <- read_inputs("chromosomes.csv")
tracks <- read_inputs("genome_tracks.csv")
heat <- read_inputs("accession_heatmap.csv")
hot <- read_inputs("sv_hotspots.csv")
stopifnot(
    nrow(chr) == 26L, !anyDuplicated(chr$chromosome),
    all(chr$angle_end > chr$angle_start), all(chr$extent_bp > 0),
    all(chr$direction %in% c(-1, 1)),
    all(tracks$gene_span_fraction >= 0 & tracks$gene_span_fraction <= 1),
    all(tracks$syn_coverage_fraction >= 0 & tracks$syn_coverage_fraction <= 1),
    all(tracks$te_color_class_from_figure %in% 1:8),
    all(heat$window_color_class_from_figure %in% 1:10)
)

prepare_intervals <- function(table) {
    i <- match(table$chromosome, chr$chromosome)
    stopifnot(!anyNA(i), all(table$start_bp >= 0),
              all(table$end_bp > table$start_bp), all(table$end_bp <= chr$extent_bp[i]))
    origin <- ifelse(chr$direction[i] == 1, chr$angle_start[i], chr$angle_end[i])
    rate <- chr$direction[i] * (chr$angle_end[i] - chr$angle_start[i]) / chr$extent_bp[i]
    a0 <- origin + table$start_bp * rate
    a1 <- origin + table$end_bp * rate
    table$theta_lo <- pmin(a0, a1)
    table$theta_hi <- pmax(a0, a1)
    table
}

tracks <- prepare_intervals(tracks)
heat <- prepare_intervals(heat)
hot <- prepare_intervals(hot)
stopifnot(!anyDuplicated(tracks[c("chromosome", "start_bp")]))
heat_key <- paste(heat$chromosome, heat$start_bp, heat$end_bp)
track_key <- paste(tracks$chromosome, tracks$start_bp, tracks$end_bp)
stopifnot(all(heat_key %in% track_key),
          !anyDuplicated(paste(heat_key, heat$accession)),
          length(unique(heat$accession)) == 48L)

# BioFigure light peach and mint families with dark anchors for narrow tracks.
# The accession diverging scale is centered on the two neutral visual classes.
gene_scale <- c("#FFF4EB", "#F7CEB5", "#DB8A61", "#A94F37", "#6F261D")
te_scale <- c("#ECF7F3", "#D8EEE5", "#BDE2D5", "#93CCBA", "#61AC9A", "#358B7C", "#1D685F", "#124941")
length_scale <- c("#7E311A", "#A94C27", "#C87249", "#DC9D79", "#EFD4C3",
                  "#D7E5E9", "#A7C7CF", "#72A0AD", "#497685", "#254B5A")
syn_color <- "#148970"
sv_color <- "#335385"
scaled_color <- "#824468"
hot_color <- "#C35386"
ink <- "#1D282F"
grey_a2 <- "#DCD8CE"
grey_at <- "#BAC7CF"

radians <- function(deg) deg * pi / 180
point_x <- function(deg, r) r * sin(radians(deg))
point_y <- function(deg, r) r * cos(radians(deg))

# Several short vertices per sector keep arcs vector and clean at print size.
annuli <- function(lo, hi, ri, ro, fill) {
    n <- length(lo)
    if (!n) return(invisible(NULL))
    ri <- rep_len(ri, n)
    ro <- rep_len(ro, n)
    fill <- rep_len(fill, n)
    mid <- (lo + hi) / 2
    x <- rbind(point_x(lo, ro), point_x(mid, ro), point_x(hi, ro),
               point_x(hi, ri), point_x(mid, ri), point_x(lo, ri), NA_real_)
    y <- rbind(point_y(lo, ro), point_y(mid, ro), point_y(hi, ro),
               point_y(hi, ri), point_y(mid, ri), point_y(lo, ri), NA_real_)
    polygon(as.vector(x), as.vector(y), col = fill, border = NA)
}

outer_wedge <- function(lo, hi, inner, outer, fill) {
    a <- seq(lo, hi, length.out = 34)
    theta <- c(a, rev(a))
    radius <- rep(c(outer, inner), each = length(a))
    polygon(point_x(theta, radius), point_y(theta, radius), col = fill,
            border = "#53606A", lwd = 0.57)
}

bars <- function(x, bottom, top, values, color) {
    visible <- is.finite(values) & values > 0
    annuli(x$theta_lo[visible], x$theta_hi[visible], bottom,
           bottom + (top - bottom) * pmin(1, values[visible]), color)
}

tangent <- function(angle) {
    orientation <- -angle + 360 * round(angle / 360)
    ifelse(orientation < -90, orientation + 180,
           ifelse(orientation > 90, orientation - 180, orientation))
}

position_ticks <- function() {
    tick_tables <- lapply(seq_len(nrow(chr)), function(i) {
        s <- chr[i, ]
        mb <- seq(0, s$extent_bp - 5e6, by = 40e6) / 1e6
        arc <- s$angle_end - s$angle_start
        offset <- arc * mb * 1e6 / s$extent_bp
        angle <- if (s$direction == 1) s$angle_start + offset else s$angle_end - offset
        data.frame(angle, mb)
    })
    all_ticks <- do.call(rbind, tick_tables)
    # Preserve the origins. Suppress terminal labels that collide across sector gaps.
    origins <- all_ticks$angle[all_ticks$mb == 0]
    distance_to_origin <- vapply(all_ticks$angle, function(a) {
        min(abs((a - origins + 180) %% 360 - 180))
    }, numeric(1))
    all_ticks[all_ticks$mb == 0 | distance_to_origin >= 2.5, ]
}

swatches <- function(x1, x2, y, colors, h = .025) {
    xx <- seq(x1, x2, length.out = length(colors) + 1L)
    rect(head(xx, -1L), y - h / 2, tail(xx, -1L), y + h / 2, col = colors, border = NA)
}

centre_legend <- function() {
    labels <- c("Gene density", "TE density", "SYN ratio", "SV diversity",
                "Scaled SV diversity", "SV hotspot", "Window length ratio")
    y <- seq(.132, -.126, length.out = length(labels))
    text(.025, y, labels, adj = 1, cex = .87, col = ink)
    swatches(.049, .176, y[1], gene_scale)
    swatches(.049, .176, y[2], te_scale)
    for (i in 3:5) {
        co <- c(syn_color, sv_color, scaled_color)[i - 2]
        rect(.049, y[i] - .012, .069, y[i] + .012, col = co, border = NA)
        text(.083, y[i], c("0–1", "0–0.5", "0–0.5")[i - 2],
             adj = 0, cex = .75, col = ink)
    }
    rect(.049, y[6] - .012, .073, y[6] + .012, col = hot_color, border = NA)
    swatches(.049, .176, y[7], length_scale, h = .019)
    text(c(.049, .113, .176), y[7] - .030, c("0.9", "1.0", "1.1"), cex = .73, col = ink)
}

draw <- function() {
    par(family = "Arial", mar = rep(0, 4), xaxs = "i", yaxs = "i", lend = 1)
    plot.new()
    plot.window(c(-1.135, 1.135), c(-1.11, 1.15), asp = 1)
    for (i in seq_len(nrow(chr))) {
        s <- chr[i, ]
        outer_wedge(s$angle_start, s$angle_end, .985, 1.008,
                    if (s$genome == "A2") grey_a2 else grey_at)
        angle <- mean(c(s$angle_start, s$angle_end))
        text(point_x(angle, .997), point_y(angle, .997), s$label,
             srt = tangent(angle), cex = .79, col = ink)
    }
    tick <- position_ticks()
    segments(point_x(tick$angle, 1.010), point_y(tick$angle, 1.010),
             point_x(tick$angle, 1.021), point_y(tick$angle, 1.021),
             col = "#53606A", lwd = .47)
    for (i in seq_len(nrow(tick))) {
        a <- tick$angle[i]
        text(point_x(a, 1.043), point_y(a, 1.043), tick$mb[i],
             srt = tangent(a), cex = .74, col = ink)
    }
    gene_ramp <- grDevices::colorRampPalette(gene_scale)(101)
    gene_class <- 1L + round(pmin(1, tracks$gene_span_fraction / .1) * 100)
    annuli(tracks$theta_lo, tracks$theta_hi, .936, .971, gene_ramp[gene_class])
    annuli(tracks$theta_lo, tracks$theta_hi, .891, .925,
           te_scale[tracks$te_color_class_from_figure])
    bars(tracks, .837, .877, tracks$syn_coverage_fraction, syn_color)
    bars(tracks, .787, .826, tracks$sv_height_fraction_from_figure, sv_color)
    bars(tracks, .739, .776, tracks$scaled_sv_height_fraction_from_figure, scaled_color)
    annuli(hot$theta_lo, hot$theta_hi, .698, .712, hot_color)
    annuli(heat$theta_lo, heat$theta_hi, heat$r0, heat$r1,
           length_scale[heat$window_color_class_from_figure])

    text(.009, c(.952, .902, .853, .804, .755, .715, .674),
         c("I", "II", "III", "IV", "V", "VI", "VII"), cex = .76, col = ink)
    labels <- unique(heat[c("group", "r0", "r1")])
    for (g in c("W", "C", "D")) {
        local <- labels[labels$group == g, ]
        x <- if (g == "D") .029 else -.018
        a <- min(local$r0) + .005
        b <- max(local$r1) - .006
        m <- mean(c(a, b))
        segments(x, a, x, m - .022, col = "#65737C", lwd = .54)
        segments(x, m + .022, x, b, col = "#65737C", lwd = .54)
        text(x, m, g, cex = .76, col = ink)
    }
    text(c(-.115, .135), c(1.085, 1.085), c("At", "A2"), cex = 1.01, font = 2, col = ink)
    centre_legend()
}

size_in <- 170 / 25.4
ragg::agg_png(file.path(out_dir, "cotton-fig3d.png"), width = 170, height = 170,
              units = "mm", res = 420, pointsize = 8.25, background = "white")
draw()
invisible(dev.off())

pdf_path <- file.path(out_dir, "cotton-fig3d.pdf")
if (Sys.info()[["sysname"]] == "Darwin") {
    quartz(type = "pdf", file = pdf_path, width = size_in, height = size_in,
           family = "Arial", pointsize = 8.25, bg = "white")
} else {
    cairo_pdf(pdf_path, width = size_in, height = size_in, family = "Arial",
              pointsize = 8.25, bg = "white")
}
draw()
invisible(dev.off())
