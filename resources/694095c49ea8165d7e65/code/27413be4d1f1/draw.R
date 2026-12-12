# Lalli et al., Nature Genetics (2026), Fig. 1c. DOI: 10.1038/s41588-026-02860-z
# Author R and count tables: https://github.com/mccoy-lab/1kgp_chm13_maps/tree/a18c837/figure_scripts/fig1_code/fig1b
# Run Rscript draw.R [plot-data.csv] [output-directory] with Arial, ggplot2, ragg, scales and systemfonts.
suppressPackageStartupMessages(library(ggplot2))
script_path <- normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)))
here <- dirname(script_path)
args <- commandArgs(trailingOnly = TRUE)
input <- if (length(args)) normalizePath(args[1]) else file.path(here, "plot-data.csv")
out <- if (length(args) >= 2L) args[2] else here
dir.create(out, recursive = TRUE, showWarnings = FALSE)
d <- read.csv(input, stringsAsFactors = FALSE)
stopifnot(all(c("threshold_fold", "population", "population_order", "reference", "continental_group",
                "intersecting_hotspots", "total_hotspots", "overlap_percent") %in% names(d)))
stopifnot(all(d$total_hotspots > 0), all(d$intersecting_hotspots >= 0),
          all(d$intersecting_hotspots <= d$total_hotspots),
          all(abs(d$overlap_percent - 100*d$intersecting_hotspots/d$total_hotspots) < 1e-8),
          !anyDuplicated(d[c("threshold_fold", "population", "reference")]))
references <- c("CHM13", "GRCh38")
colors <- c(AFR = "#D55E00", EAS = "#009E73", SAS = "#CC79A7", EUR = "#0072B2", AMR = "#E69F00")
order_key <- unique(d[c("population_order", "population")])
order_key <- order_key[order(order_key$population_order), ]
stopifnot(!anyNA(d), identical(sort(unique(d$reference)), references),
          all(table(d$population, d$threshold_fold, d$reference) == 1L),
          all(d$continental_group %in% names(colors)),
          !anyDuplicated(order_key$population_order), !anyDuplicated(order_key$population))
font <- "Arial"
font_path <- systemfonts::match_fonts(font)$path[1]
stopifnot(identical(systemfonts::font_info(path = font_path)$family[1], font))
d$reference <- factor(d$reference, levels = references)
d$continental_group <- factor(d$continental_group, levels = names(colors))
d$threshold <- factor(d$threshold_fold, levels = sort(unique(d$threshold_fold)),
                      labels = paste0(sort(unique(d$threshold_fold)), "×"))
# Small symmetric shifts keep near-tied circles and triangles visible on the same population tick.
d$x <- d$population_order + ifelse(d$reference == "CHM13", -.14, .14)
ink <- "#26303B"
data_breaks <- seq(floor(min(d$overlap_percent)/5)*5, ceiling(max(d$overlap_percent)/5)*5, by = 5)
plot <- ggplot(d, aes(x = x, y = overlap_percent)) +
  geom_line(aes(group = population), linewidth = .34, colour = ink, alpha = .44) +
  geom_point(aes(fill = continental_group, shape = reference), size = 1.52, stroke = .17, colour = ink) +
  scale_fill_manual(values = scales::alpha(colors, .84), name = "Continental group", drop = FALSE) +
  scale_shape_manual(values = c(CHM13 = 21, GRCh38 = 24), name = "1KGP map") +
  guides(fill = guide_legend(order = 1, override.aes = list(shape = 22, size = 2.15, stroke = .13)),
         shape = guide_legend(order = 2, override.aes = list(fill = ink, size = 1.85))) +
  facet_wrap(vars(threshold), nrow = 1) +
  scale_x_continuous("Population", breaks = order_key$population_order, labels = order_key$population,
                     expand = expansion(add = .6)) +
  scale_y_continuous("Hotspots overlapping DMC1 peaks (%)", breaks = data_breaks,
                     expand = expansion(mult = c(.05, .07))) +
  theme_classic(base_size = 7.5, base_family = font) +
  theme(text = element_text(colour = ink),
        axis.text = element_text(size = 6.3, colour = ink),
        axis.text.x = element_text(angle = 90, vjust = .5, hjust = 1, size = 6.05),
        axis.title = element_text(size = 8, face = "bold"),
        axis.title.x = element_text(margin = margin(t = 1.5)),
        axis.title.y = element_text(margin = margin(r = 3.0)),
        axis.line = element_line(linewidth = .26, colour = "#69737B"),
        axis.ticks = element_line(linewidth = .21, colour = "#69737B"),
        axis.ticks.length = grid::unit(.72, "mm"),
        strip.background = element_rect(fill = "white", colour = "#899198", linewidth = .25),
        strip.text = element_text(size = 8.2, face = "bold", margin = margin(2,0,2,0)),
        panel.spacing.x = grid::unit(1.7, "mm"),
        legend.position = "bottom", legend.direction = "horizontal",
        legend.box = "horizontal", legend.title = element_text(size = 7, face = "bold"),
        legend.text = element_text(size = 7), legend.key.size = grid::unit(3, "mm"),
        legend.key.spacing.x = grid::unit(.9, "mm"), legend.spacing.x = grid::unit(3, "mm"),
        legend.margin = margin(0,0,0,0), legend.box.spacing = grid::unit(1, "mm"),
        plot.margin = margin(2,3,2,2, unit = "mm"))
width <- 183
height <- 66
png_path <- file.path(out, "figure.png")
auth <- Sys.getenv("BIOFIGURE_RENDER_AUTHORIZATION")
if (nzchar(auth)) {
  skill <- normalizePath(Sys.getenv("BIOFIGURE_SKILL_ROOT"))
  helper <- file.path(skill, "scripts", "figure_style.R")
  source(helper, local = TRUE)
  spec <- file.path(here, "evidence", "design-spec.yaml")
  allowed <- unlist(yaml::read_yaml(spec)$text_contract$allowed_text, use.names = FALSE)
  boxes <- data.frame(id = c("data","labels","legend"),
                      x = c(12,12,12), y = c(7,46.8,60),
                      w = c(167,167,158), h = c(39.7,12.9,4.8))
  bf_render_png(plot, png_path, bf_font(font), allowed, width, height, width,
                c(script_path, input, helper, spec, file.path(here, "evidence", "source-lock.json")),
                boxes = boxes, min_text_pt = 6, authorization = auth, skill_root = skill,
                publication_size_class = "double-column")
} else {
  ggsave(png_path, plot, width = width, height = height, units = "mm",
         dpi = 300, device = ragg::agg_png, bg = "white")
}
pdf_path <- file.path(out, "figure.pdf")
if (capabilities("aqua")) {
  grDevices::quartz(type = "pdf", file = pdf_path, width = width/25.4, height = height/25.4,
                    family = font, bg = "white")
} else {
  grDevices::cairo_pdf(pdf_path, width = width/25.4, height = height/25.4, family = font, bg = "white")
}
tryCatch(print(plot), finally = invisible(grDevices::dev.off()))
