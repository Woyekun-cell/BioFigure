#!/usr/bin/env Rscript
# Rscript draw_fig3g.R [fig3g-plot-data.csv] [output_directory]
# Recreates only the expert ranking panel of RNA-Puzzles Round V, Fig. 3g.
library(grid)

script <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)))
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 2L) stop("Usage: Rscript draw_fig3g.R [csv] [output_directory]")
here <- dirname(script)
csv <- if (length(args) > 0L) args[1] else file.path(here, "fig3g-plot-data.csv")
out <- if (length(args) > 1L) args[2] else here
dir.create(out, recursive = TRUE, showWarnings = FALSE)
input <- read.csv(csv, stringsAsFactors = FALSE)
required <- c("team", "puzzle", "group", "best_rank", "rank_points")
if (!all(required %in% names(input)) || !nrow(input) || anyNA(input[required[1:3]]) ||
    anyDuplicated(input[c("team", "puzzle")]) ||
    any(input$best_rank < 1 | input$best_rank %% 1 != 0, na.rm = TRUE) ||
    !isTRUE(all.equal(input$rank_points, pmax(0, 6 - input$best_rank)))) {
  stop("Expected one row per team and puzzle with points matching the published ranks.")
}
teams <- unique(input$team)
puzzles <- unique(input$puzzle)
if (nrow(input) != length(teams) * length(puzzles)) stop("Include empty team–puzzle combinations.")
groups <- unique(input[c("puzzle", "group")])
if (anyDuplicated(groups$puzzle)) stop("Each puzzle must belong to one group.")
group_runs <- rle(groups$group)
if (anyDuplicated(group_runs$values)) stop("Keep each puzzle group in adjacent columns.")
submissions <- vapply(teams, function(team) {
  sum(!is.na(input$best_rank[input$team == team]))
}, integer(1))
scores <- vapply(teams, function(team) sum(input$rank_points[input$team == team], na.rm = TRUE),
                 numeric(1)) * submissions / length(puzzles)

font <- "Arial"
for (weight in c("normal", "bold")) {
  face <- systemfonts::match_fonts(font, weight = weight)
  if (systemfonts::font_info(path = face$path, index = face$index)$family != font) {
    stop("Install Arial Regular and Bold to reproduce this layout.")
  }
}
paper_width <- 180
paper_height <- 78
point_colours <- c("#E4F1F0", "#BFE1DD", "#8FC9C7", "#5C9FAE", "#326D90", "#183D5B")
missing_colour <- "#D9DCE0"
ink <- "#202831"

draw <- function() {
  grid.newpage()
  pushViewport(viewport(xscale = c(0, paper_width), yscale = c(0, paper_height),
                        gp = gpar(fontfamily = font, fontsize = 7.2, col = ink)))
  label <- function(text, x, y, ...) grid.text(text, x, y, default.units = "native", ...)
  line <- function(x0, y0, x1, y1, ...) {
    grid.segments(x0, y0, x1, y1, default.units = "native", ...)
  }
  left <- 22
  right <- 130
  top <- 69
  bottom <- 16
  cell_width <- (right - left) / length(puzzles)
  cell_height <- (top - bottom) / length(teams)
  row_y <- top - (seq_along(teams) - .5) * cell_height
  col_x <- left + (seq_along(puzzles) - .5) * cell_width

  grid.rect(
    col_x[match(input$puzzle, puzzles)], row_y[match(input$team, teams)],
    width = cell_width, height = cell_height, default.units = "native",
    gp = gpar(col = "#FFFFFF", fill = c(point_colours, missing_colour)[
      ifelse(is.na(input$rank_points), 7, input$rank_points + 1)
    ], lwd = .45)
  )
  ends <- cumsum(group_runs$lengths)
  begins <- c(0, head(ends, -1))
  group_boundary <- left + head(ends, -1) * cell_width
  line(group_boundary, bottom, group_boundary, top, gp = gpar(col = "#40505B", lwd = .65))
  label(group_runs$values, left + (begins + ends) * .5 * cell_width, top + 2.6,
        gp = gpar(fontface = "bold", fontsize = 7.4))
  label("g", 3.5, top + 2.6, gp = gpar(fontsize = 9, fontface = "bold"))
  label(teams, left - 1.6, row_y, just = "right")
  label(puzzles, col_x, bottom - 1.1, rot = 90, just = "right", gp = gpar(fontsize = 6.6))
  label(submissions, right + 3.3, row_y)
  label("n", right + 3.3, top + 2.6, gp = gpar(fontface = "bold"))

  key_x <- 140
  key_y <- seq(53, 35, length.out = 6)
  label("Points", key_x - 1.4, 57, just = "left", gp = gpar(fontsize = 6.8))
  grid.rect(key_x, key_y, 2.4, 2.4, default.units = "native",
            gp = gpar(col = NA, fill = rev(point_colours)))
  label(5:0, key_x + 2.1, key_y, just = "left", gp = gpar(fontsize = 6.6))
  grid.rect(key_x, 29.8, 2.4, 2.4, default.units = "native",
            gp = gpar(col = NA, fill = missing_colour))
  label("No entry", key_x - 1.4, 26.4, just = "left", gp = gpar(fontsize = 6.3))

  bar_left <- 152
  bar_right <- 177
  score_max <- max(65, max(scores) * 1.03)
  bar_scale <- (bar_right - bar_left) / score_max
  positive <- scores > 0
  grid.rect(bar_left, row_y[positive], scores[positive] * bar_scale, cell_height * .72,
            just = "left", default.units = "native", gp = gpar(fill = "#BC772D", col = NA))
  line(bar_left, bottom, bar_right, bottom, gp = gpar(lwd = .7))
  line(bar_left, bottom, bar_left, top, gp = gpar(lwd = .7))
  tick_scores <- seq(0, score_max, by = 20)
  tick_x <- bar_left + tick_scores * bar_scale
  line(tick_x, bottom, tick_x, bottom - .9, gp = gpar(lwd = .65))
  label(tick_scores, tick_x, bottom - 2.4, gp = gpar(fontsize = 6.8))
  label("Score", mean(c(bar_left, bar_right)), bottom - 6.1)
  popViewport()
}

ragg::agg_png(file.path(out, "figure3g.png"), paper_width, paper_height, units = "mm",
              res = 300, background = "white")
tryCatch(draw(), finally = invisible(grDevices::dev.off()))
pdf <- file.path(out, "figure3g.pdf")
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf, width = paper_width / 25.4,
                    height = paper_height / 25.4, family = font, bg = "white")
} else {
  grDevices::cairo_pdf(pdf, width = paper_width / 25.4, height = paper_height / 25.4,
                       family = font, bg = "white")
}
tryCatch(draw(), finally = invisible(grDevices::dev.off()))
