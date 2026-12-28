label_width <- function(labels) {
  max(systemfonts::string_width(labels, family = "Arial", size = 7, res = 72)) * 25.4 / 72
}
row_label_mm <- label_width(cfg$features)
column_label_mm <- label_width(if (cfg$route == "grouped") ids else c(cfg$features, as.character(times)))
if (max(row_label_mm, column_label_mm) > 42) stop("Final-size labels exceed available space; provide shorter display names")
width <- max(116, body_cols * cell + row_label_mm + 17)
if (cfg$route == "temporal") width <- width + 14
height <- max(55, nrow(z) * cell + column_label_mm + 34)
if (width > 183 || height > 170) stop("Draft exceeds double-column dimensions; split panels")
render <- function() {
  drawn <- draw(plot, ht_gap = mm(2), heatmap_legend_side = "bottom", annotation_legend_side = "bottom",
       merge_legends = TRUE, heatmap_legend_list = custom_keys, padding = mm(c(3,3,3,3)))
  if (cfg$route == "temporal") decorate_clusters()
  panels <- if (cfg$route == "temporal") c("Profile 1", "Profile 2", "Spearman rho") else "Profile (row z)"
  metrics <- lapply(panels, function(name) {
    rows <- row_order(drawn, name = name)
    cols <- column_order(drawn, name = name)
    stopifnot(identical(as.integer(rows), seq_len(nrow(z))))
    box <- new.env(parent = emptyenv())
    decorate_heatmap_body(name, {
      box$width <- convertWidth(unit(1, "npc"), "mm", valueOnly = TRUE) / length(cols)
      box$height <- convertHeight(unit(1, "npc"), "mm", valueOnly = TRUE) / length(rows)
    }, envir = environment())
    stopifnot(abs(box$width / box$height - 1) < .01)
    list(panel = name, rows = length(rows), cols = length(cols), cell_width_mm = box$width, cell_height_mm = box$height)
  })
  metrics
}
if (capabilities("aqua")) {
  quartz(type = "pdf", file = "draft.pdf", width = width/25.4, height = height/25.4, family = "Arial")
} else {
  cairo_pdf("draft.pdf", width = width/25.4, height = height/25.4, family = "Arial")
}
pdf_metrics <- render()
invisible(dev.off())
ragg::agg_png("draft.png", width = width, height = height, units = "mm", res = 300, background = "white")
png_metrics <- render()
invisible(dev.off())
writeLines(legend_text, "legend.txt")
jsonlite::write_json(list(pdf = pdf_metrics, png = png_metrics), "geometry.json", auto_unbox = TRUE, digits = NA)
