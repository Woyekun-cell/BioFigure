# Draw a circular average-linkage dendrogram, count annulus, and focus arc.
# Usage: Rscript draw_figure.R INPUT_DIR OUTPUT_DIR [CUT_HEIGHT]
# Inputs: correlation.csv, membership.csv, labels.csv, each keyed by region.

read_inputs <- function(input_dir) {
  read_table <- function(name, classes) {
    read.csv(file.path(input_dir, name), check.names = FALSE, na.strings = "",
             stringsAsFactors = FALSE, fileEncoding = "UTF-8", colClasses = classes)
  }
  correlation <- read_table("correlation.csv", c(region = "character"))
  membership <- read_table("membership.csv", c(region = "character", cluster = "character"))
  labels <- read_table("labels.csv", c(region = "character", focus = "logical"))
  if (names(correlation)[1] != "region" ||
      !identical(names(membership), c("region", "cluster")) ||
      !identical(names(labels), c("region", "focus")) ||
      !is.logical(labels$focus) || anyNA(labels$focus) || sum(labels$focus) > 1L) {
    stop("Expected region-keyed matrix, membership and labels with at most one TRUE focus.")
  }
  matrix <- as.matrix(correlation[-1])
  rownames(matrix) <- correlation$region
  list(correlation = matrix, membership = setNames(as.character(membership$cluster), membership$region),
       labels = labels$region, focus = labels$region[labels$focus])
}

plan_dendrogram <- function(correlation, membership, labels = character(), focus = NULL, cut_height = 0.5) {
  regions <- rownames(correlation)
  if (!is.matrix(correlation) || !is.numeric(correlation) || nrow(correlation) < 2L ||
      is.null(regions) || !identical(regions, colnames(correlation)) ||
      anyNA(regions) || any(!nzchar(regions)) || anyDuplicated(regions)) {
    stop("Correlation must be a numeric square matrix with identical unique row and column IDs.")
  }
  tolerance <- 1e-12
  if (any(!is.finite(correlation)) || any(abs(correlation) > 1 + tolerance) ||
      max(abs(diag(correlation) - 1)) > tolerance ||
      max(abs(correlation - t(correlation))) > tolerance) {
    stop("Correlation must be finite, symmetric and in [-1, 1], with a unit diagonal.")
  }
  if (is.null(names(membership)) || anyDuplicated(names(membership)) ||
      !setequal(names(membership), regions) || anyNA(membership) || any(!nzchar(membership))) {
    stop("Membership must assign one named cluster to every matrix region.")
  }
  if (length(cut_height) != 1L || !is.finite(cut_height) || cut_height < 0 || cut_height > 2) {
    stop("Cut height must be one number between 0 and 2.")
  }
  if (anyNA(labels) || anyDuplicated(labels) || !all(labels %in% regions) ||
      length(focus) > 1L || !all(focus %in% regions)) {
    stop("Every displayed label and the optional focus must identify one known region.")
  }
  distances <- 1 - correlation
  distances[distances < 0] <- 0
  tree <- hclust(as.dist(distances), method = "average")
  # Exact or near-exact ties can invert consecutive heights by floating-point noise.
  if (any(diff(tree$height) < -tolerance)) stop("Average linkage returned a non-monotone hierarchy.")
  tree$height <- cummax(tree$height)
  groups <- cutree(tree, h = cut_height)
  membership <- membership[regions]
  partition <- unique(data.frame(calculated = groups, supplied = membership, row.names = NULL))
  if (anyDuplicated(partition$calculated) || anyDuplicated(partition$supplied)) {
    stop("Supplied membership disagrees with average-linkage clustering at the chosen cut height.")
  }
  order <- tree$labels[tree$order]
  runs <- rle(unname(membership[order]))
  if (anyDuplicated(runs$values)) stop("Each cluster must occupy one contiguous run of tree leaves.")
  edges <- c(0, cumsum(runs$lengths))
  bands <- data.frame(cluster = runs$values, xmin = head(edges, -1), xmax = tail(edges, -1), n = runs$lengths)
  label_ids <- order[order %in% union(labels, focus)]
  text <- data.frame(region = label_ids, x = match(label_ids, order) - 0.5,
                     focus = label_ids %in% focus)
  focus_cluster <- unname(membership[focus])
  list(tree = tree, order = order, bands = bands, labels = text,
       focus_cluster = focus_cluster, cut_height = cut_height)
}

cluster_colors <- function(bands, focus_cluster) {
  i <- seq_len(nrow(bands))
  fill <- grDevices::hcl(
    h = rep_len(c(223, 170, 249, 191, 221, 164, 256), length(i)),
    c = rep_len(c(32, 26, 31, 30, 20), length(i)),
    l = rep_len(c(78, 58, 69, 83, 64, 76), length(i)),
    fixup = TRUE)
  fill[bands$cluster %in% focus_cluster] <- "#0D839B"
  fill
}

plot_dendrogram <- function(plan) {
  band <- plan$bands
  n <- length(plan$order)
  labels <- plan$labels
  focus_band <- band[band$cluster %in% plan$focus_cluster, , drop = FALSE]
  colors <- cluster_colors(band, plan$focus_cluster)
  ink <- "#233645"
  focus_ink <- "#006478"
  branch_colors <- grDevices::rgb(t(grDevices::col2rgb(colors) * 0.77), maxColorValue = 255)
  groups_in_order <- rep(seq_len(nrow(band)), band$n)
  dend <- dendextend::color_branches(as.dendrogram(plan$tree), clusters = groups_in_order,
                                    col = branch_colors)
  gap <- 1.25
  rotation <- if (nrow(focus_band)) (73 + focus_band$xmin * (360 - gap) / n) %% 360 else 75

  label_angles <- (rotation - labels$x * (360 - gap) / n) * pi / 180
  distributed_labels <- any(cos(label_angles) < -0.25) || any(nchar(labels$region) > 8)
  xlim <- if (distributed_labels || !nrow(focus_band)) c(-1.11, 1.11) else c(-0.721, 1.022)
  ylim <- if (distributed_labels || !nrow(focus_band)) c(-1.11, 1.11) else c(-0.966, 0.966)
  graphics::par(mar = rep(0, 4), family = "Arial", ps = 8, lwd = 0.65, bg = "white")
  circlize::circos.clear()
  on.exit(circlize::circos.clear(), add = TRUE)
  circlize::circos.par(start.degree = rotation, gap.after = gap, clock.wise = TRUE,
                      cell.padding = rep(0, 4), track.margin = c(0, 0),
                      canvas.xlim = xlim, canvas.ylim = ylim,
                      unit.circle.segments = 1000, points.overflow.warning = TRUE)
  circlize::circos.initialize("tree", xlim = c(0, n))

  # The outer arc brackets the focus cluster, using the same edges as its band.
  circlize::circos.track(ylim = c(0, 1), track.height = 0.043, bg.border = NA,
    panel.fun = function(x, y) {
      if (!nrow(focus_band)) return(invisible(NULL))
      circlize::circos.lines(c(focus_band$xmin, focus_band$xmax), c(0.76, 0.76),
                            straight = FALSE, col = focus_ink, lwd = 2.65)
      key_pos <- focus_band$xmin + 0.13 * focus_band$n
      focus_label <- sub("^([0-9]+)$", "C\\1", focus_band$cluster)
      circlize::circos.text(key_pos, 0.04, focus_label, facing = "inside",
                            niceFacing = TRUE, col = focus_ink, font = 2, cex = 1.04)
    })

  # Reserve a distinct outer annotation lane regardless of the number of labels.
  if (nrow(labels)) {
    circlize::circos.labels(rep("tree", nrow(labels)), labels$x, labels$region,
                           side = "outside", facing = "clockwise", niceFacing = TRUE,
                           cex = 1.01, font = ifelse(labels$focus, 2, 1),
                           col = ifelse(labels$focus, focus_ink, ink),
                           line_col = "#4F6572", line_lwd = 0.67, padding = 0.44,
                           connection_height = circlize::mm_h(5.8),
                           labels_height = circlize::mm_h(14))
  }
  circlize::circos.track(ylim = c(0, 1), track.height = 0.129, bg.border = NA,
    panel.fun = function(x, y) {
      circlize::circos.rect(band$xmin, 0, band$xmax, 1, col = colors,
                           border = "#F7FBFD", lwd = 0.64)
      for (edge in c(0, 1)) {
        circlize::circos.lines(c(0, n), rep(edge, 2), straight = FALSE, col = ink, lwd = 0.94)
      }
      if (any(labels$focus)) {
        circlize::circos.points(labels$x[labels$focus], .80, pch = 21, cex = .82,
                                bg = "#FFFFFF", col = focus_ink)
      }
    })

  height <- max(plan$tree$height)
  circlize::circos.track(ylim = c(0, max(height, .Machine$double.eps)),
                        track.height = 0.415, track.margin = c(0, 0.013), bg.border = NA,
    panel.fun = function(x, y) {
      graphics::par(col = ink, lwd = 0.83)
      circlize::circos.dendrogram(dend, max_height = max(height, .Machine$double.eps))
    })
  invisible(NULL)
}

render_figure <- function(plan, output_dir, width_mm = 140, height_mm = 156) {
  dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)
  device_draw <- function(open) {
    open()
    on.exit(grDevices::dev.off())
    plot_dendrogram(plan)
  }
  device_draw(function() ragg::agg_png(file.path(output_dir, "figure.png"),
                                       width = width_mm, height = height_mm, units = "mm",
                                       res = 300, background = "white"))
  device_draw(function() {
    pdf <- file.path(output_dir, "figure.pdf")
    if (capabilities("aqua")) {
      grDevices::quartz(type = "pdf", file = pdf, width = width_mm / 25.4,
                        height = height_mm / 25.4, family = "Arial", bg = "white")
    } else {
      grDevices::cairo_pdf(pdf, width = width_mm / 25.4, height = height_mm / 25.4,
                          family = "Arial", bg = "white")
    }
  })
  write.csv(plan$bands, file.path(output_dir, "bands.csv"), row.names = FALSE)
  write.csv(data.frame(region = plan$order, ordinal = seq_along(plan$order)),
            file.path(output_dir, "tip-order.csv"), row.names = FALSE)
  writeLines(capture.output(sessionInfo()), file.path(output_dir, "session-info.txt"))
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (!length(args) %in% 2:3) stop("Usage: Rscript draw_figure.R INPUT_DIR OUTPUT_DIR [CUT_HEIGHT]")
  inputs <- read_inputs(args[1])
  inputs$cut_height <- if (length(args) == 3L) as.numeric(args[3]) else 0.5
  render_figure(do.call(plan_dendrogram, inputs), args[2])
}
