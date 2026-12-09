#!/usr/bin/env Rscript
# Rscript draw_fig4c.R [fig4c-plot-data.csv] [output_directory]
# Rebuild the published display of Nature 2025 Fig. 4c.
library(ggplot2)

script <- grep("^--file=", commandArgs(), value = TRUE)
here <- dirname(normalizePath(sub("^--file=", "", script), mustWork = TRUE))
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 2L) stop("Usage: Rscript draw_fig4c.R [csv] [output_directory]")
csv <- if (length(args) > 0L) args[1] else file.path(here, "fig4c-plot-data.csv")
out <- if (length(args) > 1L) args[2] else here
dir.create(out, recursive = TRUE, showWarnings = FALSE)

font <- "Arial"
faces <- data.frame(weight = c("normal", "bold", "normal"), italic = c(FALSE, FALSE, TRUE))
for (i in seq_len(nrow(faces))) {
  match <- systemfonts::match_fonts(font, weight = faces$weight[i], italic = faces$italic[i])
  if (systemfonts::font_info(path = match$path, index = match$index)$family != font) {
    stop("Install Arial before rendering.")
  }
}
loci <- c("J2", "EJ2", "PLT3", "PLT7")
table <- read.csv(csv, stringsAsFactors = FALSE)
required <- c("column", loci, "branching_events", "frequency", "published_n", "mean", "sd")
if (!all(required %in% names(table)) || anyNA(table[required]) ||
    anyDuplicated(table[c("column", "branching_events")]) || any(table$branching_events < 0) ||
    any(table$frequency <= 0 | table$frequency %% 1 != 0) ||
    any(!unlist(table[loci]) %in% c("W", "H", "M"))) {
  stop("Expected positive frequencies, valid genotype states and nonnegative branching counts.")
}
groups <- unique(table[c("column", loci, "published_n", "mean", "sd")])
groups <- groups[order(groups$column), ]
if (anyDuplicated(groups$column) || !identical(groups$column, seq_len(nrow(groups)))) {
  stop("Each genotype column must have one consistent summary and index.")
}
for (i in groups$column) {
  subset <- table[table$column == i, ]
  expanded <- rep(subset$branching_events, subset$frequency)
  if (!isTRUE(all.equal(mean(expanded), groups$mean[i])) ||
      !isTRUE(all.equal(stats::sd(expanded), groups$sd[i]))) {
    stop("Displayed summary differs from the branching-count frequencies for column ", i)
  }
}

cols <- nrow(groups)
groups$centre <- log1p(groups$mean)
groups$lower <- log1p(pmax(0, groups$mean - groups$sd))
groups$upper <- log1p(groups$mean + groups$sd)
table$plot_y <- log1p(table$branching_events)
tile_y <- c(-.610, -.810, -1.010, -1.210)
states <- data.frame(
  x = rep(groups$column, times = length(loci)), y = rep(tile_y, each = cols),
  state = unlist(groups[loci], use.names = FALSE)
)
gene_labels <- data.frame(
  x = 0, y = tile_y, label = c("<i>J2</i>", "<i>EJ2</i><sup>pro8</sup>", "<i>PLT3</i>", "<i>PLT7</i>")
)
legend <- data.frame(x = 2.0, y = c(3.48, 3.20, 2.92),
                     state = c("W", "H", "M"),
                     label = c("Homozygous WT", "Heterozygous", "Homozygous mutant"))
axis <- data.frame(value = c(0, 1, 2, 3, 4, 5, 7, 10, 20, 30))
axis$y <- log1p(axis$value)

ink <- "#21384D"
stem <- "#244D64"
state_cols <- c(W = "#F5F8FA", H = "#A7C7D8", M = "#294F6A")
tight_label <- grid::unit(rep(0,4), "mm")
p <- ggplot() +
  geom_point(data = table, aes(column, plot_y, size = frequency),
             colour = "#5AABA9", alpha = .70, show.legend = FALSE) +
  scale_size_area(max_size = 3.25) +
  geom_errorbar(data = groups, aes(column, ymin = lower, ymax = upper),
                width = .24, linewidth = .34, colour = stem) +
  geom_point(data = groups, aes(column, centre), shape = 23, size = 2.24,
             fill = stem, colour = "white", stroke = .18) +
  geom_tile(data = states, aes(x, y, fill = state), width = .91, height = .1755,
            colour = "#638091", linewidth = .24, show.legend = FALSE) +
  geom_tile(data = legend, aes(x, y, fill = state), width = .70, height = .137,
            colour = "#638091", linewidth = .27, show.legend = FALSE) +
  scale_fill_manual(values = state_cols) +
  geom_text(data = legend, aes(x = x + .77, y, label = label), hjust = 0,
            size = 7.0 / ggplot2::.pt, family = font, colour = ink) +
  annotate("segment", x = .44, xend = .44, y = -.165, yend = 3.68,
           colour = "#395263", linewidth = .36) +
  annotate("segment", x = .44, xend = cols+.48, y = -.165, yend = -.165,
           colour = "#395263", linewidth = .36) +
  geom_segment(data = axis, aes(x = .03, xend = .44, y = y, yend = y),
               colour = "#395263", linewidth = .28) +
  geom_text(data = axis, aes(x = -.14, y, label = value), family = font, hjust = 1,
            size = 7.0 / ggplot2::.pt, colour = ink) +
  geom_text(data = groups, aes(column, -.335, label = published_n), family = font,
            size = 6.25 / ggplot2::.pt, colour = ink) +
  annotate("text", x = -.14, y = -.335, label = "n", family = font, fontface = "italic",
           hjust = 1, size = 7 / ggplot2::.pt, colour = ink) +
  ggtext::geom_richtext(data = gene_labels, aes(x, y, label = label), hjust = 1,
                       label.padding = tight_label, fill = NA, label.color = NA,
                       family = font, size = 7.0 / ggplot2::.pt, colour = ink) +
  ggtext::geom_richtext(
    data = data.frame(x = (cols+1)/2, y = 3.914,
      label = "<i>plt3 plt7/+</i> × <i>EJ2</i><sup>pro8</sup> <i>j2</i>, season 1 of 4"),
    aes(x, y, label = label), label.padding = tight_label,
    fill = NA, label.color = NA, family = font, size = 8 / ggplot2::.pt, colour = ink
  ) +
  annotate("text", x = -4.1, y = 1.68, label = "Branching events", angle = 90,
           family = font, colour = ink, size = 8 / ggplot2::.pt) +
  annotate("text", x = -4.08, y = 3.905, label = "c", fontface = "bold", family = font,
           colour = ink, size = 9.5 / ggplot2::.pt, hjust = 0) +
  coord_cartesian(xlim = c(-4.8, cols+.54), ylim = c(-1.385,4.075), expand = FALSE) +
  theme_void(base_family = font) +
  theme(plot.background = element_rect(fill = "white", colour = NA),
        plot.margin = margin(7, 7, 6, 7))

width <- 190
height <- 86
ggsave(file.path(out, "figure4c.png"), p, device = ragg::agg_png,
       width = width, height = height, units = "mm", dpi = 300, bg = "white")
pdf <- file.path(out, "figure4c.pdf")
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf, width = width/25.4, height = height/25.4,
                    family = font, bg = "white")
} else {
  grDevices::cairo_pdf(pdf, width = width/25.4, height = height/25.4, family = font, bg = "white")
}
tryCatch(print(p), finally = invisible(grDevices::dev.off()))
