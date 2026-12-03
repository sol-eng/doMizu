# Changelog

## doMizu 0.0.0.9000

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
