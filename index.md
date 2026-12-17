# doMizu

doMizu is a [foreach](https://cran.r-project.org/package=foreach)
parallel backend for [mizu](https://github.com/shikokuchuo/mizu). It
runs `foreach(...) %dopar% { ... }` loops on a persistent pool of mizu
workers that communicate through shared memory.

- **Low overhead.** A whole loop becomes one
  [`mizu::mizu_map()`](https://shikokuchuo.net/mizu/reference/mizu_map.html)
  call, and the loop body is byte-compiled and staged once, so a loop of
  10,000 tiny iterations takes about 2 ms instead of hundreds.
- **Same results as any other backend.** `.combine`, `.init`, `.final`,
  `.multicombine`, `.maxcombine`, `.inorder`, `.errorhandling`,
  `.export`, `.packages`,
  [`when()`](https://rdrr.io/pkg/foreach/man/foreach.html) and `%:%` all
  behave as with `%do%`.
- **Reproducible random numbers.** With `.options.mizu = list(seed = )`,
  each iteration gets its own L’Ecuyer-CMRG stream, whatever the number
  of workers.
- **Big data without copies.** Large exported objects can travel to the
  workers as small [mori](https://github.com/r-lib/mori) shared-memory
  references.

## Installation

doMizu is not on CRAN. Install it from GitHub:

``` r

# install.packages("pak")
pak::pak("sol-eng/doMizu")
```

## Usage

``` r

library(foreach)
library(doMizu)

p <- mizu::mizu_pool(n_workers = 8L)
registerDoMizu(p)

foreach(i = 1:10000, .combine = c) %dopar% sqrt(i)

# reproducible random numbers
foreach(i = 1:4, .combine = c, .options.mizu = list(seed = 42)) %dopar% rnorm(1)

mizu::mizu_pool_stop(p)
```

To run a single loop on mizu without changing the registered backend,
use `%domizu%` with `options(doMizu.pool = p)` or
`mizu::mizu_set_default_pool(p)`:

``` r

foreach(i = 1:10, .combine = c) %domizu% (i * 2)
```

## Options

Pass options as `foreach(..., .options.mizu = list(...))`:

| Option | Effect |
|----|----|
| `seed` | Integer seed for per-iteration random number streams. |
| `n_chunks` | Scheduling granularity, passed to `mizu_map(.n_chunks = )`. |
| `template` | A prototype result, e.g. `numeric(1)`. Results are written straight into shared memory. Needs `.errorhandling = "stop"`. |
| `share` | `TRUE` (or a size in bytes; `TRUE` means 1 MB) shares large exported vectors, matrices and data frames with [`mori::share()`](https://mori.r-lib.org/reference/share.html). |
| `worker_copy` | `TRUE` makes each worker keep one plain copy of shared data across loops, which makes `[` 2–3 times faster. |
| `fast` | `FALSE` uses foreach’s own iterator and accumulator (for comparison). |

## Big data with mori

An object you pass through
[`mori::share()`](https://mori.r-lib.org/reference/share.html), or any
large object when `share = TRUE`, reaches the workers as a reference of
about 170 bytes instead of a full copy. Workers keep the mapping between
loops, so later loops over the same data don’t read it in again.

``` r

foreach(j = 1:64, .combine = c, .options.mizu = list(share = TRUE, worker_copy = TRUE)) %dopar%
  sum(bigmat[, j])
```

Two mori behaviours are worth knowing about:

- With mori 0.2.2 (CRAN), the first `[` on a shared vector in a worker
  copies the whole vector. mori’s development version fixes this
  ([r-lib/mori#59](https://github.com/r-lib/mori/issues/59)).
- `[` on a shared vector is 2–3 times slower than on a plain vector
  ([r-lib/mori#60](https://github.com/r-lib/mori/issues/60)).

`worker_copy = TRUE` makes one plain copy per worker, which avoids both.
If your loop body only uses functions such as
[`sum()`](https://rdrr.io/r/base/sum.html) that read the data without
copying it, or you use mori’s development version and memory matters
more than speed, leave it off: the data then stays zero-copy. (Base R’s
[`colSums()`](https://rdrr.io/r/base/colSums.html) copies shared data
whatever the mori version.)

## Performance

Median times on an Apple M4 Pro (14 cores) with 8 workers, R 4.4.1, mizu
0.1.1:

| Loop | `%do%` | doMC | doMizu |
|----|----|----|----|
| 10,000 × `sqrt(i)` | 419 ms | 410 ms | 2.2 ms |
| 2,000 × ~1 ms of work | 2,088 ms | 431 ms | 271 ms |
| 64 × ~50 ms of work | 3,239 ms | 546 ms | 439 ms |
| 64 × column sum of a 50 MB global matrix |  | 24 ms | 5.1 ms (`share`, `worker_copy`) |
| 64 × column sum of a 400 MB global matrix |  | 45 ms | 29 ms (`share`, `worker_copy`) |

The gap grows with the number of cores. On a 32-core AWS c7a.8xlarge,
the 2,000 × ~1 ms loop runs 30 times faster than `%do%` with 32 doMizu
workers, and 6 times faster with doMC, which stops gaining beyond 16
workers.

Starting a mizu pool is a one-off cost, not included above. See the
[benchmarks
article](https://sol-eng.github.io/doMizu/articles/benchmarks.html) for
the full results, including scaling with the number of workers and the
memory each way of sending data costs.
