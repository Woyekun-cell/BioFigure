# Local scheduler only. Each renderer retains its own R session and CP2 gate.
# Dependency passing follows posit-dev/skills r-lib/r-mirai (Charlie Gao).
main <- function(args) {
  plan <- jsonlite::read_json(args[1], simplifyVector=FALSE)
  lib <- file.path(plan$library_root, paste(R.version$major, sub("[.].*", "", R.version$minor), sep="."), "library")
  if (dir.exists(lib)) {
    .libPaths(c(lib, .libPaths()))
    Sys.setenv(R_LIBS=paste(.libPaths(), collapse=.Platform$path.sep))
  }
  if (!requireNamespace("mirai", quietly=TRUE)) stop("mirai unavailable")
  mirai::daemons(plan$workers, seed=1L)
  on.exit(mirai::daemons(0L), add=TRUE)
  worker <- function(job, python) {
    old <- setwd(job$cwd)
    on.exit(setwd(old), add=TRUE)
    code <- system2(python, shQuote(unlist(job$argv)), stdout="stdout.log", stderr="stderr.log")
    list(code=code, pid=Sys.getpid())
  }
  tasks <- mirai::mirai_map(plan$jobs, worker, .args=list(python=plan$python))
  results <- tasks[]
  results <- lapply(results, function(x) {
    if (mirai::is_error_value(x)) return(list(code=1L, error=as.character(x)))
    x
  })
  jsonlite::write_json(results, args[2], auto_unbox=TRUE)
}
main(commandArgs(trailingOnly=TRUE))
