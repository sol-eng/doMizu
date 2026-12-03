#' Register the mizu backend for foreach
#'
#' Makes `%dopar%` run loops on a mizu worker pool.
#'
#' @param pool A mizu pool, created with [mizu::mizu_pool()]. Defaults to
#'   mizu's default pool.
#'
#' @returns `pool`, invisibly.
#' @seealso [`%domizu%`] to run a single loop on mizu without registering it,
#'   and [doMizu-package] for the options available via `.options.mizu`.
#' @export
#' @examples
#' library(foreach)
#' p <- mizu::mizu_pool(n_workers = 2L)
#' registerDoMizu(p)
#' foreach(i = 1:4, .combine = c) %dopar% sqrt(i)
#'
#' # reproducible random numbers, whatever the number of workers
#' foreach(i = 1:4, .combine = c, .options.mizu = list(seed = 42)) %dopar%
#'   rnorm(1)
#'
#' foreach::registerDoSEQ()
#' mizu::mizu_pool_stop(p)
registerDoMizu <- function(pool = mizu::mizu_default_pool()) {
  if (!inherits(pool, "mizu_pool")) {
    stop("`pool` must be a mizu pool (see mizu::mizu_pool()).", call. = FALSE)
  }
  foreach::setDoPar(do_mizu, data = list(pool = pool), info = do_mizu_info)
  invisible(pool)
}

#' Run one foreach loop on mizu
#'
#' `%domizu%` evaluates a foreach loop on a mizu pool, whatever `%dopar%`
#' backend is registered.
#'
#' The pool is `getOption("doMizu.pool")` if set, otherwise mizu's default
#' pool (see [mizu::mizu_set_default_pool()]).
#'
#' @param obj A foreach object, created by [foreach::foreach()].
#' @param ex The loop body.
#'
#' @returns The result of the loop, as for `%dopar%`.
#' @export
#' @examples
#' library(foreach)
#' p <- mizu::mizu_pool(n_workers = 2L)
#' old <- options(doMizu.pool = p)
#' foreach(i = 1:4, .combine = c) %domizu% (i * 2)
#' options(old)
#' mizu::mizu_pool_stop(p)
`%domizu%` <- function(obj, ex) {
  pool <- getOption("doMizu.pool", mizu::mizu_default_pool())
  if (is.null(pool)) {
    stop(
      "No mizu pool: use `mizu::mizu_set_default_pool()` or ",
      "`options(doMizu.pool = )`.",
      call. = FALSE
    )
  }
  do_mizu(obj, substitute(ex), parent.frame(), list(pool = pool))
}

do_mizu_info <- function(data, item) {
  switch(
    item,
    workers = sum(mizu::mizu_pool_info(data$pool)$workers == "live"),
    name = "doMizu",
    version = paste("mizu", as.character(utils::packageVersion("mizu"))),
    NULL
  )
}

# The backend function passed to foreach::setDoPar()
do_mizu <- function(obj, expr, envir, data) {
  if (!inherits(obj, "foreach")) {
    stop("`obj` must be a foreach object.", call. = FALSE)
  }
  opts <- obj$options$mizu
  if (!is.null(opts) && !is.list(opts)) {
    warning("Ignoring `.options.mizu`: it must be a list.", call. = FALSE)
    opts <- NULL
  }
  exportenv <- build_exports(obj, expr, envir, opts)
  # Plain foreach objects take the fast engine; filtered (`when`) and merged
  # (`%:%`) loops use foreach's own iterator/accumulator machinery.
  if (identical(class(obj), "foreach") && !isFALSE(opts$fast)) {
    run_fast(obj, expr, exportenv, data$pool, opts)
  } else {
    run_legacy(obj, expr, exportenv, data$pool, opts)
  }
}
