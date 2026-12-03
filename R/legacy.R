# Legacy engine: foreach's own iterator + accumulator (any foreach object,
# including filtered `when()` and nested `%:%` loops)

run_legacy <- function(obj, expr, exportenv, pool, opts) {
  it <- iterators::iter(obj)
  args_list <- as.list(it)
  accumulator <- foreach::makeAccum(it)

  m <- mizu::mizu_map(
    pool,
    args_list,
    legacy_worker,
    expr_ = expr,
    exports_ = exportenv,
    pkgs_ = obj$packages,
    .n_chunks = opts$n_chunks,
    .seed = opts$seed
  )
  results <- mizu::mizu_collect(m)

  # combine (as doParallel does)
  tryCatch(
    accumulator(results, seq_along(results)),
    error = function(e) {
      cat("error calling combine function:\n")
      print(e)
    }
  )

  error_value <- foreach::getErrorValue(it)
  error_index <- foreach::getErrorIndex(it)
  if (identical(obj$errorHandling, "stop") && !is.null(error_value)) {
    msg <- sprintf(
      "task %d failed - \"%s\"",
      error_index,
      conditionMessage(error_value)
    )
    stop(simpleError(msg, call = expr))
  }
  foreach::getResult(it)
}

# Runs on the workers, once per iteration. Its environment is globalenv(), so
# that it serializes without a reference to this package's namespace.
legacy_worker <- function(args, expr_, exports_, pkgs_) {
  for (p in pkgs_) {
    if (!(paste0("package:", p) %in% search())) {
      suppressPackageStartupMessages(library(p, character.only = TRUE))
    }
  }
  env <- list2env(args, envir = new.env(parent = exports_))
  tryCatch(eval(expr_, env), error = function(e) e)
}
legacy_worker <- as_worker_fn(legacy_worker)
