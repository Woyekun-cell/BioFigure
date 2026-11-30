#!/usr/bin/env Rscript
# SCICASE-081, independent SciDraw method example with fixed simulated data.
# Reference: https://mp.weixin.qq.com/s/fbRUFLBirVnyHD32Pvp1jg
# Run: Rscript --vanilla draw_butterfly_violin.R [output_directory]
# Requires ggplot2, patchwork, ragg and the Helvetica font.

file_arg <- grep("^--file=", commandArgs(), value = TRUE)
if (length(file_arg) != 1L) stop("Run this script with Rscript.")
input_dir <- dirname(normalizePath(sub("^--file=", "", file_arg)))
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Pass at most one output directory.")
output_dir <- if (length(args)) args[1L] else file.path(input_dir, "replay-output")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
output_dir <- normalizePath(output_dir, mustWork = TRUE)

suppressPackageStartupMessages({
  library(ggplot2)
  library(patchwork)
})
font <- "Helvetica"
data <- read.csv(file.path(input_dir, "butterfly-violin.csv"))
features <- unique(data$feature)
stopifnot(length(features) == 12L, nrow(data) == 1680L,
          setequal(data$model, c("M1", "M2")), all(is.finite(data$score)),
          all(table(data$feature, data$model) == 70L))
data$feature <- factor(data$feature, levels = rev(features))
colors <- setNames(grDevices::hcl.colors(length(features), "Spectral"), features)

violin_panel <- function(data, side) {
  cutoff <- if (side == "M1") .25 else -.25
  label_color <- if (side == "M1") "#F04625" else "#00A8EE"
  ggplot(data, aes(score, feature, fill = feature)) +
    geom_violin(trim = FALSE, scale = "width", colour = "#555555", linewidth = .35) +
    geom_boxplot(width = .15, fill = "white", outlier.shape = NA, linewidth = .3) +
    geom_vline(xintercept = cutoff, linetype = "dashed", colour = "#BF1A2C", linewidth = .6) +
    scale_fill_manual(values = colors) +
    scale_x_continuous(position = "top", breaks = c(-1.5, -1, -.5, 0, .5, 1, 1.5)) +
    coord_cartesian(xlim = c(-1.55, 1.55)) +
    labs(x = "Score", y = NULL, caption = paste(side, "Feature")) +
    theme_classic(base_family = font, base_size = 10) +
    theme(axis.text = element_text(colour = "black"), plot.margin = margin(6, 8, 6, 6),
          legend.position = "none", axis.text.y = element_blank(), axis.ticks.y = element_blank(),
          plot.caption = element_text(hjust = .5, size = 13, colour = label_color))
}
labels <- data.frame(feature = factor(rev(features), levels = rev(features)))
middle <- ggplot(labels, aes(x = 1, y = feature, label = sub("Mphi-", "M\u03c6-", feature))) +
  geom_text(aes(colour = feature), size = 4.4, family = font) +
  scale_colour_manual(values = colors) + theme_void() + theme(legend.position = "none")
plot <- violin_panel(subset(data, model == "M1"), "M1") + middle +
  violin_panel(subset(data, model == "M2"), "M2") + plot_layout(widths = c(1, .62, 1))
ggsave(file.path(output_dir, "butterfly-violin.png"), plot, width = 9.8, height = 8,
       dpi = 220, device = ragg::agg_png, bg = "white")
