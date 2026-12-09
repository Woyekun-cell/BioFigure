#!/usr/bin/env Rscript
# Rebuild Lu et al. (Nature Communications, 2026), Fig. 3a, from plotted AUROCs.
# Usage: Rscript draw_fig3a.R [figure3a-plot-data.csv] [output_directory]
library(ggplot2)

script_arg <- grep("^--file=", commandArgs(), value = TRUE)
script <- normalizePath(sub("^--file=", "", script_arg), mustWork = TRUE)
here <- dirname(script)
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 2) stop("Usage: Rscript draw_fig3a.R [csv] [output_directory]")
csv <- if (length(args) >= 1) args[1] else file.path(here, "figure3a-plot-data.csv")
out_dir <- if (length(args) == 2) args[2] else here
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

font <- "Arial"
for (weight in c("normal", "bold")) {
  face <- systemfonts::match_fonts(font, weight = weight)
  if (systemfonts::font_info(path = face$path, index = face$index)$family != font) {
    stop("Install Arial Regular and Bold before rendering.")
  }
}

box_colours <- c(
  "GPN-Star" = "#31BCAF", "GPN-MSA" = "#758FD4", "PhyloP" = "#7A7A7A",
  "Evo2 40B" = "#D94A48", "Evo2 7B" = "#EF7079", "PhyloGPN" = "#E3944B",
  "NTv3-pre LLR" = "#69B4E4", "NTv3-post log2FC" = "#875CAD",
  "AlphaGenome" = "#8FCB3F", "DNABERT2" = "#9F3C51"
)
subgroups <- c(
  "Missense", "Missense & Intron (Non-splice)", "Missense & 3'UTR", "Stop gain",
  "Start loss", "Stop loss", "Synonymous", "Noncoding", "Intron (Non-splice)",
  "Splice", "5' UTR", "3' UTR", "RNA gene"
)
subgroup_colours <- rep(
  c("#4477AA", "#EE6677", "#228833", "#CCBB44", "#66CCEE", "#AA3377", "#AAAAAA"),
  length.out = length(subgroups)
)
subgroup_shapes <- setNames(c(21, 22, 24, 23, 25, 3, 4, 0, 5, 2, 8, 1, 6), subgroups)
point_edge <- setNames(ifelse(seq_along(subgroups) <= 5, "#FFFFFF", subgroup_colours), subgroups)
point_fill <- setNames(subgroup_colours, subgroups)
point_stroke <- setNames(ifelse(seq_along(subgroups) <= 5, 0.26, 0.48), subgroups)

data <- read.csv(csv, stringsAsFactors = FALSE)
key <- c("model", "subgroup_display")
if (!all(c(key, "AUROC") %in% names(data)) || !nrow(data) || anyNA(data[key]) ||
    anyDuplicated(data[key]) || !is.numeric(data$AUROC) ||
    any(!is.finite(data$AUROC) | data$AUROC < 0 | data$AUROC > 1)) {
  stop("Expected one finite AUROC in [0, 1] per unique model and subgroup.")
}
if (any(!data$model %in% names(box_colours)) || any(!data$subgroup_display %in% subgroups)) {
  stop("Unknown model or subgroup. Check the labels and corresponding style keys.")
}
data$subgroup_display <- factor(data$subgroup_display, levels = subgroups)

# The author used min–max whiskers and linear quartiles across subgroups.
by_model <- split(data$AUROC, data$model)
boxes <- as.data.frame(t(vapply(by_model, quantile, numeric(5),
                              probs = c(0, .25, .5, .75, 1), type = 7, names = FALSE)))
names(boxes) <- c("min", "q1", "median", "q3", "max")
boxes$model <- rownames(boxes)
boxes <- boxes[order(-boxes$median, match(boxes$model, names(box_colours))), ]
boxes$y <- rev(seq_len(nrow(boxes)))

# Place nearby marks in different vertical lanes without changing AUROC.
lane_offsets <- function(x) {
  lanes <- c(0, .22, -.22, .39, -.39)
  offsets <- numeric(length(x))
  last_x <- rep(-Inf, length(lanes))
  for (i in order(x)) {
    free <- which(x[i] - last_x >= .020)
    lane <- if (length(free)) free[1] else which.min(last_x)
    offsets[i] <- lanes[lane]
    last_x[lane] <- x[i]
  }
  offsets
}
data <- data[order(data$model, data$subgroup_display), ]
data$y <- boxes$y[match(data$model, boxes$model)] +
  ave(data$AUROC, data$model, FUN = lane_offsets)
point_key <- as.character(data$subgroup_display)
shown <- subgroups[subgroups %in% point_key]

whiskers <- rbind(
  data.frame(x = boxes$min, end = boxes$q1, y = boxes$y),
  data.frame(x = boxes$q3, end = boxes$max, y = boxes$y)
)
caps <- data.frame(x = c(boxes$min, boxes$max), y = rep(boxes$y, 2))
x_breaks <- seq(.3, 1, by = .1)
x_min <- min(.25, min(data$AUROC) - .025)

plot <- ggplot() +
  geom_vline(xintercept = .5, colour = "#A5ACB3", linetype = "dotted", linewidth = .36) +
  geom_segment(data = whiskers, aes(x, y, xend = end, yend = y),
               colour = "#66717A", linewidth = .32) +
  geom_segment(data = caps, aes(x, y - .135, xend = x, yend = y + .135),
               colour = "#66717A", linewidth = .32) +
  geom_rect(data = boxes, aes(xmin = q1, xmax = q3, ymin = y - .26, ymax = y + .26),
            fill = unname(box_colours[boxes$model]), colour = NA, alpha = .32) +
  geom_segment(data = boxes, aes(median, y - .26, xend = median, yend = y + .26),
               colour = "#171B20", linewidth = .50) +
  geom_point(data = data, aes(AUROC, y, shape = subgroup_display),
             colour = unname(point_edge[point_key]), fill = unname(point_fill[point_key]),
             stroke = unname(point_stroke[point_key]), size = 1.56) +
  scale_shape_manual(
    name = "Variant-type subgroup", values = subgroup_shapes, breaks = shown,
    guide = guide_legend(ncol = 3, byrow = TRUE, theme = theme(legend.title.position = "top"),
                         override.aes = list(
      colour = unname(point_edge[shown]), fill = unname(point_fill[shown]),
      stroke = unname(point_stroke[shown])
    ))
  ) +
  scale_x_continuous(breaks = x_breaks, labels = sprintf("%.1f", x_breaks),
                     limits = c(x_min, 1.04), expand = expansion(mult = 0)) +
  scale_y_continuous(breaks = boxes$y, labels = boxes$model,
                     limits = c(.45, nrow(boxes) + .55), expand = expansion(mult = 0)) +
  labs(tag = "a", title = "DNA-sequence models", y = NULL,
       x = "AUROC across variant-type subgroups") +
  theme_classic(base_size = 7.6, base_family = font) +
  theme(
    text = element_text(family = font, colour = "#171B20"),
    axis.text = element_text(size = 7.6, colour = "#252C32"),
    axis.title.x = element_text(size = 8, margin = margin(t = 5)),
    axis.ticks.y = element_blank(),
    axis.text.y = element_text(margin = margin(r = 5)),
    axis.line = element_line(linewidth = .33, colour = "#2D343A"),
    axis.ticks.x = element_line(linewidth = .28),
    axis.ticks.length = grid::unit(1.15, "mm"),
    plot.title = element_text(face = "bold", size = 9, margin = margin(b = 6, l = 13)),
    plot.tag = element_text(face = "bold", size = 9, hjust = 0, vjust = .5),
    plot.tag.position = c(.185, .994),
    legend.position = "bottom", legend.location = "plot", legend.justification = "center",
    legend.title = element_text(face = "bold", size = 8, margin = margin(b = 2)),
    legend.text = element_text(size = 7),
    legend.key.width = grid::unit(4, "mm"), legend.key.height = grid::unit(3.5, "mm"),
    legend.key.spacing.x = grid::unit(3.3, "mm"),
    legend.margin = margin(4, 0, 0, 0), legend.box.margin = margin(0, 0, 0, 0),
    plot.margin = margin(10, 12, 9, 10)
  )

width_mm <- 134
height_mm <- 131
png <- file.path(out_dir, "figure3a.png")
pdf <- file.path(out_dir, "figure3a.pdf")
authorization <- Sys.getenv("BIOFIGURE_RENDER_AUTHORIZATION")
if (nzchar(authorization)) {
  skill <- normalizePath(Sys.getenv("BIOFIGURE_SKILL_ROOT"), mustWork = TRUE)
  style_file <- file.path(skill, "scripts", "figure_style.R")
  source(style_file)
  spec_file <- file.path(here, "evidence", "design-spec.yaml")
  spec <- yaml::read_yaml(spec_file)
  regions <- data.frame(
    id = c("data", "labels", "legend"),
    x = c(32, 3, 4), y = c(9, 9, 107),
    w = c(98, 28, 126), h = c(89, 89, 20)
  )
  bf_render_png(
    plot, png, bf_font(font), unlist(spec$text_contract$allowed_text, use.names = FALSE),
    width_mm, height_mm, width_mm,
    c(script, csv, style_file, spec_file, file.path(here, "evidence", "source-lock.json")),
    boxes = regions, heading_authorization = "Published panel letter and model heading.",
    authorization = authorization, skill_root = skill,
    publication_size_class = "one-and-half-column"
  )
} else {
  ggsave(png, plot, width = width_mm, height = height_mm, units = "mm",
         dpi = 300, device = ragg::agg_png, bg = "white")
}
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf, width = width_mm / 25.4,
                    height = height_mm / 25.4, family = font, bg = "white")
} else if (capabilities("cairo")) {
  grDevices::cairo_pdf(pdf, width = width_mm / 25.4, height = height_mm / 25.4,
                       family = font, bg = "white")
} else {
  stop("The PDF export requires the Quartz or Cairo graphics device.")
}
tryCatch(print(plot), finally = invisible(grDevices::dev.off()))
