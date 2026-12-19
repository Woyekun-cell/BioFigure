# Execute the registered statements, not a separately reimplemented figure.
suppressPackageStartupMessages({library(ggplot2); library(ggalluvial); library(grid)})
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 2)
expr <- parse(args[1], keep.source = FALSE)
assignment <- function(symbol) {
  found <- Filter(function(e) is.call(e) && identical(e[[1]], quote(`<-`)) &&
                    identical(e[[2]], as.name(symbol)), expr)
  stopifnot(length(found) == 1)
  eval(found[[1]], envir = .GlobalEnv)
}
fig_dir <- getwd()
d9 <- read.csv(args[2], stringsAsFactors = FALSE, fileEncoding = "UTF-8")
for (name in c("font", "theme_bf", "savep", "cell9")) assignment(name)
d9$panel <- factor(d9$panel, levels = c("Time course", "Distance from injury"))
stopifnot(!anyNA(d9), !anyDuplicated(d9[c("panel","time","cell")]),
          all(d9$cell %in% cell9), all(is.finite(d9$value)), all(d9$value >= 0))
totals <- aggregate(value ~ panel + time, d9, sum)
stopifnot(nrow(totals) == 11, all(abs(totals$value - 100) < 1e-9))
assignment("p9")
layers <- ggplot_build(p9)$data
stopifnot(length(layers) == 2, nrow(layers[[1]]) == 88, nrow(layers[[2]]) == 88)
for (layer in layers) {
  expected <- sort(d9$value)
  actual <- sort(layer$ymax - layer$ymin)
  stopifnot(max(abs(expected - actual)) < 1e-8)
}
save <- Filter(function(e) is.call(e) && identical(e[[1]], quote(savep)) &&
                 identical(e[[2]], quote(p9)), expr)
stopifnot(length(save) == 1)
eval(save[[1]])
write.csv(totals, "column-totals.csv", row.names = FALSE)
writeLines(capture.output(sessionInfo()), "environment.txt")
