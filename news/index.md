# Changelog

## doMizu (development version)

- Preparation for the first CRAN release: Posit Software, PBC is now
  listed as copyright holder and funder, and the README shows how to
  install from CRAN. \# doMizu 0.1.1

- doMizu now requires mori 0.3.0 or later for `share = TRUE`. With it,
  shared data stays zero-copy in the workers even when the loop body
  subsets it with `[`, so the documentation no longer describes the copy
  that mori 0.2.2 made at the first `[`.

- [`vignette("benchmarks")`](https://sol-eng.github.io/doMizu/articles/benchmarks.md)
  is re-run with mizu 0.1.1 and mori 0.3.0, on an Apple M4 Pro and on a
  64-core AWS c6i.32xlarge, replacing the 32-core c7a.8xlarge results.
  The section on mori’s development version is gone.

## doMizu 0.1.0

- Initial version: a foreach `%dopar%` backend for mizu worker pools,
  with automatic export of globals, reproducible per-iteration random
  number streams, and zero-copy big data via mori.
- New
  [`vignette("benchmarks")`](https://sol-eng.github.io/doMizu/articles/benchmarks.md)
  compares doMizu with doMC on loops of different grain, across 1 to 8
  workers, and for large exported data.
- [`registerDoMizu()`](https://sol-eng.github.io/doMizu/reference/registerDoMizu.md)
  registers a mizu pool as the `%dopar%` backend.
- `%domizu%` runs a single loop on mizu without changing the registered
  backend.
