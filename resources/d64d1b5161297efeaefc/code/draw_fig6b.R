#!/usr/bin/env Rscript
# Rscript draw_fig6b.R [fig6b-plot-data.csv] [output_directory]
# Nature Communications 2025, Fig. 6b: the author-published biome count hierarchy.
library(ggplot2)

script <- grep("^--file=", commandArgs(), value = TRUE)
here <- dirname(normalizePath(sub("^--file=", "", script), mustWork = TRUE))
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 2L) stop("Usage: Rscript draw_fig6b.R [csv] [output_directory]")
csv <- if (length(args) >= 1L) args[1] else file.path(here, "fig6b-plot-data.csv")
output <- if (length(args) == 2L) args[2] else here
dir.create(output, recursive = TRUE, showWarnings = FALSE)

font <- "Arial"
for (weight in c("normal", "bold")) {
  face <- systemfonts::match_fonts(font, weight = weight)
  if (systemfonts::font_info(path = face$path, index = face$index)$family != font) {
    stop("Install Arial Regular and Bold before rendering.")
  }
}

nodes <- read.csv(csv, stringsAsFactors = FALSE)
fields <- c("node_id", "parent_id", "label", "count")
if (!all(fields %in% names(nodes)) || !nrow(nodes) || anyNA(nodes[fields]) ||
    any(nodes$node_id == "" | nodes$label == "") || anyDuplicated(nodes$node_id) ||
    !is.numeric(nodes$count) || any(!is.finite(nodes$count) |
                                   nodes$count <= 0 | nodes$count %% 1 != 0)) {
  stop("Expected unique nodes and positive whole-number counts.")
}
parents <- nodes[nodes$parent_id == "", ]
leaves <- nodes[nodes$parent_id != "", ]
if (!nrow(parents) || !setequal(parents$node_id, leaves$parent_id)) {
  stop("Each root must have children; every child must name one of the roots.")
}
sibling_totals <- tapply(leaves$count, leaves$parent_id, sum)
if (any(parents$count != sibling_totals[parents$node_id])) {
  stop("The children must sum exactly to the published count of their parent.")
}

parents <- parents[order(-parents$count, parents$node_id), ]
leaves <- leaves[order(match(leaves$parent_id, parents$node_id), -leaves$count, leaves$node_id), ]
total <- sum(parents$count)
parents$end <- cumsum(parents$count)
parents$start <- parents$end - parents$count
leaves$start <- ave(leaves$count, leaves$parent_id, FUN = function(n) cumsum(n) - n) +
  parents$start[match(leaves$parent_id, parents$node_id)]
leaves$end <- leaves$start + leaves$count

# Angles start at three o'clock and grow counter-clockwise. ggforce measures
# clockwise from twelve o'clock, so each interval is converted at draw time.
parents$inner <- 0
parents$outer <- .50
leaves$inner <- parents$outer[1]
leaves$outer <- 1
sectors <- rbind(parents, leaves)
sectors$theta <- (sectors$start + sectors$end) * pi / total
sectors$from <- pi / 2 - sectors$end * 2 * pi / total
sectors$to <- pi / 2 - sectors$start * 2 * pi / total
sectors$share <- 100 * sectors$count / total

# Group hues use blue, ochre, indigo and rose from BioFigure's Tol palettes.
# Tints vary within the source hierarchy. Unknown remains a neutral category.
base_hues <- c(Environmental = "#4477AA", Engineered = "#DDCC77",
               "Host-associated" = "#332288", Mixed = "#CC6677", Unknown = "#777F89")
tint <- c(
  Environmental = .22, "Environmental/Aquatic" = .43, "Environmental/Terrestrial" = .33,
  "Environmental/Other" = .60, Engineered = .09, "Engineered/Wastewater" = .38,
  "Engineered/Bioreactor" = .22, "Engineered/Other" = .51, "Engineered/Bioremediation" = .13,
  "Host-associated" = .54, "Host-associated/Human" = .69, "Host-associated/Plants" = .62,
  "Host-associated/Mammals" = .71, "Host-associated/Other" = .78, Mixed = .19,
  "Mixed/" = .40, Unknown = .11, "Unknown/" = .38
)
if (!setequal(sectors$node_id, names(tint))) stop("The input hierarchy must match Fig. 6b.")
family <- ifelse(sectors$parent_id == "", sectors$node_id, sectors$parent_id)
rgb <- grDevices::col2rgb(base_hues[family])
wash <- unname(tint[sectors$node_id])
rgb <- sweep(rgb, 2, 1 - wash, "*") + rep(255 * wash, each = 3)
palette <- setNames(grDevices::rgb(rgb[1, ], rgb[2, ], rgb[3, ], maxColorValue = 255),
                    sectors$node_id)

# Each displayed percentage uses the full dataset as its denominator.
sectors$pct <- sprintf("%.1f%%", sectors$share)
with_text <- sectors[!sectors$node_id %in% c("Unknown", "Mixed/", "Environmental/Other",
                  "Unknown/", "Host-associated/Other", "Engineered/Bioremediation"), ]
with_text$display <- paste(with_text$label, with_text$pct, sep = "\n")
host <- with_text$node_id == "Host-associated"
with_text$display[host] <- paste0("Host-\nassociated\n", with_text$pct[host])
radius <- ifelse(with_text$parent_id == "", .31, .763)
radius[host] <- .365
radius[with_text$node_id == "Mixed"] <- .354
radius[with_text$node_id == "Environmental"] <- .247
with_text$x <- radius * cos(with_text$theta)
with_text$y <- radius * sin(with_text$theta)
with_text$rotation <- 0
radial <- with_text$node_id %in% c("Mixed", "Engineered/Bioreactor", "Engineered/Other",
                                 "Host-associated/Mammals", "Host-associated/Plants")
angle <- with_text$theta[radial] * 180 / pi
with_text$rotation[radial] <- (angle + 90) %% 180 - 90
with_text$text_size <- ifelse(with_text$parent_id == "", 8.3, 7.5)
with_text$text_size[host] <- 8.1
with_text$text_size[with_text$node_id == "Mixed"] <- 7.1
with_text$face <- ifelse(with_text$parent_id == "", "bold", "plain")

# Short leaders free small wedges from label-width constraints.
callout <- data.frame(
  node_id = c("Environmental/Other", "Engineered/Bioremediation", "Host-associated/Other", "Unknown/"),
  text_x = c(-1.16, -.16, 1.10, 1.12), text_y = c(-.22, -1.125, -.62, .035),
  align = c(1, 1, 0, 0)
)
callout$theta <- sectors$theta[match(callout$node_id, sectors$node_id)]
callout$display <- with(sectors[match(callout$node_id, sectors$node_id), ],
                        paste(label, pct, sep = "\n"))
callout$ax <- cos(callout$theta)
callout$ay <- sin(callout$theta)
callout$bx <- 1.045 * callout$ax
callout$by <- 1.045 * callout$ay
callout$cx <- callout$text_x + ifelse(callout$align == 1, .028, -.028)

ink <- "#152536"
plot <- ggplot() +
  ggforce::geom_arc_bar(
    data = sectors, aes(x0 = 0, y0 = 0, r0 = inner, r = outer,
                         start = from, end = to, fill = node_id),
    n = 1440, colour = "white", linewidth = .21, show.legend = FALSE
  ) +
  scale_fill_manual(values = palette) +
  geom_text(data = with_text, aes(x, y, label = display, angle = rotation, fontface = face),
            family = font, size = with_text$text_size / ggplot2::.pt,
            colour = ink, lineheight = .95) +
  geom_segment(data = callout, aes(ax, ay, xend = bx, yend = by),
               colour = "#687581", linewidth = .24) +
  geom_segment(data = callout, aes(bx, by, xend = cx, yend = text_y),
               colour = "#687581", linewidth = .24) +
  geom_text(data = callout, aes(text_x, text_y, label = display, hjust = align),
            family = font, size = 7 / ggplot2::.pt, colour = ink, lineheight = .96) +
  annotate("text", x = -1.52, y = 1.13, label = "b", hjust = 0,
           family = font, fontface = "bold", colour = ink, size = 9.6 / ggplot2::.pt) +
  annotate("text", x = 0, y = 1.13, label = "Biome assignment for ESMAtlas proteins",
           family = font, colour = ink, size = 9.4 / ggplot2::.pt) +
  coord_fixed(xlim = c(-1.57, 1.47), ylim = c(-1.235, 1.195), expand = FALSE) +
  theme_void(base_family = font) +
  theme(plot.background = element_rect(fill = "white", colour = NA),
        plot.margin = margin(7, 5, 5, 5))

width_mm <- 136
height_mm <- 112
ggsave(file.path(output, "figure6b.png"), plot, device = ragg::agg_png,
       width = width_mm, height = height_mm, units = "mm", dpi = 300, bg = "white")
pdf <- file.path(output, "figure6b.pdf")
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf, width = width_mm / 25.4,
                    height = height_mm / 25.4, family = font, bg = "white")
} else {
  grDevices::cairo_pdf(pdf, width = width_mm / 25.4, height = height_mm / 25.4,
                       family = font, bg = "white")
}
tryCatch(print(plot), finally = invisible(grDevices::dev.off()))
