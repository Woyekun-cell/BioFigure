#!/usr/bin/env Rscript
# Plot the archived simulated-data example using the recorded observations and statistics.
# Usage: Rscript draw_grouped_lsd.R [png_output]
suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
})

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Usage: Rscript draw_grouped_lsd.R [png_output]")
script_arg <- grep("^--file=", commandArgs(), value = TRUE)
data_dir <- dirname(normalizePath(sub("^--file=", "", script_arg), mustWork = TRUE))
output <- if (length(args)) args[[1]] else file.path(data_dir, "SCICASE-097.png")
observations <- read.csv(file.path(data_dir, "SCICASE-097.csv"), check.names = FALSE)
statistics <- read.csv(file.path(data_dir, "SCICASE-097_statistics.csv"), check.names = FALSE)
font <- "Arial"
theme_base <- theme_classic(base_size = 11, base_family = font) +
  theme(
    text = element_text(family = font, colour = "black", face = "plain"),
    axis.text = element_text(size = 11, colour = "black"),
    axis.title = element_text(size = 11),
    axis.line = element_line(colour = "black", linewidth = 0.45),
    axis.ticks = element_line(colour = "black", linewidth = 0.4),
    axis.ticks.length = grid::unit(1, "mm"),
    panel.background = element_rect(fill = "white", colour = NA),
    plot.background = element_rect(fill = "white", colour = NA),
    legend.background = element_rect(fill = "white", colour = NA),
    legend.key = element_rect(fill = "white", colour = NA),
    legend.position = "right",
    legend.text = element_text(size = 11),
    legend.title = element_text(size = 11, face = "plain"),
    legend.key.size = grid::unit(3, "mm"),
    strip.background = element_blank(),
    strip.text = element_text(size = 11, face = "plain"),
    plot.margin = margin(5, 5, 5, 5, "mm")
  )

conditions <- c("Control", "1.0 mM SA")
treatments <- c("Wild type", "TbCSB betaC1-line1", "TbCSB betaC1-line3")
observations <- observations |>
  mutate(condition = factor(condition, levels = conditions),
         treatment = factor(treatment, levels = treatments))
stopifnot(!anyNA(observations), nrow(observations) == 48L)
summary <- observations |>
  group_by(condition, treatment) |>
  summarise(mean = mean(value), se = sd(value) / sqrt(n()), .groups = "drop")

mark_significance <- function(p) {
  ifelse(p < 0.001, "***", ifelse(p < 0.01, "**", ifelse(p < 0.05, "*", "ns")))
}
control_comparisons <- paste0(treatments[-1], "-", treatments[1])
labels <- unlist(lapply(conditions, function(group) {
  tests <- filter(statistics, condition == group)
  stopifnot(nrow(tests) == 3L, !anyNA(tests[c("pval", "omnibus_p")]))
  p <- tests$pval[match(control_comparisons, tests$contrast)]
  if (tests$omnibus_p[1] >= 0.05) p[] <- 1
  mark_significance(p)
}))
stopifnot(length(labels) == 4L, !anyNA(labels))
brackets <- data.frame(
  x1 = c(0.73, 0.73, 1.73, 1.73),
  x2 = c(1, 1.27, 2, 2.27),
  y = c(450, 800, 3250, 3730),
  label = labels
)
figure <- ggplot(observations, aes(condition, value, fill = treatment)) +
  geom_col(data = summary, aes(y = mean), position = position_dodge(0.8),
           width = 0.75, colour = "#303030", linewidth = 0.45, alpha = 0.65) +
  geom_errorbar(data = summary, aes(y = mean, ymin = mean - se, ymax = mean + se),
                position = position_dodge(0.8), width = 0.22, linewidth = 0.45) +
  geom_point(position = position_jitterdodge(jitter.width = 0.14, dodge.width = 0.8, seed = 97),
             shape = 21, colour = "#333333", size = 1.8, stroke = 0.3) +
  scale_fill_manual(values = c("#858588", "#E0833C", "#5166AF"),
                    labels = c("Wild type", "TbCSB βC1-line1", "TbCSB βC1-line3")) +
  labs(x = NULL, y = "Relative expression of PR1a", fill = NULL) +
  scale_y_continuous(limits = c(0, 4100), breaks = c(0, 0.5, 1, 1.5, 2, 1000, 2000, 3000, 4000),
                     expand = c(0, 0)) +
  theme_base +
  theme(axis.line.y.right = element_blank(), axis.ticks.y.right = element_blank(),
        axis.text.y.right = element_blank(), legend.position = "top",
        axis.text.x = element_text(face = "bold"), axis.title.y = element_text(face = "bold"),
        legend.key.width = grid::unit(3, "mm")) +
  geom_segment(data = brackets, aes(x = x1, xend = x2, y = y, yend = y),
               inherit.aes = FALSE, linewidth = 0.4) +
  geom_text(data = brackets, aes(x = (x1 + x2) / 2, y = y, label = label),
            vjust = -0.5, inherit.aes = FALSE, size = 3.5, family = font) +
  ggbreak::scale_y_break(c(2, 100), scales = 1, space = 0.35, expand = FALSE,
                        ticklabels = c(1000, 2000, 3000, 4000))

ragg::agg_png(output, width = 180, height = 135, units = "mm", res = 240,
              background = "white")
print(figure)
invisible(dev.off())
