# Fast engine
#
# Where the time goes in a naive backend, for 10,000 trivial iterations:
# foreach's iterator expansion (as.list(iter(obj))) ~130 ms and its
# per-result accumulator ~190 ms, vs ~1 ms for the parallel map itself.
# The fast engine removes both, and runs the loop body as compiled code:
#  1. Iteration arguments that are plain vectors/lists go to mizu_map() as-is
#     (one arg: as .x directly; several: .x = seq_len(n), columns as
#     constants)
#  2. Results are combined by an exact, vectorised replica of foreach's
#     chunked in-order combine (same calls, same `result.N` symbols)
#  3. The body becomes a byte-compiled function of the iteration variables,
#     closed over the export env. With .errorhandling = "stop" there is no
#     per-iteration tryCatch: mizu's fail-fast map error is translated.

run_fast <- function(obj, expr, exportenv, pool, opts) {
  ci <- obj$combineInfo
  catch <- !identical(obj$errorHandling, "stop")
  argnames <- obj$argnames

  cols <- plain_args(obj)
  if (is.null(cols)) {
    it <- iterators::iter(obj)
    args_list <- as.list(it)
    accum <- it$state$accum
    first <- it$state$first.time
  } else {
    accum <- if (ci$has.init) {
      eval(ci$init, envir = list(), enclos = obj$evalenv)
    }
    first <- !ci$has.init
  }

  # loop body -> compiled function(<iteration vars>) closed over exportenv
  body <- expr
  if (catch) {
    body <- call("tryCatch", body, error = quote(function(e) e))
  }
  shared <- get0(".doMizu_shared", envir = exportenv, inherits = FALSE)
  if (length(obj$packages) || length(shared)) {
    # once per worker per loop: the flag lives in the worker's copy of the
    # export env, which mizu deserializes once per map
    assign(".doMizu_pkgs", obj$packages, envir = exportenv)
    assign(".doMizu_shared", shared, envir = exportenv)
    assign(".doMizu_init_done", FALSE, envir = exportenv)
    assign(".doMizu_worker_copy", isTRUE(opts$worker_copy), envir = exportenv)
    assign(".doMizu_init", worker_init, envir = exportenv)
    body <- call(
      "{",
      quote(
        if (!.doMizu_init_done) {
          .doMizu_init(
            parent.env(environment()),
            .doMizu_pkgs,
            .doMizu_shared,
            .doMizu_worker_copy
          )
          .doMizu_init_done <<- TRUE
        }
      ),
      body
    )
  }
  fmls <- rep(alist(x = ), length(argnames))
  names(fmls) <- argnames
  # removeSource(): the body prefix above is quoted package code, and srcrefs
  # must not ship (see as_worker_fn())
  fn <- as.function(c(fmls, list(body)), envir = exportenv)
  fn <- compiler::cmpfun(utils::removeSource(fn))

  template <- opts$template
  if (catch && !is.null(template)) {
    warning(
      "`.options.mizu$template` needs `.errorhandling = \"stop\"`; ignored.",
      call. = FALSE
    )
    template <- NULL
  }
  run <- function(x, f, ...) {
    mizu::mizu_map(
      pool,
      x,
      f,
      ...,
      .template = template,
      .n_chunks = opts$n_chunks,
      .seed = opts$seed
    )
  }
  m <- if (is.null(cols)) {
    run(args_list, call_list, fn_ = fn)
  } else if (length(cols) == 1L) {
    run(unname(cols[[1L]]), fn)
  } else {
    n <- min(lengths(cols)) # foreach stops at the shortest iterable
    run(seq_len(n), multi_caller(length(cols)), cols_ = cols, fn_ = fn)
  }

  results <- tryCatch(mizu::mizu_collect(m), error = function(e) {
    idx <- e$mizu_map_index
    if (catch || is.null(idx)) {
      stop(e)
    }
    stop(simpleError(
      sprintf("task %d failed - \"%s\"", idx, conditionMessage(e)),
      call = expr
    ))
  })

  if (!is.null(template)) {
    if (identical(ci$fun, c) && !ci$has.init && is.null(dim(results))) {
      out <- if (length(results)) unname(results)
      return(if (is.null(ci$final)) out else ci$final(out))
    }
    results <- if (is.matrix(results)) {
      lapply(seq_len(ncol(results)), \(j) results[, j])
    } else {
      as.list(unname(results))
    }
  }
  drop <- if (identical(obj$errorHandling, "remove")) {
    vapply(results, inherits, NA, what = "error")
  } else {
    logical(length(results))
  }
  combine_results(results, ci, drop, accum, first)
}

is_plain <- function(v) {
  !is.object(v) && is.null(dim(v)) && (is.atomic(v) || is.list(v))
}

# Evaluate iteration args the way iter.foreach does; NULL unless all plain.
# (Non-plain args are then evaluated a second time by iter(), as foreach
# itself would; argument expressions are normally side-effect free.)
plain_args <- function(obj) {
  if (any(!nzchar(obj$argnames))) {
    return(NULL)
  }
  cols <- lapply(obj$args, \(a) eval(a, envir = list(), enclos = obj$evalenv))
  if (!all(vapply(cols, is_plain, NA))) {
    return(NULL)
  }
  names(cols) <- obj$argnames
  cols
}

# Worker-side callers: globalenv closures, so they serialize without a
# reference to this package's namespace.
call_list <- function(args, fn_) do.call(fn_, args)
call_list <- as_worker_fn(call_list)

multi_caller <- function(k) {
  getters <- lapply(
    seq_len(k),
    \(j) call("[[", call("[[", quote(cols_), j), quote(k_))
  )
  f <- as.function(
    c(alist(k_ = , cols_ = , fn_ = ), list(as.call(c(quote(fn_), getters)))),
    envir = globalenv()
  )
  compiler::cmpfun(f)
}

foreach_defcombine <- function() {
  get("defcombine", envir = asNamespace("foreach"))
}

# Exact replica of foreach's in-order accumulate()/callCombine(): results are
# combined in chunks of max.combine (max.combine - 1 plus the accumulator
# after the first call), by evaluating fun(result.i, ...) with symbols, so
# e.g. rbind() row names come out identical. `drop` marks removed errors.
combine_results <- function(results, ci, drop, accum, first) {
  n <- length(results)
  idx <- which(!drop)
  fun <- ci$fun
  out <- if (identical(fun, foreach_defcombine())) {
    c(accum, unname(results[idx]))
  } else if (identical(fun, c) && !ci$has.init) {
    if (length(idx) == 0L) {
      NULL
    } else if (length(idx) == 1L) {
      results[[idx]]
    } else {
      do.call(c, unname(results[idx]))
    }
  } else {
    state <- new.env(parent = emptyenv())
    state$fun <- fun
    state$accum <- accum
    mc <- ci$max.combine
    pos <- 1L
    while (pos <= n) {
      needed <- if (first) mc else mc - 1L
      blk <- pos:min(n, pos + needed - 1L)
      pos <- pos + length(blk)
      args <- blk[!drop[blk]]
      if (!length(args)) {
        next
      }
      syms <- paste0("result.", args)
      list2env(stats::setNames(results[args], syms), envir = state)
      callobj <- if (first) {
        first <- FALSE
        if (length(args) > 1L) {
          as.call(lapply(c("fun", syms), as.name))
        } else {
          as.name(syms)
        }
      } else {
        as.call(lapply(c("fun", "accum", syms), as.name))
      }
      state$accum <- eval(callobj, state)
      rm(list = syms, envir = state)
    }
    state$accum
  }
  if (is.null(ci$final)) out else ci$final(out)
}
