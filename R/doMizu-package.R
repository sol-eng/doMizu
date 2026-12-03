#' doMizu: a foreach parallel backend for mizu
#'
#' Runs `foreach(...) %dopar% { ... }` loops on a persistent [mizu][mizu::mizu]
#' worker pool. Register the backend with [registerDoMizu()], or use the
#' one-off operator [`%domizu%`] without changing the registered backend.
#'
#' @section How a loop runs:
#' The whole loop becomes a single [mizu::mizu_map()] call. The loop body is
#' turned into a byte-compiled function of the iteration variables and staged
#' once in shared memory, together with the exported variables. Results are
#' combined by an exact replica of foreach's in-order combine, so `.combine`,
#' `.init`, `.final`, `.multicombine`, `.maxcombine` and `.errorhandling`
#' behave as with any other backend. Filtered (`when()`) and nested (`%:%`)
#' loops fall back to foreach's own iterator and accumulator.
#'
#' Free variables of the loop body are exported automatically, including those
#' that resolve to the global environment, and global functions are followed
#' recursively for their own globals.
#'
#' @section Options:
#' Pass backend options as `foreach(..., .options.mizu = list(...))`:
#'
#' * `seed`: an integer seed, passed to `mizu_map(.seed = )`. Each iteration
#'   gets its own L'Ecuyer-CMRG stream, so results are reproducible whatever
#'   the number of workers.
#' * `n_chunks`: scheduling granularity, passed to `mizu_map(.n_chunks = )`.
#' * `template`: a prototype result such as `numeric(1)`, passed to
#'   `mizu_map(.template = )`. Results are written straight into shared
#'   memory without per-result serialization. Needs
#'   `.errorhandling = "stop"`.
#' * `fast`: `FALSE` forces the legacy engine (foreach's own iterator and
#'   accumulator).
#' * `share`: `TRUE`, or a size in bytes (`TRUE` means 1 MB). Exported
#'   vectors, matrices and data frames at least this large are shared with
#'   [mori::share()] and reach the workers zero-copy. Needs the mori package.
#'   Objects you `share()` yourself are always sent zero-copy.
#' * `worker_copy`: `TRUE` makes each worker turn shared data into one plain,
#'   private copy, cached across loops. Subsetting a plain vector with `[` is
#'   2--3 times faster than subsetting a shared one, and with mori 0.2.2 the
#'   first `[` on a shared vector copies it in full anyway (fixed in mori's
#'   development version). Loops that only use whole-vector functions such as
#'   `sum()` are better off without it.
#'
#' @keywords internal
"_PACKAGE"
