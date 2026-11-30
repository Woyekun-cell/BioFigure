#!/usr/bin/env Rscript
# SCICASE-036, independent SciDraw method example with fixed simulated data.
# Reference: https://mp.weixin.qq.com/s/iDi21LdR2_V3fVRMos0LqQ
# Run: Rscript --vanilla draw_gradient_sankey.R [output_directory]
# Requires networkD3, htmlwidgets, webshot2, magick and Chrome/Chromium.

file_arg <- grep("^--file=", commandArgs(), value = TRUE)
if (length(file_arg) != 1L) stop("Run this script with Rscript.")
input_dir <- dirname(normalizePath(sub("^--file=", "", file_arg)))
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) stop("Pass at most one output directory.")
output_dir <- if (length(args)) args[1L] else file.path(input_dir, "replay-output")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
output_dir <- normalizePath(output_dir, mustWork = TRUE)

links <- read.csv(file.path(input_dir, "sankey-links.csv"))
nodes <- read.csv(file.path(input_dir, "sankey-nodes.csv"))
stopifnot(nrow(nodes) == 29L, nrow(links) == 100L,
          all(links$source >= 0L), all(links$target >= 0L),
          all(links$source < nrow(nodes)), all(links$target < nrow(nodes)),
          all(is.finite(links$value)), all(links$value > 0),
          identical(links$group, nodes$name[links$source + 1L]))

colors <- c("#E7A83B", "#46B8D4", "#E95D6A", "#31B879",
            "#F4DD43", "#D95AA0", "#3FC9B3", "#F08D59",
            grDevices::hcl.colors(nrow(nodes) - 8L, "Set 3"))
color_scale <- sprintf('d3.scaleOrdinal().range(["%s"])', paste(colors, collapse = '","'))
widget <- networkD3::sankeyNetwork(
  Links = links, Nodes = nodes, Source = "source", Target = "target",
  Value = "value", NodeID = "name", NodeGroup = "group", LinkGroup = "group",
  fontSize = 15, nodeWidth = 12, height = 600, width = 800,
  iterations = 0, nodePadding = 7, colourScale = color_scale
)
render <- function(widget, path) {
  temp_dir <- tempfile("sankey-widget-")
  dir.create(temp_dir)
  on.exit(unlink(temp_dir, recursive = TRUE))
  html <- file.path(temp_dir, "sankey.html")
  screenshot <- file.path(temp_dir, "screenshot.png")
  htmlwidgets::saveWidget(widget, html, selfcontained = FALSE)
  webshot2::webshot(html, screenshot, vwidth = 800, vheight = 600,
                    cliprect = c(0, 0, 800, 600), zoom = 2, delay = .6)
  image <- magick::image_read(screenshot) |>
    magick::image_resize("1280x960!") |>
    magick::image_extent("1600x1200", gravity = "northwest", color = "white")
  magick::image_write(image, path)
}
render(widget, file.path(output_dir, "three-stage-sankey.png"))
