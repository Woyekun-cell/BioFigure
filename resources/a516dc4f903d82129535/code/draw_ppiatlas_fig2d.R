#!/usr/bin/env Rscript
# Nature Biotechnology Fig. 2d, upper panel (10.1038/s41587-025-02659-z).
# Draw the author's Fig2d - i counts on their original radial log10 scale.
# Usage: Rscript draw_ppiatlas_fig2d.R [output-directory]
suppressPackageStartupMessages(library(ggplot2))

script <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1]))
input <- file.path(dirname(script), "ppiatlas-fig2d-tissue-counts.csv")
args <- commandArgs(trailingOnly = TRUE)
out <- if (length(args)) args[[1]] else dirname(script)
dir.create(out, recursive = TRUE, showWarnings = FALSE)

d <- read.csv(input)
stopifnot(nrow(d) == 11L, !anyDuplicated(d$tissue), !is.unsorted(d$quantified_pairs),
          all(d$confident_pairs > 1e4 & d$confident_pairs <= d$likely_pairs &
                d$likely_pairs <= d$quantified_pairs & d$quantified_pairs <= 1e8))

family <- "Arial"
width <- 136
height <- 140
dpi <- 300
ink <- "#30343B"
palette <- c(quantified_pairs = "#E3E8ED", likely_pairs = "#68AED4", confident_pairs = "#1B5961")
half_sector <- pi / 12
sector_angle <- (165 + 30 * (seq_len(nrow(d)) - 1)) * pi / 180

# Radius is log10(count)/8. Truncation at log10(count)=4 leaves the central hole.
polar <- function(angle, radius) data.frame(x = radius * cos(angle), y = radius * sin(angle))
sector_layer <- function(column) {
  polygons <- lapply(seq_len(nrow(d)), function(i) {
    angle <- seq(sector_angle[i] - half_sector, sector_angle[i] + half_sector, length.out = 101)
    outer <- polar(angle, log10(d[i, column]) / 8)
    inner <- polar(rev(angle), 0.5)
    points <- rbind(outer, inner)
    points$sector <- i
    points
  })
  geom_polygon(data = do.call(rbind, polygons), aes(x, y, group = sector),
               fill = palette[[column]], colour = NA)
}

p <- ggplot() + lapply(names(palette), sector_layer)

circle <- seq(0, 2 * pi, length.out = 721)
ring_guides <- do.call(rbind, lapply(5:7, function(tick) {
  data.frame(polar(circle, tick / 8), tick = tick)
}))
edges <- do.call(rbind, lapply(c(4, 8), function(tick) {
  data.frame(polar(circle, tick / 8), tick = tick)
}))
dividers <- sector_angle[1] - half_sector + (0:11) * 2 * half_sector
spokes <- data.frame(polar(dividers, 0.5), xend = cos(dividers), yend = sin(dividers))

# Use the unfilled sector for labels of the concentric log10 guides.
tick_labels <- data.frame(polar(139 * pi / 180, (4:8) / 8 + 0.048), exponent = as.character(4:8))
tissue_text <- data.frame(polar(sector_angle, 1.072),
                          label = paste0(toupper(substr(d$tissue, 1, 1)), substring(d$tissue, 2)),
                          angle = ((sector_angle * 180 / pi) %% 180) - 90)
legend <- data.frame(x = c(-1.02, -0.28, 0.43), y = -1.252, fill = unname(palette),
                     label = c("Quantified\n(all)", "Likely\n(>0.5)", "Confident\n(>0.8)"))

p <- p +
  geom_segment(data = spokes, aes(x, y, xend = xend, yend = yend),
               colour = "#788991", alpha = 0.44, linewidth = 0.30, lineend = "round") +
  geom_path(data = ring_guides, aes(x, y, group = tick),
            colour = "#788991", alpha = 0.45, linewidth = 0.28) +
  geom_path(data = edges, aes(x, y, group = tick), colour = ink, linewidth = 0.49) +
  geom_text(data = tick_labels, aes(x - 0.017, y), label = "10",
            family = family, colour = ink, size = 3.1) +
  geom_text(data = tick_labels, aes(x + 0.031, y + 0.018, label = exponent),
            family = family, colour = ink, size = 2.69) +
  geom_text(data = tissue_text, aes(x, y, label = label, angle = angle),
            family = family, colour = ink, size = 3.45) +
  annotate("text", x = -1.126, y = 0.845, label = "Number of\nprotein\npairs",
           hjust = 0, vjust = 0.9, lineheight = 0.98, family = family, colour = ink, size = 3.45) +
  annotate("text", x = 0, y = 0, label = "Protein\nassociation\natlas",
           lineheight = 1.02, family = family, colour = ink, size = 4.15) +
  geom_tile(data = legend, aes(x, y, fill = fill),
            width = 0.082, height = 0.082, linewidth = 0.19, colour = "#737E87") +
  scale_fill_identity() +
  geom_text(data = legend, aes(x + 0.087, y, label = label), hjust = 0,
            lineheight = 0.99, family = family, colour = ink, size = 3.25) +
  coord_fixed(xlim = c(-1.198, 1.198), ylim = c(-1.368, 1.126), expand = FALSE) +
  theme_void(base_family = family) +
  theme(plot.margin = margin(3, 3, 3, 3, unit = "mm"),
        plot.background = element_rect(fill = "white", colour = NA))

stem <- file.path(out, "ppiatlas-fig2d")
png <- paste0(stem, ".png")
pdf <- paste0(stem, ".pdf")
runtime <- Sys.getenv("BIOFIGURE_ROOT")
design <- Sys.getenv("BIOFIGURE_DESIGN_SPEC")
authorization <- Sys.getenv("BIOFIGURE_RENDER_AUTH")
if (nzchar(authorization)) {
  stopifnot(nzchar(runtime), nzchar(design))
  helper <- file.path(runtime, "scripts/figure_style.R")
  source(helper)
  spec <- yaml::read_yaml(design)
  boxes <- data.frame(id = c("data", "labels", "legend"), x = c(13, 3, 12),
                      y = c(14, 12, 5), w = c(109, 130, 111), h = c(110, 124, 10))
  bf_render_png(p, png, bf_font(family), unlist(spec$text_contract$allowed_text),
                width, height, width, source_files = c(design, script, helper, normalizePath(input)),
                boxes = boxes, allowed_pairs = c("data:labels", "labels:legend", "data:legend"),
                dpi = dpi, min_text_pt = 7.5, authorization = authorization, skill_root = runtime,
                publication_size_class = "one-and-half-column")
} else {
  ggsave(png, plot = p, device = ragg::agg_png, width = width, height = height,
         units = "mm", dpi = dpi, bg = "white")
}
grDevices::quartz(type = "pdf", file = pdf, width = width / 25.4, height = height / 25.4,
                 family = family, bg = "white")
print(p)
invisible(dev.off())
