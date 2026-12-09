#!/usr/bin/env Rscript
# Rscript draw_fig4d.R [fig4d-plot-data.csv] [output_directory]
# Rebuild Zebell et al. (Nature, 2025), Fig. 4d, leftmost subplot.
library(ggplot2)

file_arg <- grep("^--file=", commandArgs(), value = TRUE)
here <- dirname(normalizePath(sub("^--file=", "", file_arg), mustWork = TRUE))
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 2) stop("Usage: Rscript draw_fig4d.R [csv] [output_directory]")
csv <- if (length(args) > 0) args[1] else file.path(here, "fig4d-plot-data.csv")
out <- if (length(args) > 1) args[2] else here
dir.create(out, recursive = TRUE, showWarnings = FALSE)

font <- "Arial"
faces <- data.frame(weight = c("normal", "bold", "normal"), italic = c(FALSE, FALSE, TRUE))
for (i in seq_len(nrow(faces))) {
  font_face <- systemfonts::match_fonts(font, weight = faces$weight[i], italic = faces$italic[i])
  if (systemfonts::font_info(path = font_face$path, index = font_face$index)$family != font) {
    stop("This figure requires Arial.")
  }
}
data <- read.csv(csv, stringsAsFactors = FALSE)
values <- c("x","x_lower","x_upper","y","y_lower","y_upper")
key <- c("sep_genotype", "season")
if (!all(c(values, key) %in% names(data)) || nrow(data) < 3L ||
    anyNA(data[c(values, key)]) || anyDuplicated(data[key]) ||
    any(!is.finite(as.matrix(data[values])) | as.matrix(data[values]) <= 0) ||
    any(data$x_lower > data$x | data$x_upper < data$x |
        data$y_lower > data$y | data$y_upper < data$y)) {
  stop("Expected unique genotype–season pairs with positive estimates and valid 95% intervals.")
}

# The source uses the leading singular vector, which treats both axes as measured.
log_values <- log(as.matrix(data[c("x", "y")]))
centre <- colMeans(log_values)
direction <- svd(sweep(log_values, 2, centre))$v[, 1]
slope <- direction[2] / direction[1]
intercept <- centre[2] - slope * centre[1]
lims <- c(.0025, 150)
fit <- data.frame(x = exp(seq(log(lims[1]), log(lims[2]), length.out = 120)))
fit$y <- exp(intercept + slope * log(fit$x))

labels <- data.frame(
  sep_genotype = c("WW", "MW", "MM8"), season = c("Summer 22", "Fall 22", "Summer 22"),
  text = c("<i>EJ2 J2</i><br>Summer 2022", "<i>EJ2 j2</i><br>Autumn 2022",
           "<i>EJ2</i><sup>pro8</sup> <i>j2</i><br>Summer 2022"),
  label_x = c(.040, .044, 18), label_y = c(.0090, 6.1, .29),
  lead_x = c(.047, .077, 16), lead_y = c(.015, 3.65, .45)
)
idx <- match(paste(labels$sep_genotype, labels$season), paste(data$sep_genotype, data$season))
if (anyNA(idx)) stop("A published annotation pair is missing from the input.")
labels$x <- data$x[idx]
labels$y <- data$y[idx]

ink <- "#1C3145"
p <- ggplot(data, aes(x, y)) +
  geom_abline(slope = 1, intercept = 0, colour = "#AFB9BD", linewidth = .31,
              linetype = "dotted") +
  geom_segment(aes(x = x_lower, xend = x_upper, yend = y),
               colour = "#42888B", linewidth = .25, alpha = .45) +
  geom_segment(aes(xend = x, y = y_lower, yend = y_upper),
               colour = "#42888B", linewidth = .25, alpha = .45) +
  geom_line(data = fit, aes(x, y), inherit.aes = FALSE, colour = "#174C56",
            linewidth = .54, linetype = "dashed") +
  geom_point(size = 1.30, shape = 21, fill = "#267E82",
             colour = "white", stroke = .15, alpha = .94) +
  geom_segment(data = labels, aes(lead_x, lead_y, xend = x, yend = y),
               inherit.aes = FALSE, colour = "#30495B", linewidth = .28) +
  geom_point(data = labels, shape = 21, fill = "#163F53", colour = "white",
             size = 2.12, stroke = .25) +
  ggtext::geom_richtext(
    data = labels, aes(label_x, label_y, label = text), inherit.aes = FALSE,
    label.color = NA, fill = NA, label.padding = grid::unit(rep(0, 4), "mm"),
    colour = ink, family = font, size = 7.4 / ggplot2::.pt, lineheight = .99
  ) +
  scale_x_log10(breaks = c(.01,.1,1,10,100), labels = c("0.01", "0.1", "1", "10", "100"),
                expand = expansion(mult = 0)) +
  scale_y_log10(breaks = c(.01,.1,1,10,100), labels = c("0.01", "0.1", "1", "10", "100"),
                expand = expansion(mult = 0)) +
  annotation_logticks(sides = "lb", colour = "#3C5361", linewidth = .23,
                      short = grid::unit(.65, "mm"), mid = grid::unit(.95, "mm"),
                      long = grid::unit(1.2, "mm")) +
  coord_fixed(xlim = lims, ylim = lims, expand = FALSE) +
  labs(x = "Branching events in<br><i>PLT3 PLT7</i> background",
       y = "Branching events in<br><i>plt3/+ PLT7</i> background", tag = "d") +
  theme_classic(base_family = font, base_size = 8) +
  theme(
    text = element_text(colour = ink),
    axis.text = element_text(colour = ink, size = 7.6),
    axis.title.x = ggtext::element_markdown(margin = margin(t = 6), lineheight = 1.05),
    axis.title.y = ggtext::element_markdown(margin = margin(r = 6), lineheight = 1.05),
    axis.line = element_blank(), axis.ticks = element_blank(),
    panel.border = element_rect(fill = NA, colour = "#3C5361", linewidth = .36),
    plot.tag = element_text(face = "bold", size = 9.3, hjust = 0, vjust = 1),
    plot.tag.position = c(.035,.994),
    plot.margin = margin(11, 10, 8, 10)
  )

width <- 105
height <- 105
ggsave(file.path(out, "figure4d-left.png"), p, device = ragg::agg_png,
       width = width, height = height, units = "mm", dpi = 300, bg = "white")
pdf <- file.path(out, "figure4d-left.pdf")
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf, width = width/25.4, height = height/25.4,
                    family = font, bg = "white")
} else {
  grDevices::cairo_pdf(pdf, width = width/25.4, height = height/25.4, family = font, bg = "white")
}
tryCatch(print(p), finally = invisible(grDevices::dev.off()))
