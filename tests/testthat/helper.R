foreach <- foreach::foreach
`%dopar%` <- foreach::`%dopar%`
`%:%` <- foreach::`%:%`
when <- foreach::when

# One 2-worker pool for the whole test run, started on first use
pool_cache <- new.env(parent = emptyenv())
test_pool <- function() {
  if (is.null(pool_cache$pool)) {
    pool <- mizu::mizu_pool(n_workers = 2L)
    withr::defer(mizu::mizu_pool_stop(pool), testthat::teardown_env())
    pool_cache$pool <- pool
  }
  pool_cache$pool
}

local_mizu <- function(pool = test_pool(), env = parent.frame()) {
  registerDoMizu(pool)
  withr::defer(foreach::registerDoSEQ(), envir = env)
  invisible(pool)
}

# `loop` is a function of no arguments that runs a `%dopar%` loop
expect_same_as_seq <- function(loop) {
  foreach::registerDoSEQ()
  ref <- loop()
  local_mizu()
  expect_identical(loop(), ref)
}

# Does `x` (a function, call, list or environment, recursively) carry srcrefs?
has_srcref <- function(x, seen = new.env()) {
  if (any(c("srcref", "srcfile", "wholeSrcref") %in% names(attributes(x)))) {
    return(TRUE)
  }
  if (is.function(x) && !is.primitive(x)) {
    return(
      has_srcref(body(x), seen) ||
        has_srcref(environment(x), seen)
    )
  }
  if (is.environment(x)) {
    if (identical(x, globalenv()) || identical(x, emptyenv())) {
      return(FALSE)
    }
    key <- format(x)
    if (!is.null(seen[[key]])) {
      return(FALSE)
    }
    seen[[key]] <- TRUE
    return(any(vapply(
      as.list(x, all.names = TRUE),
      has_srcref,
      NA,
      seen = seen
    )))
  }
  if (is.call(x) || is.list(x) || is.pairlist(x)) {
    return(any(vapply(as.list(x), has_srcref, NA, seen = seen)))
  }
  FALSE
}
