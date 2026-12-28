# Editable draft. Re-run in a new directory with Rscript --vanilla /path/to/render.R
suppressPackageStartupMessages({library(ComplexHeatmap); library(circlize); library(grid)})
if (!identical(digest::digest(file = cfg$style_helper$path, algo = "sha256"), cfg$style_helper$sha256))
  stop("BioFigure font helper changed; regenerate the draft")
source(cfg$style_helper$path)
bf_complexheatmap_font(bf_font("Arial"))
options(device = function(...) grDevices::pdf(file = NULL, family = "Arial"))
if (any(file.exists(c("draft.png", "draft.pdf", "profiles.csv", "triangles.csv", "common-visits.csv",
                      "sample-order.csv", "legend.txt", "geometry.json", "tree.json", "feature-annotations.csv"))))
  stop("Choose a new working directory; this run would overwrite an existing draft")
if (!identical(digest::digest(file = cfg$source$path, algo = "sha256"), cfg$source$sha256))
  stop("Input changed; regenerate the draft to verify its mapping")
d <- read.table(cfg$source$path, header = TRUE, sep = cfg$source$delimiter,
                colClasses = "character", na.strings = NULL, check.names = FALSE, comment.char = "",
                quote = "\"", fileEncoding = "UTF-8-BOM", stringsAsFactors = FALSE)
ids <- d[[cfg$mapping$unit]]
group <- factor(d[[cfg$mapping$group]], levels = cfg$groups)
values <- as.matrix(d[cfg$features])
values[values %in% cfg$missing] <- NA_character_
storage.mode(values) <- "double"
rownames(values) <- ids
standardize <- function(m) {
  z <- t(scale(t(m)))
  z[!is.finite(z)] <- NA_real_
  z
}
feature_order <- function(z) {
  complete <- which(rowSums(!is.finite(z)) == 0)
  ordered <- if (length(complete) > 1) complete[hclust(dist(z[complete, , drop = FALSE]), method = "average")$order] else complete
  c(ordered, setdiff(seq_len(nrow(z)), complete))
}
mm <- function(x) unit(x, "mm")
gp <- function(size = 7) gpar(fontfamily = "Arial", fontsize = size)
missing_color <- "#D1D8DB"
z_palette <- function(z) {
  finite <- z[is.finite(z)]
  if (!length(finite)) stop("No variable, measurable features for a standardized heatmap")
  limit <- max(1, ceiling(max(abs(finite))))
  colorRamp2(c(-limit, 0, limit), c("#6C5789", "#FAF8F3", "#BB7235"))
}
heat <- function(m, name, palette, cell, ...) {
  Heatmap(m, name = name, col = palette, na_col = missing_color, cluster_rows = FALSE,
          cluster_columns = FALSE, row_names_gp = gp(), column_names_gp = gp(),
          row_names_max_width = mm(45), column_names_max_height = mm(45),
          width = mm(ncol(m) * cell), height = mm(nrow(m) * cell),
          heatmap_legend_param = list(direction = "horizontal", legend_width = mm(26),
                                      title_gp = gp(), labels_gp = gp()), ...)
}
missing_key <- Legend(labels = "Not estimated", grid_width = mm(3), grid_height = mm(3),
                      legend_gp = gpar(fill = missing_color), labels_gp = gp())
