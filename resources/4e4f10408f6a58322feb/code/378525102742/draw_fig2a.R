# scMAGCA, Nature Communications (2026), Fig. 2a.
# Rscript draw_fig2a.R [fig2a-plot-data.csv] [output-directory]
# Source notebook and vertical_cite.xlsx: https://github.com/zemingzhou30/scMAGCA
suppressPackageStartupMessages(library(ggplot2))
args <- commandArgs(trailingOnly = TRUE)
script <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)))
here <- dirname(script)
csv <- if (length(args)) normalizePath(args[1]) else file.path(here, "fig2a-plot-data.csv")
out <- if (length(args) == 2L) args[2] else here
dir.create(out, recursive = TRUE, showWarnings = FALSE)
d <- read.csv(csv, check.names = FALSE, na.strings = "", fileEncoding = "UTF-8")
metrics <- c("AMI", "NMI", "ARI", "ACC")
capabilities <- c("RNA+ADT", "RNA+ATAC", "RNA+ADT+ATAC")
# The authors' display maps the suffixes 6 and 5 to printed IDs 5 and 6.
display_order <- c(1:4, 6, 5, 7:14)
required <- c("id", capabilities, paste0("RANK", 1:4), paste0("STAR", 1:4),
              unlist(lapply(c(metrics, "TIME"), paste0, display_order)))
stopifnot(all(required %in% names(d)), nrow(d) > 1L, !anyNA(d$id), !anyDuplicated(d$id))
base <- c(Method = "#465368", "RNA +" = "#53657A", "Mean rank" = "#332288",
          AMI = "#117733", NMI = "#4477AA", ARI = "#AA3377", ACC = "#A54B2F",
          "P value" = "#53657A", Runtime = "#9C771C")
bin <- data.frame(label = names(base),
                  slots = c(1, 3, 4, 14, 14, 14, 14, 4, 14),
                  pitch = c(16.6, 3, 3.3, rep(1.78, 4), 3.2, 1.78))
bin$width <- bin$slots * bin$pitch
bin$left <- 1.3 + c(0, head(cumsum(bin$width + 0.5), -1))
bin$right <- bin$left + bin$width
bin$middle <- (bin$left + bin$right)/2
bin$color <- unname(base)
bin$heading <- ifelse(bin$label == "Runtime", "Time (log s)", bin$label)
slot <- function(block) {
  b <- bin[bin$label == block, ]
  b$left + (seq_len(b$slots) - 0.5)*b$pitch
}
row_y <- 7.15 + (seq_len(nrow(d))-1)*2.75
bottom_y <- max(row_y) + 2.4
rank_cols <- paste0("RANK", seq_along(metrics))
rank_max <- nrow(d)
rank <- do.call(rbind, lapply(seq_along(metrics), function(j) {
  v <- d[[rank_cols[j]]]
  stopifnot(all(is.na(v) | (is.finite(v) & v >= 1 & v <= rank_max)))
  x <- slot("Mean rank")[j] - 1.3
  data.frame(xmin = x, xmax = x + 2.6*v/rank_max,
             guide = x + 2.6, y = row_y, ymin = row_y - .46, ymax = row_y + .46)
}))
scale_column <- function(v) {
  if (all(is.na(v))) return(v)
  stopifnot(all(is.na(v) | is.finite(v)))
  if (min(v, na.rm = TRUE) == max(v, na.rm = TRUE)) return(ifelse(is.na(v), NA, .5))
  funkyheatmap::scale_minmax(v)
}
make_marks <- function(block, field) {
  values <- vapply(paste0(field, display_order), function(k) scale_column(d[[k]]), numeric(nrow(d)))
  z <- as.vector(values)
  hues <- grDevices::colorRampPalette(c("#FAFAFA", base[block]), space = "Lab")(101)
  data.frame(x = rep(slot(block), each = nrow(d)), y = rep(row_y, length(display_order)),
             z = z, fill = hues[1 + round(100*z)], edge = unname(base[block]))
}
scores <- setNames(lapply(metrics, function(m) make_marks(m,m)), metrics)
rounds <- rbind(scores$AMI, scores$ARI, make_marks("Runtime","TIME"))
rounds <- rounds[!is.na(rounds$z), ]
rounds$r <- .14 + .55*rounds$z
squares <- rbind(scores$NMI, scores$ACC)
squares <- squares[!is.na(squares$z), ]
# Use physical rounded-square vertices so a one-to-one aspect ratio is retained.
squares$half <- .69 * pmin(1, .24 + .76*squares$z/.8)
squares$corner <- squares$half * (0.93 - .71*pmax(0, (squares$z - .8)/.2))
angles <- pi * (rep(0:3, each = 6)/2 + rep(seq(0, .5, length.out = 6), 4))
polygons <- do.call(rbind, lapply(seq_len(nrow(squares)), function(i) {
  a <- squares[i, ]
  center <- a$half - a$corner
  data.frame(x = a$x + rep(c(center,-center,-center,center), each = 6) + a$corner*cos(angles),
             y = a$y + rep(c(center,center,-center,-center), each = 6) + a$corner*sin(angles),
             fill = a$fill, edge = a$edge, id = i)
}))
names_in_plot <- data.frame(x = bin$left[1] + .2, y = row_y, label = d$id)
labels <- do.call(rbind, lapply(seq_along(capabilities), function(j) {
  stopifnot(is.logical(d[[capabilities[j]]]))
  data.frame(x = slot("RNA +")[j], y = row_y, flag = d[[capabilities[j]]])
}))
check <- labels[which(labels$flag), ]
cross <- labels[which(!labels$flag), ]
stars <- do.call(rbind, lapply(seq_along(metrics), function(j) {
  data.frame(x = slot("P value")[j], y = row_y, label = d[[paste0("STAR", j)]])
}))
subset_stars <- stars[!is.na(stars$label), ]
ticks <- do.call(rbind, lapply(setdiff(bin$label, "Method"), function(block) {
  label <- switch(block, "RNA +" = c("ADT","ATAC","Both"), "Mean rank" = metrics,
                  "P value" = metrics, as.character(seq_along(display_order)))
  data.frame(x = slot(block), y = bottom_y, label = label)
}))
legend_y <- bottom_y + 7.55
width_mm <- 183
height_mm <- legend_y + 2.5
stopifnot(abs(height_mm - 58.1) < 1e-7, tail(bin$right, 1) < width_mm)
ink <- "#28313E"
font <- "Arial"
t_size <- 5.3/.pt
lm <- data.frame(x = c(32, 38.7, 46.8), y = legend_y, z = c(0,.5,1))
lm$r <- .14 + .55*lm$z
# A native grid grob keeps the rounded corners identical in PNG and vector PDF.
# Coordinates are normalized to the same full plotting viewport as all other marks.
stopifnot(max(squares$half) < min(bin$pitch[bin$slots == 14])/2,
          all(polygons$x > 0 & polygons$x < width_mm),
          all(polygons$y > 0 & polygons$y < height_mm))
rounded_glyphs <- grid::polygonGrob(
  x = polygons$x/width_mm, y = 1 - polygons$y/height_mm,
  id = polygons$id, default.units = "npc",
  gp = grid::gpar(fill = squares$fill, col = squares$edge,
                  lwd = .15*.pt, linejoin = "round")
)
circle_glyphs <- function(data) {
  grid::circleGrob(x = data$x/width_mm, y = 1 - data$y/height_mm,
                   r = grid::unit(data$r, "mm"), default.units = "npc",
                   gp = grid::gpar(col = data$edge, fill = data$fill, lwd = .15*.pt))
}
plot <- ggplot() +
  geom_rect(data = bin, aes(xmin = left, xmax = right, ymin = 1, ymax = 4.8, fill = color)) +
  geom_rect(data = rank, aes(xmin = xmin, xmax = guide, ymin = ymin, ymax = ymax),
            fill = "#F0EDF7", na.rm = TRUE) +
  geom_rect(data = rank, aes(xmin = xmin, xmax = xmax, ymin = ymin, ymax = ymax),
            fill = base["Mean rank"], na.rm = TRUE) +
  annotation_custom(circle_glyphs(rounds)) +
  annotation_custom(rounded_glyphs) +
  geom_segment(data = check, aes(x = x-.46, xend = x-.13, y = y+.02, yend = y+.37),
               linewidth = .19, colour = "#35564D", lineend = "round") +
  geom_segment(data = check, aes(x = x-.13, xend = x+.53, y = y+.37, yend = y-.42),
               linewidth = .19, colour = "#35564D", lineend = "round") +
  geom_segment(data = cross, aes(x = x-.33, xend = x+.33, y = y-.33, yend = y+.33),
               linewidth = .16, colour = "#687584", lineend = "round") +
  geom_segment(data = cross, aes(x = x+.33, xend = x-.33, y = y-.33, yend = y+.33),
               linewidth = .16, colour = "#687584", lineend = "round") +
  geom_text(data = bin, aes(x = middle, y = 2.9, label = heading), size = 6.1/.pt,
            family = font, colour = "white", fontface = "bold") +
  geom_text(data = names_in_plot, aes(x, y, label = label), family = font,
            hjust = 0, size = 5.5/.pt, colour = ink) +
  geom_text(data = subset_stars, aes(x, y, label = label), family = font,
            size = t_size, colour = ink) +
  geom_text(data = ticks, aes(x, y, label = label), angle = 50, hjust = 1, vjust = .5,
            family = font, size = t_size, colour = ink) +
  annotation_custom(circle_glyphs(transform(lm, edge = ink, fill = "#E0E5EC"))) +
  geom_text(data = transform(lm, label = as.character(z)), aes(x = x + 1.2, y, label = label),
            size = 5.5/.pt, family = font, colour = ink, hjust = 0) +
  annotate("text", x = 1.5, y = legend_y, label = "Scaled within dataset", hjust = 0,
           size = 5.5/.pt, family = font, colour = ink) +
  annotate("text", x = c(64, 89, 111, 134), y = legend_y, hjust = 0,
           label = c("ns ≥ 0.05","* < 0.05","** < 0.01","*** < 0.001"),
           size = 5.5/.pt, family = font, colour = ink) +
  scale_fill_identity() + scale_colour_identity() +
  scale_y_reverse(limits = c(height_mm, 0), expand = c(0, 0)) +
  scale_x_continuous(limits = c(0, width_mm), expand = c(0,0)) +
  coord_fixed() +
  theme_void(base_family = font) +
  theme(plot.background = element_rect(fill = "white", colour = NA))

png <- file.path(out, "figure2a.png")
pdf <- file.path(out, "figure2a.pdf")
authorization <- Sys.getenv("BIOFIGURE_RENDER_AUTHORIZATION")
if (nzchar(authorization)) {
  skill <- normalizePath(Sys.getenv("BIOFIGURE_SKILL_ROOT"), mustWork = TRUE)
  helper <- file.path(skill, "scripts", "figure_style.R")
  sys.source(helper, envir = environment())
  spec <- file.path(here, "evidence", "design-spec.yaml")
  allowed <- unlist(yaml::read_yaml(spec)$text_contract$allowed_text, use.names = FALSE)
  regions <- data.frame(id = c("data","labels","legend"), x = c(18,1,1), y = c(5.1,5.1,53),
                        w = c(164,16.8,151), h = c(40.9,40.9,4.8))
  bf_render_png(plot, png, bf_font(font), allowed, width_mm, height_mm, width_mm,
                c(script,csv,helper,spec,file.path(here,"evidence","source-lock.json")), boxes = regions,
                heading_authorization = "Metric, modality and summary group headers.",
                min_text_pt = 5.25,
                text_size_authorization = "Dense two-column benchmark with 70 dataset columns; all glyph and label bounds checked at final size.",
                authorization = authorization, skill_root = skill, publication_size_class = "double-column")
} else {
  ggsave(png, plot, width = width_mm, height = height_mm, units = "mm",
         dpi = 300, device = ragg::agg_png, bg = "white")
}
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf, width = width_mm/25.4, height = height_mm/25.4,
                    family = font, bg = "white")
} else {
  grDevices::cairo_pdf(pdf, width = width_mm/25.4, height = height_mm/25.4, family = font)
}
tryCatch(print(plot), finally = invisible(grDevices::dev.off()))
