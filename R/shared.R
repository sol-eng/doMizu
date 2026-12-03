# mori shared-memory data
#
# A mori::share()d object crosses to the workers as a ~166-byte identifier and
# is mapped zero-copy. Four wrinkles, handled here:
#  * mori 0.2.2: after `[`, `[[` or colSums() on the shared object in *this*
#    process it still reports is_shared() but serializes in full (e.g. 400 MB)
#    -> ship a fresh handle, map_shared(shared_name(x)), which is cheap.
#    (r-lib/mori#59)
#  * Every map deserializes, so maps the region afresh on each worker, and
#    each loop page-faults through the data again (~1 GB/s per worker on
#    macOS) -> workers cache their mapping (keyed by region name) across
#    loops, keeping only the regions used by the most recent loop.
#  * Opt-in auto-share (`share = TRUE`, or a byte threshold, default 1 MB):
#    large exported vectors/matrices/data frames are shared automatically;
#    the share is cached here (identical() is a pointer check for the same
#    object), keeping only the most recent loop's.
#  * On a worker, with mori 0.2.2, the first `[` on a mori vector
#    materializes a private copy of the *whole* object (fixed in mori dev,
#    0.2.2.9000), and `[` runs element-wise through ALTREP either way (~4 ms
#    vs ~1.4 ms per 6 MB column; r-lib/mori#60). sum() stays zero-copy and
#    fast; base R's colSums() copies (it asks for a writable REAL(x)).
#    -> opt-in `worker_copy = TRUE`: cache a plain copy (.subset() +
#    attributes) instead of the mapping.

the <- new.env(parent = emptyenv())

is_shareable <- function(v) {
  (is.atomic(v) && (!is.object(v) || inherits(v, c("matrix", "array")))) ||
    is.data.frame(v)
}

prepare_shared <- function(exportenv, opts) {
  if (!requireNamespace("mori", quietly = TRUE)) {
    return(invisible())
  }
  min_bytes <- if (isTRUE(opts$share)) {
    2^20
  } else if (is.numeric(opts$share)) {
    opts$share
  }
  old <- the$master_shm
  cache <- list()
  shared <- character(0)
  for (nm in setdiff(ls(exportenv, all.names = TRUE), "...")) {
    v <- get(nm, envir = exportenv, inherits = FALSE)
    if (
      !mori::is_shared(v) &&
        !is.null(min_bytes) &&
        is_shareable(v) &&
        utils::object.size(v) >= min_bytes
    ) {
      hit <- Find(\(e) identical(e$orig, v), old)
      s <- if (!is.null(hit)) {
        hit$shared
      } else {
        tryCatch(mori::share(v), error = function(e) NULL)
      }
      if (!is.null(s)) {
        cache[[length(cache) + 1L]] <- list(orig = v, shared = s)
        v <- s
      }
    }
    if (mori::is_shared(v)) {
      # fresh, never-materialized handle
      v2 <- mori::map_shared(mori::shared_name(v))
      if (!is.null(v2)) {
        v <- v2
      }
      assign(nm, v, envir = exportenv)
      shared <- c(shared, nm)
    }
  }
  if (!is.null(min_bytes)) {
    the$master_shm <- cache
  }
  if (length(shared)) {
    assign(".doMizu_shared", shared, envir = exportenv)
  }
  invisible(shared)
}

# Runs on the workers, once per worker per loop (see the body prefix in
# run_fast()). The cache of mappings/copies lives in the worker's
# options(doMizu.worker_cache), an environment keyed by region name.
# The function's environment is globalenv(), so that it serializes without a
# reference to this package's namespace: workers never need doMizu itself.
worker_init <- function(xenv, pkgs, shared, worker_copy = FALSE) {
  for (p in pkgs) {
    suppressPackageStartupMessages(library(p, character.only = TRUE))
  }
  # plain (non-ALTREP) deep copy, attributes kept
  localize <- function(v) {
    a <- attributes(v)
    if (is.list(v)) {
      v <- lapply(unclass(v), localize)
    } else if (is.atomic(v)) {
      v <- .subset(v)
    } else {
      return(v)
    }
    attributes(v) <- a
    v
  }
  if (length(shared)) {
    old <- getOption("doMizu.worker_cache")
    new <- new.env(parent = emptyenv())
    for (nm in shared) {
      v <- get(nm, envir = xenv, inherits = FALSE)
      key <- mori::shared_name(v)
      hit <- if (!is.null(old)) old[[key]]
      if (is.null(hit) || (worker_copy && !hit$copy)) {
        hit <- list(v = if (worker_copy) localize(v) else v, copy = worker_copy)
      }
      assign(nm, hit$v, envir = xenv)
      new[[key]] <- hit
    }
    options(doMizu.worker_cache = new)
    # dropped a cached mapping/copy? release its memory now, not at some
    # later GC
    if (!is.null(old) && length(setdiff(ls(old), ls(new)))) {
      rm(old)
      gc(verbose = FALSE)
    }
  }
}
worker_init <- as_worker_fn(worker_init)
