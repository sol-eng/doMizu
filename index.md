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

Install doMizu from CRAN:

``` r

install.packages("doMizu")
```

Or install the development version from GitHub:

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
| `worker_copy` | `TRUE` makes each worker keep one plain copy of shared data across loops, which makes `[` faster at the cost of one copy per worker. |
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

With `share = TRUE` the data stays zero-copy in the workers, even when
the loop body subsets it with `[`. Subsetting shared data is slower than
subsetting a plain vector, though: `worker_copy = TRUE` makes one plain
copy per worker, which made the loop above 1.3 to 1.7 times faster in
the
[benchmarks](https://sol-eng.github.io/doMizu/articles/benchmarks.html),
for the price of that copy. If memory matters more than speed, or your
loop body only uses functions such as
[`sum()`](https://rdrr.io/r/base/sum.html) that read the data without
copying it, leave `worker_copy` off. (Base R’s
[`colSums()`](https://rdrr.io/r/base/colSums.html) copies shared data
either way.)

## Performance

Median times on an Apple M4 Pro (14 cores) with 8 workers, R 4.4.1, mizu
0.1.1, mori 0.3.0:

| Loop | `%do%` | doMC | doMizu |
|----|----|----|----|
| 10,000 × `sqrt(i)` | 418 ms | 386 ms | 1.8 ms |
| 2,000 × ~1 ms of work | 2,104 ms | 464 ms | 268 ms |
| 64 × ~50 ms of work | 3,220 ms | 549 ms | 451 ms |
| 64 × column sum of a 50 MB global matrix |  | 25 ms | 5.1 ms (`share`, `worker_copy`) |
| 64 × column sum of a 400 MB global matrix |  | 44 ms | 30 ms (`share`, `worker_copy`) |

The gap grows with the number of cores. On a 64-core AWS c6i.32xlarge,
the 2,000 × ~1 ms loop runs 54 times faster than `%do%` with 64 doMizu
workers, and 6 times faster with doMC, which stops gaining beyond 16
workers.

Starting a mizu pool is a one-off cost, not included above. See the
[benchmarks
article](https://sol-eng.github.io/doMizu/articles/benchmarks.html) for
the full results, including scaling with the number of workers and the
memory each way of sending data costs.
