#!/usr/bin/env Rscript
# Plot the archived simulated-data example using the recorded observations and statistics.
# Usage: Rscript draw_grouped_dunnett.R [png_output]
suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
})

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Usage: Rscript draw_grouped_dunnett.R [png_output]")
script_arg <- grep("^--file=", commandArgs(), value = TRUE)
data_dir <- dirname(normalizePath(sub("^--file=", "", script_arg), mustWork = TRUE))
output <- if (length(args)) args[[1]] else file.path(data_dir, "SCICASE-098.png")
observations <- read.csv(file.path(data_dir, "SCICASE-098.csv"), check.names = FALSE)
statistics <- read.csv(file.path(data_dir, "SCICASE-098_statistics.csv"), check.names = FALSE)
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

variants <- c("WT", "L713F", "L698A", "L701A", "L765A", "L768A", "L698A/\nL701A")
treatments <- c("−DOX", "DMSO", "10 nM veliparib", "1 µM veliparib")
observations <- observations |>
  mutate(group = factor(group, levels = variants), treatment = factor(treatment, levels = treatments))
stopifnot(!anyNA(observations), nrow(observations) == 84L)
summary <- observations |>
  group_by(group, treatment) |>
  summarise(mean = mean(value), se = sd(value) / sqrt(n()), top = max(value), .groups = "drop")
stopifnot(!anyDuplicated(statistics[c("group", "treatment")]), !anyNA(statistics$pval))
annotations <- left_join(summary, statistics, by = c("group", "treatment")) |>
  filter(!is.na(pval)) |>
  mutate(
    label = ifelse(pval < 0.001, "P < 0.001", sprintf("P = %.3f", pval)),
    y = pmax(top, mean + se) + 0.35,
    x = match(as.character(group), variants) + (match(as.character(treatment), treatments) - 2.5) * 0.2
  )
stopifnot(nrow(annotations) == 14L)
figure <- ggplot(observations, aes(group, value, fill = treatment)) +
  geom_hline(yintercept = 1, linetype = "dotted", linewidth = 0.45) +
  geom_col(data = summary, aes(y = mean), position = position_dodge(0.8), width = 0.72,
           colour = "black", linewidth = 0.4) +
  geom_errorbar(data = summary, aes(y = mean, ymin = mean - se, ymax = mean + se),
                position = position_dodge(0.8), width = 0.16, linewidth = 0.4) +
  geom_point(aes(group = treatment),
             position = position_jitterdodge(jitter.width = 0.04, dodge.width = 0.8, seed = 98),
             shape = 21, fill = "white", size = 1.55, stroke = 0.45) +
  geom_text(data = annotations, aes(x = x, y = y, label = label), angle = 90, hjust = 0,
            size = 2.9, family = font) +
  scale_fill_manual(values = c("#868686", "#D4D4D4", "#6574B2", "#E37A31")) +
  scale_y_continuous(limits = c(-0.5, 11), breaks = seq(0, 10, 2), expand = c(0, 0)) +
  labs(x = "PARP1 variant", y = "PARP1–GFP FC", fill = NULL) +
  theme_base +
  theme(legend.position = "top", legend.key.size = grid::unit(3, "mm"),
        legend.background = element_rect(colour = "black", linewidth = 0.3),
        axis.ticks.x = element_blank())

ragg::agg_png(output, width = 210, height = 128.1, units = "mm", res = 240,
              background = "white")
print(figure)
invisible(dev.off())
