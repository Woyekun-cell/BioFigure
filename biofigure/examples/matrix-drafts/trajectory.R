# Gallery cc93616437c3e7145a41: shared trajectory rows and split association matrix.
# Here the two triangles represent group-specific correlations of visit means.
visit <- as.numeric(d[[cfg$mapping$time]])
times <- sort(unique(visit))
p <- array(NA_real_, c(ncol(values), length(times), 2), dimnames = list(cfg$features, times, cfg$groups))
for (g in cfg$groups) for (t in seq_along(times)) {
  sub <- values[group == g & visit == times[t], , drop = FALSE]
  if (nrow(sub)) p[, t, g] <- colMeans(sub, na.rm = TRUE)
}
p[!is.finite(p)] <- NA_real_
z <- standardize(cbind(p[, , 1], p[, , 2]))
complete <- which(rowSums(!is.finite(z)) == 0)
tree <- NULL
ord <- complete
clusters <- list()
if (length(complete) > 1) {
  distances <- dist(z[complete, , drop = FALSE])
  tree <- hclust(distances, method = "average")
  ord <- complete[tree$order]
  # Cut at the largest jump in merge height. Flat or two-leaf trees remain one cluster.
  jumps <- diff(tree$height)
  k <- if (length(jumps) && max(jumps) > 0) length(complete) - which.max(jumps) else 1L
  membership <- cutree(tree, k = k)[tree$order]
  clusters <- split(seq_along(ord), factor(membership, levels = unique(membership)))
}
ord <- c(ord, setdiff(seq_len(nrow(z)), complete))
n <- length(ord)
cluster_ids <- rep(NA_integer_, n)
medoids <- integer()
for (g in seq_along(clusters)) {
  members <- clusters[[g]]
  cluster_ids[members] <- g
  delta <- as.matrix(distances)[tree$order[members], tree$order[members], drop = FALSE]
  medoids <- c(medoids, members[which.min(rowSums(delta))])
}
selected <- match(cfg$highlights, cfg$features[ord])
marks <- if (length(selected)) sort(selected) else medoids
write.csv(data.frame(feature = cfg$features[ord], cluster = cluster_ids,
                     entered_tree = ord %in% complete, labelled = seq_len(n) %in% marks,
                     cluster_medoid = seq_len(n) %in% medoids), "feature-annotations.csv",
          row.names = FALSE, na = "")
if (!is.null(tree)) jsonlite::write_json(list(merge = tree$merge, height = tree$height,
       labels = tree$labels, leaf_order = tree$labels[tree$order]), "tree.json", digits = NA)
rho <- matrix(NA_real_, nrow(z), nrow(z), dimnames = list(cfg$features[ord], cfg$features[ord]))
counts <- rho
for (i in seq_len(nrow(rho))) for (j in seq_len(i - 1L)) {
  same <- apply(is.finite(p[ord[c(i, j)], , , drop = FALSE]), 2, all)
  counts[i,j] <- counts[j,i] <- sum(same)
  if (sum(same) < 8) next
  for (g in 1:2) {
    a <- p[ord[i], same, g]; b <- p[ord[j], same, g]
    if (length(unique(a)) > 1 && length(unique(b)) > 1) {
      if (g == 1) rho[j,i] <- cor(a,b,method="spearman") else rho[i,j] <- cor(a,b,method="spearman")
    }
  }
}
if (!any(is.finite(rho))) stop("No comparable feature pair with eight common visits and nonconstant trajectories")
write.csv(rho, "triangles.csv", na = "")
write.csv(counts, "common-visits.csv", na = "")
colnames(z) <- paste(rep(cfg$groups, each = length(times)), rep(times, 2), sep = " / ")
write.csv(z[ord, , drop = FALSE], "profiles.csv", na = "")
cell <- min(5, 128 / (2 * length(times) + nrow(z)))
if (cell < 2.6) stop("More features or visits than this labelled layout can display; split the scientific question")
trajectory <- function(g) {
  block <- z[ord, (g - 1) * length(times) + seq_along(times), drop = FALSE]
  colnames(block) <- times
  branch_space <- if (g == 1 && !is.null(tree))
    rowAnnotation(Branches = anno_empty(width = mm(11), border = FALSE), show_annotation_name = FALSE) else NULL
  heat(block, paste("Profile", g), z_palette(z), cell, show_row_names = FALSE,
       left_annotation = branch_space, rect_gp = gpar(col = "#FFFFFF", lwd = .3),
       column_labels = paste0(times, if (tolower(cfg$mapping$time) %in% c("hours","hour")) " h" else ""),
       column_title = cfg$groups[g], column_title_gp = gp(8), show_heatmap_legend = FALSE)
}
mark_annotation <- if (length(marks)) rowAnnotation(Features = anno_mark(
    at = marks, labels = rownames(rho)[marks], labels_gp = gp(), link_width = mm(3),
    link_gp = gpar(col = "#465563", lwd = .75)), show_annotation_name = FALSE) else NULL
plot <- trajectory(1) + trajectory(2) + heat(rho, "Spearman rho",
    colorRamp2(c(-1, 0, 1), c("#335D85", "#FAF8F3", "#AD504E")), cell,
    rect_gp = gpar(col = "#FFFFFF", lwd = .3), show_row_names = !length(marks),
    right_annotation = mark_annotation,
    cell_fun = function(j,i,x,y,w,h,fill) {
      if (i == j) grid.rect(x,y,w,h,gp=gpar(fill="#F0F0EE",col=NA))
    })

decorate_clusters <- function() {
  if (is.null(tree)) return(invisible(NULL))
  decorate_annotation("Branches", {
    # Match each dendrogram leaf to its rendered row centre. Incomplete rows get no branch.
    leaf_y <- 1 - (match(tree$labels, rownames(rho)) - .5) / n
    nodes <- matrix(0, nrow(tree$merge), 2)
    scale <- max(tree$height, .Machine$double.eps)
    for (m in seq_len(nrow(tree$merge))) {
      child <- function(id) if (id < 0) c(1, leaf_y[-id]) else nodes[id, ]
      a <- child(tree$merge[m, 1])
      b <- child(tree$merge[m, 2])
      x <- .98 - .95 * tree$height[m] / scale
      grid.lines(unit(c(a[1], x, x, b[1]), "npc"), unit(c(a[2], a[2], b[2], b[2]), "npc"),
                 gp = gpar(col = "#3D4B55", lwd = .85, lineend = "butt"))
      nodes[m, ] <- c(x, mean(c(a[2], b[2])))
    }
  })
  decorate_heatmap_body("Spearman rho", {
    for (members in clusters) {
      stopifnot(all(diff(members) == 1))
      middle <- (mean(members) - .5) / n
      side <- length(members) / n
      grid.rect(x = middle, y = 1 - middle, width = side, height = side,
                gp = gpar(col = "#303D47", fill = NA, lwd = .95))
    }
  })
}
custom_keys <- list(Legend(title = "Profile (row z)", col_fun = z_palette(z), direction = "horizontal",
                           title_gp = gp(), labels_gp = gp()),
                    Legend(labels = paste(c("Upper:", "Lower:"), cfg$groups),
                           type = "points", pch = c(24,25), legend_gp = gpar(fill = "#556675"), labels_gp = gp()))
if (anyNA(z) || any(!is.finite(rho[row(rho) != col(rho)]))) custom_keys <- c(custom_keys, list(missing_key))
legend_text <- paste0("Visit columns: ", cfg$mapping$time, " (ordered, equal-width cells). ",
                      "Upper triangle: ",cfg$groups[1],"; lower: ",cfg$groups[2],
                      ". Spearman correlations of matched visit means; minimum eight common visits. ",
                      "One shared feature order. Tree: Euclidean distance on complete standardized profiles, average linkage. ",
                      "Diagonal outlines: contiguous tree clusters cut at the largest merge-height jump. ",
                      if (length(selected)) "Labels: prespecified features. " else "Labels: cluster medoids, not evidence of biological importance. ",
                      "Off-diagonal gray cells: not estimable; pale diagonal: omitted self-correlation.")
body_cols <- 2 * length(times) + nrow(z)
