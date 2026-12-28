# Rebuild the two aligned summaries from tidy, unit-level observations.
# Never materialize an implicit Rplots.pdf in the caller's working directory.
options(device = function(...) grDevices::pdf(file = NULL))
suppressPackageStartupMessages({
  library(ggplot2)
  library(patchwork)
})
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 3L) stop("Usage: Rscript render.R <plot_data.csv> <design.json> <output_dir>")
data <- read.csv(args[1], colClasses = "character", check.names = FALSE, na.strings = "")
design <- jsonlite::fromJSON(args[2])
check <- function(ok, description) if (!isTRUE(ok)) stop(description, call. = FALSE)

required <- c("observation_id", "subject_id", "group", "time", "value")
check(all(required %in% names(data)) && nrow(data) > 0, "Missing observations or columns")
data <- data[required]
check(!anyNA(data) && all(nzchar(trimws(unlist(data[1:3])))), "Missing observation fields")
check(!anyDuplicated(data$observation_id), "Duplicate observation ID")
data$time <- as.numeric(data$time)
data$value <- as.numeric(data$value)
check(all(is.finite(data$time)) && all(is.finite(data$value)), "Non-finite time or response")
check(design$sampling %in% c("independent", "repeated"), "Unknown sampling design")
palette <- unlist(design$group_colors, use.names = TRUE)
groups <- names(palette)[names(palette) %in% data$group]
check(length(groups) == 2 && setequal(groups, data$group) && !anyDuplicated(groups),
      "Two conditions and their named colors are required")
invisible(col2rgb(palette[groups]))
check(is.character(design$time_label) && nzchar(design$time_label) &&
      is.character(design$value_label) && nzchar(design$value_label), "Both axes need labels")
data$group <- factor(data$group, levels = groups)
data <- data[order(data$group, data$subject_id, data$time, data$observation_id), ]
check(!anyDuplicated(data[c("subject_id", "time")]) &&
      !anyDuplicated(unique(data[c("subject_id", "group")])$subject_id),
      "Duplicate subject visit or subject shared by conditions")
repeated <- design$sampling == "repeated"
check(repeated == (anyDuplicated(data$subject_id) > 0L), "Declared sampling conflicts with subject IDs")
visits <- sort(unique(data$time))
if (!is.null(design$planned_times)) {
  plan <- as.numeric(design$planned_times)
  check(all(is.finite(plan)) && !anyDuplicated(plan) && all(visits %in% plan), "Invalid planned visits")
  visits <- sort(plan)
}
check(length(unique(data$time)) >= 2, "At least two observed times are required")

# Every plotted individual edge has an exported pair of observation IDs. A missed
# scheduled visit breaks the trajectory, including when both conditions missed it.
edges <- data.frame(from_id = character(), to_id = character(), group = character(),
                    x = numeric(), xend = numeric(), y = numeric(), yend = numeric())
if (repeated) {
  earlier <- seq_len(nrow(data) - 1L)
  later <- earlier + 1L
  visit_index <- match(data$time, visits)
  adjacent <- data$subject_id[earlier] == data$subject_id[later] &
              visit_index[later] == visit_index[earlier] + 1L
  a <- earlier[adjacent]
  b <- later[adjacent]
  edges <- data.frame(from_id = data$observation_id[a], to_id = data$observation_id[b],
                      group = data$group[a], x = data$time[a], xend = data$time[b],
                      y = data$value[a], yend = data$value[b])
}

cells <- split(data, list(data$group, data$time), drop = TRUE)
summary <- do.call(rbind, lapply(cells, function(cell) {
  q <- quantile(cell$value, c(.25, .75), names = FALSE)
  data.frame(group = cell$group[1], time = cell$time[1], n = nrow(cell),
             mean = mean(cell$value), low = q[1], high = q[2])
}))
summary <- summary[order(summary$group, summary$time), ]
# Break group mean lines at completely missing scheduled cells.
summary$run <- ave(match(summary$time, visits), summary$group,
                   FUN = function(i) cumsum(c(TRUE, diff(i) != 1L)))
run <- interaction(summary$group, summary$run, drop = TRUE)
mean_lines <- summary[ave(seq_along(run), run, FUN = length) > 1, ]

script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value=TRUE)[1])
source(file.path(dirname(normalizePath(script)), "..", "..", "scripts", "figure_style.R"))
palette <- palette[groups]
points <- bf_mark_style("replicate-point", palette)
iqr <- bf_mark_style("distribution-fill", palette)
individual <- bf_mark_style("individual-line")
trend <- bf_mark_style("summary-line")
# Grey rims blend into the mid-tone fills at final size. Use an opaque
# ~0.60 pt rim on means, samples and keys, retaining light rims on dark fills.
if (points$colour == "#808080") points$colour <- "#000000"
points$stroke <- .42
# Even a dark IQR fill is light at 38% opacity on white.
if (iqr$colour == "#F5F5F5") iqr$colour <- "#808080"
shapes <- setNames(c(21, 24), groups)
position <- if (is.null(design$legend_position)) "top" else design$legend_position
ink <- "#20333E"
light <- "#DFE6E8"
# Closely spaced visits in the narrow detail facets share an elapsed-time axis;
# keep the observations at their exact coordinates and thin only the tick labels.
breaks <- visits
if (min(diff(visits)) / diff(range(visits)) < .08 || length(visits) > 8L) {
  breaks <- pretty(range(visits), n = 5)
}
axis_x <- scale_x_continuous(breaks = breaks, expand = expansion(mult = .05))
window <- coord_cartesian(xlim = range(visits))
axis_y <- scale_y_continuous(limits = range(data$value), expand = expansion(mult = c(.10, .12)))
frame <- theme_classic(base_size = 8, base_family = "Arial") +
  theme(text = element_text(colour = ink), panel.grid.minor = element_blank(),
        panel.grid.major.x = element_blank(), panel.grid.major.y = element_blank(),
        axis.line = element_line(colour = ink, linewidth = .32),
        axis.ticks = element_line(colour = ink, linewidth = .28),
        axis.ticks.length = grid::unit(1, "mm"),
        axis.title.x = element_text(size = 9, margin = margin(t = 2.3, unit = "mm")),
        axis.title.y = element_text(size = 9, margin = margin(r = 2.3, unit = "mm")),
        axis.text.x = element_text(size = 8, colour = ink, margin = margin(t = 1.3, unit = "mm")),
        axis.text.y = element_text(size = 8, colour = ink, margin = margin(r = 1.3, unit = "mm")),
        legend.title = element_blank(), legend.position = position,
        legend.text = element_text(size = 7, face = "plain", margin = margin(l = 1, unit = "mm")),
        legend.key.width = grid::unit(9, "mm"), legend.key.height = grid::unit(4.5, "mm"),
        legend.margin = margin(0, 0, 0, 0),
        strip.background = element_blank(), strip.text = element_blank(),
        panel.spacing.x = grid::unit(4, "mm"), plot.margin = margin(2, 2, 2, 2, unit = "mm"))
if (identical(design$grid, "light")) frame <- frame + theme(panel.grid.major.y = element_line(colour = light, linewidth = .30))
mean_view <- ggplot(summary, aes(time, mean)) +
  geom_line(data = mean_lines, aes(group = interaction(group, run), colour = group),
            linetype = "solid", linewidth = trend$linewidth, alpha = trend$alpha) +
  geom_point(aes(fill = group, shape = group), colour = points$colour, stroke = points$stroke, size = 2.9) +
  scale_fill_manual(values = palette, limits = groups) +
  scale_colour_manual(values = palette, limits = groups) +
  scale_shape_manual(values = shapes, limits = groups) +
  axis_x + axis_y + window + frame + labs(x = design$time_label, y = design$value_label)

# IQR bars are filled summaries of observed spread. The rectangle borders
# trace the quartiles, and no colour alpha is applied to their outlines.
half_width <- min(.22 * min(diff(visits)), .024 * diff(range(visits)))
detail <- ggplot(data, aes(time, value)) +
  geom_rect(data = summary[summary$n >= 2, ],
            aes(xmin = time - half_width, xmax = time + half_width, ymin = low, ymax = high,
                fill = stage(group, after_scale = bf_fill_alpha(fill, iqr$fill_alpha))),
            inherit.aes = FALSE, colour = iqr$colour, linewidth = iqr$linewidth)
emphasize_points <- identical(design$point_emphasis, "points")
point_size <- if (emphasize_points) points$size else 1.65
line_alpha <- if (emphasize_points) .20 else individual$alpha
if (nrow(edges)) {
  detail <- detail + geom_segment(data = edges, aes(x = x, xend = xend, y = y, yend = yend),
                                  inherit.aes = FALSE, colour = "#576A73", alpha = line_alpha,
                                  linewidth = individual$linewidth)
}
detail <- detail +
  geom_point(aes(shape = group, fill = stage(group, after_scale = bf_fill_alpha(fill, points$fill_alpha))),
             colour = points$colour, stroke = points$stroke, size = point_size) +
  scale_fill_manual(values = palette, limits = groups, guide = "none") +
  scale_shape_manual(values = shapes, limits = groups, guide = "none") +
  # Repeat the left axis for each group. Both use the explicit common y limits.
  facet_wrap(vars(group), nrow = 1, scales = "free_y") +
  axis_x + axis_y + window + frame + labs(x = design$time_label, y = design$value_label)
figure <- (mean_view / detail) + plot_layout(heights = c(1, 1), guides = "collect") &
  theme(legend.position = position, legend.box.spacing = grid::unit(2.4, "mm"),
        legend.justification = if (position %in% c("left", "right")) c(.5, .75) else "center")

out <- args[3]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
pdf_path <- file.path(out, "preview.pdf")
font <- bf_font("Arial")
width_mm <- 181
height_mm <- 124
invisible(bf_validate_publication_size(width_mm, height_mm, "double-column"))
bf_pdf_open(pdf_path, width_mm, height_mm, font)
print(figure)
invisible(dev.off())
invisible(bf_pdf_finalize(pdf_path, font, width_mm, height_mm))
rasterizer <- Sys.which("pdftoppm")
if (nzchar(rasterizer)) {
  status <- system2(rasterizer, c("-r", "300", "-png", "-singlefile",
                                  shQuote(pdf_path), shQuote(file.path(out, "preview"))))
} else {
  gs <- Sys.which("gs")
  check(nzchar(gs), "Install pdftoppm or Ghostscript to rasterize the verified PDF")
  status <- system2(gs, c("-q", "-dSAFER", "-dBATCH", "-dNOPAUSE", "-sDEVICE=png16m",
                          "-dTextAlphaBits=4", "-dGraphicsAlphaBits=4", "-r300",
                          shQuote(paste0("-sOutputFile=", file.path(out, "preview.png"))), shQuote(pdf_path)))
}
check(status == 0L, "PDF rasterization failed")
write.csv(summary[c("group", "time", "n", "mean", "low", "high")], file.path(out, "summary.csv"), row.names = FALSE)
write.csv(edges[c("from_id", "to_id")], file.path(out, "links.csv"), row.names = FALSE)
