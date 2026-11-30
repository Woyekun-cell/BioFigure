#!/usr/bin/env Rscript
# Recreate the EMALE genome-track example using the seven supplied CSV tables.
# Usage: Rscript draw_emales.R [output_dir]
# Packages: gggenomes 1.2.0, ggplot2, dplyr, jsonlite, ragg, and systemfonts.
# Adapted from the gggenomes homepage example by Thomas Hackl et al.
# See gggenomes-MIT.md and DATA-ATTRIBUTION.md for licenses and provenance.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Usage: Rscript draw_emales.R [output_dir]")
file_arg <- grep("^--file=", commandArgs(), value = TRUE)
data_dir <- dirname(normalizePath(sub("^--file=", "", file_arg), mustWork = TRUE))
output_dir <- if (length(args)) args[[1]] else data_dir
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
if (!dir.exists(output_dir)) stop("Cannot create the output directory.")

suppressPackageStartupMessages({
  library(gggenomes)
  library(ggplot2)
  library(dplyr)
})
if (as.character(packageVersion("gggenomes")) != "1.2.0") {
  stop("This example uses gggenomes 1.2.0.")
}
font <- "Arial"
font_path <- systemfonts::match_fonts(font)$path[[1]]
if (!grepl("arial", basename(font_path), ignore.case = TRUE)) {
  stop("Install the Arial font to reproduce the original typography.")
}
invisible(Sys.setlocale("LC_COLLATE", "C"))
set.seed(20261013)

read_input <- function(name, col_classes = NA) {
  path <- file.path(data_dir, paste0("emale_", name, ".csv"))
  rows <- read.csv(path, check.names = FALSE, na.strings = "", colClasses = col_classes)
  if ("introns" %in% names(rows)) {
    rows$introns <- lapply(rows$introns, jsonlite::fromJSON)
    rows$parent_ids <- lapply(rows$parent_ids, function(value) {
      as.character(jsonlite::fromJSON(value))
    })
  }
  as_tibble(rows)
}

feature_classes <- c(score = "character", width = "character", gc_content = "character")
seqs <- read_input("seqs")
genes <- read_input("genes", feature_classes)
tirs <- read_input("tirs", feature_classes[c("score", "width")])
ngaros <- read_input("ngaros", feature_classes["score"])
gc <- read_input("gc")
nucleotide_links <- read_input("ava", c(start = "numeric", start2 = "numeric"))
protein_links <- read_input("prot_ava")
stopifnot(
  nrow(seqs) == 6L, nrow(genes) == 143L, nrow(tirs) == 12L,
  nrow(ngaros) == 3L, nrow(gc) == 2856L,
  nrow(nucleotide_links) == 125L, nrow(protein_links) == 827L
)

layout <- gggenomes(
  genes = genes, seqs = seqs, links = nucleotide_links,
  feats = list(tirs = tirs, ngaros = ngaros, gc = gc), marginal = "keep"
) |>
  add_sublinks(protein_links) |>
  sync(link_track = 1)
stopifnot(
  nrow(pull_links(layout, 2)) == 222L,
  nrow(pull_feats(layout, gc)) == 2856L,
  identical(pull_seqs(layout)$seq_id, seqs$seq_id)
)

# Merge nearby duplicate text labels within each sequence, retaining all gene arrows.
tag_data <- pull_genes(layout) |>
  filter(!is.na(name)) |>
  mutate(tag_mid = (x + xend) / 2) |>
  group_by(seq_id, name) |>
  arrange(tag_mid, .by_group = TRUE) |>
  mutate(tag_cluster = cumsum(c(TRUE, diff(tag_mid) > 1000))) |>
  group_by(seq_id, name, tag_cluster) |>
  slice_max(abs(xend - x), n = 1, with_ties = FALSE) |>
  ungroup()
stopifnot(nrow(tag_data) == 38L)

gene_colours <- c(
  ATPase = "#1B9E77", MCP = "#D95F02", MV12 = "#7570B3",
  MV13_2 = "#E7298A", MV19 = "#66A61E", "pri-hel" = "#E6AB02"
)
style <- theme_gggenomes_clean(base_size = 7.5, base_family = font) +
  theme(
    text = element_text(family = font, size = 7.5, colour = "#111111"),
    axis.text.x = element_text(size = 7, family = font),
    axis.title.x = element_blank(),
    legend.title = element_text(size = 8, family = font),
    legend.text = element_text(size = 7.5, family = font),
    legend.key.height = grid::unit(4.5, "mm"),
    legend.key.width = grid::unit(4, "mm"),
    legend.spacing.y = grid::unit(1, "mm"),
    legend.box.spacing = grid::unit(2, "mm"),
    plot.margin = margin(2, 1, 2, 1, "mm"),
    plot.background = element_rect(fill = "white", colour = NA),
    legend.background = element_rect(fill = "white", colour = NA)
  )
figure <- layout +
  geom_feat(data = feats(tirs), position = "identity", linewidth = 4, colour = "#668B8B") +
  geom_seq(linewidth = 0.35) +
  geom_link(data = links(2), fill = "#C3CDC2", alpha = 0.70) +
  geom_bin_label(size = 7.5 / .pt, family = font) +
  geom_gene(aes(fill = name), size = 1.65, stroke = 0.25) +
  geom_feat(data = feats(ngaros), alpha = 0.3, linewidth = 7,
            position = "identity", colour = "#668B8B") +
  geom_wiggle(aes(z = score, linetype = "GC-content"), feats(gc), fill = "#8B8386",
              colour = NA, position = position_nudge(y = -0.20), height = 0.20) +
  scale_fill_manual("Genes", values = gene_colours, na.value = "#CDCDC1",
                    labels = function(value) ifelse(is.na(value), "Unnamed", value)) +
  scale_linetype_manual(NULL, values = c("GC-content" = "solid")) +
  guides(fill = guide_legend(order = 1), linetype = guide_legend(order = 2)) +
  scale_x_genomic(guide = "axis", breaks = c(0, 10000, 20000), labels = c("0", "10k", "20k")) +
  style +
  geom_gene_tag(aes(label = name), data = tag_data, nudge_y = 0.12,
                check_overlap = TRUE, na.rm = TRUE, size = 6.500001 / .pt, family = font) +
  geom_feat_note(aes(label = "Ngaro-transposon"), data = feats(ngaros), nudge_y = 0.13,
                 vjust = 0, size = 6.500001 / .pt, family = font)

width_mm <- 183
height_mm <- 94
png <- file.path(output_dir, "gggenomes-emales-main.png")
pdf <- file.path(output_dir, "gggenomes-emales-main.pdf")
ragg::agg_png(png, width = width_mm, height = height_mm, units = "mm",
              res = 600, background = "white")
print(figure)
invisible(dev.off())

if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf, width = width_mm / 25.4,
                    height = height_mm / 25.4, family = font, bg = "white")
} else {
  grDevices::cairo_pdf(pdf, width = width_mm / 25.4, height = height_mm / 25.4,
                       family = font, bg = "white")
}
print(figure)
invisible(dev.off())
