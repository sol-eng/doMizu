# doMizu: a foreach parallel backend for mizu

Runs `foreach(...) %dopar% { ... }` loops on a persistent
[mizu](https://shikokuchuo.net/mizu/reference/mizu-package.html) worker
pool. Register the backend with
[`registerDoMizu()`](https://sol-eng.github.io/doMizu/reference/registerDoMizu.md),
or use the one-off operator
[`%domizu%`](https://sol-eng.github.io/doMizu/reference/grapes-domizu-grapes.md)
without changing the registered backend.

## How a loop runs

The whole loop becomes a single
[`mizu::mizu_map()`](https://shikokuchuo.net/mizu/reference/mizu_map.html)
call. The loop body is turned into a byte-compiled function of the
iteration variables and staged once in shared memory, together with the
exported variables. Results are combined by an exact replica of
foreach's in-order combine, so `.combine`, `.init`, `.final`,
`.multicombine`, `.maxcombine` and `.errorhandling` behave as with any
other backend. Filtered
([`when()`](https://rdrr.io/pkg/foreach/man/foreach.html)) and nested
(`%:%`) loops fall back to foreach's own iterator and accumulator.

Free variables of the loop body are exported automatically, including
those that resolve to the global environment, and global functions are
followed recursively for their own globals.

## Options

Pass backend options as `foreach(..., .options.mizu = list(...))`:

- `seed`: an integer seed, passed to `mizu_map(.seed = )`. Each
  iteration gets its own L'Ecuyer-CMRG stream, so results are
  reproducible whatever the number of workers.

- `n_chunks`: scheduling granularity, passed to
  `mizu_map(.n_chunks = )`.

- `template`: a prototype result such as `numeric(1)`, passed to
  `mizu_map(.template = )`. Results are written straight into shared
  memory without per-result serialization. Needs
  `.errorhandling = "stop"`.

- `fast`: `FALSE` forces the legacy engine (foreach's own iterator and
  accumulator).

- `share`: `TRUE`, or a size in bytes (`TRUE` means 1 MB). Exported
  vectors, matrices and data frames at least this large are shared with
  [`mori::share()`](https://mori.r-lib.org/reference/share.html) and
  reach the workers zero-copy. Needs the mori package. Objects you
  `share()` yourself are always sent zero-copy.

- `worker_copy`: `TRUE` makes each worker turn shared data into one
  plain, private copy, cached across loops. Subsetting a plain vector
  with `[` is faster than subsetting a shared one, at the price of one
  copy of the data per worker. Loops that only use whole-vector
  functions such as [`sum()`](https://rdrr.io/r/base/sum.html) are
  better off without it: the data then stays zero-copy.

## See also

Useful links:

- <https://sol-eng.github.io/doMizu/>

- <https://github.com/sol-eng/doMizu>

- Report bugs at <https://github.com/sol-eng/doMizu/issues>

## Author

**Maintainer**: Michael Mayer <michael.mayer@posit.co>

Authors:

- Michael Mayer <michael.mayer@posit.co>

Other contributors:

- Posit Software, PBC (ROR: 03wc8by49, `https://ror.org/03wc8by49`)
  \[copyright holder, funder\]
