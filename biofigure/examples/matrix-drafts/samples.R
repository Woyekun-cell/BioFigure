# Adapted from gallery 7205023a3ef37aa5c27f: grouped sample annotation and row-z heatmap.
z <- standardize(t(values))
ord <- feature_order(z)
# Within-group distances use only features defined in every sample in that group.
order_group <- function(idx) {
  idx <- idx[order(ids[idx])]
  sub <- z[, idx, drop = FALSE]
  usable <- rowSums(!is.finite(sub)) == 0
  if (length(idx) < 2 || !any(usable)) return(idx)
  idx[hclust(dist(t(sub[usable, , drop = FALSE])), method = "average")$order]
}
samples <- unlist(lapply(split(seq_along(ids), group), order_group), use.names = FALSE)
cell <- min(6, 124 / length(samples), 108 / nrow(z))
if (cell < 2.6) stop("Too many labelled samples or features; choose a smaller question or use the dense matrix workflow")
palette <- setNames(grDevices::hcl.colors(nlevels(group), "Dark 3"), levels(group))
annotation <- HeatmapAnnotation(Group = group[samples], col = list(Group = palette),
                                simple_anno_size = mm(2), annotation_name_gp = gp(),
                                annotation_legend_param = list(Group = list(title_gp = gp(), labels_gp = gp(),
                                    grid_width = mm(3), grid_height = mm(3), ncol = min(4L, nlevels(group)))))
matrix <- z[ord, samples, drop = FALSE]
write.csv(matrix, "profiles.csv", na = "")
write.csv(data.frame(sample = ids[samples], group = group[samples]), "sample-order.csv", row.names = FALSE)
plot <- heat(matrix, "Profile (row z)", z_palette(z), cell,
             top_annotation = annotation, show_column_names = TRUE)
custom_keys <- if (anyNA(z)) list(missing_key) else list()
legend_text <- "Rows: features standardized across samples. Columns: samples clustered within their declared groups. Gray cells: missing or undefined row z scores."
body_cols <- length(samples)
