# Benchmarks: foreach loops on mizu

This vignette compares the same `foreach` loops on three backends:

- **`%do%`**: sequential, the reference result and the baseline for
  speedups.
- **doMC**: forks the R session for every loop
  ([`parallel::mclapply()`](https://rdrr.io/r/parallel/mclapply.html)).
- **doMizu**: a persistent pool of mizu workers that communicate through
  shared memory.

It also shows
[`mizu::mizu_map()`](https://shikokuchuo.net/mizu/reference/mizu_map.html)
called directly, without foreach, as a reference for the best a mizu
pool can do.

The results are precomputed: the script that produces them is
`bench/benchmarks.R` in the package sources (see [Running the
benchmarks](#running-the-benchmarks)). They were measured on:

|                            | Apple M4 Pro                   |
|:---------------------------|:-------------------------------|
| CPU                        | Apple M4 Pro                   |
| Cores (physical / logical) | 14 / 14                        |
| OS                         | macOS 27.2.1                   |
| R                          | 4.4.1 (aarch64-apple-darwin20) |
| mizu                       | 0.1.1                          |
| mori                       | 0.2.2                          |
| foreach                    | 1.5.2                          |
| doMC                       | 1.3.8                          |
| Workers compared           | 8                              |
| Pool start-up              | 0.28 s                         |
| Date                       | 2026-12-03                     |

Pool start-up is the one-off time to start the mizu workers; it is not
included in the timings below.

## Loops of different grain

Three loops, from overhead-dominated to compute-dominated:

``` r

library(foreach)
library(doMizu)

pool <- mizu::mizu_pool(n_workers = 8L)
registerDoMizu(pool) # or doMC::registerDoMC(8)

# 10,000 tiny iterations: almost all overhead
foreach(i = 1:10000, .combine = c) %dopar% sqrt(i)

# 2,000 iterations of ~1 ms of R code each
foreach(i = 1:2000, .combine = c) %dopar% burn(n_1ms)

# 64 iterations of ~50 ms each
foreach(i = 1:64, .combine = c) %dopar% burn(n_50ms)
```

`burn(n)` is a plain R loop, `for (k in seq_len(n)) s <- s + sqrt(k)`,
calibrated to take about 1 ms or 50 ms.

![Bar charts of median loop time per backend with 8 workers, one panel
per loop. For 10,000 tiny iterations doMizu takes about 2 ms while doMC
takes several hundred
ms.](benchmarks_files/figure-html/loops-plot-1.png)

| Loop | Backend | Workers | Median time | Cores busy |
|:---|:---|---:|---:|---:|
| 10,000 tiny iterations | doMizu | 8 | 1.90 ms | 2.4 |
| 10,000 tiny iterations | doMC | 8 | 383 ms | 1.3 |
| 10,000 tiny iterations | mizu_map() directly | 8 | 0.30 ms | 4.5 |
| 10,000 tiny iterations | doMizu (legacy engine) | 8 | 370 ms | 1.2 |
| 10,000 tiny iterations | %do% (sequential) | 1 | 439 ms | 1.0 |
| 2,000 iterations of ~1 ms | doMizu | 8 | 242 ms | 7.9 |
| 2,000 iterations of ~1 ms | doMC | 8 | 398 ms | 5.9 |
| 2,000 iterations of ~1 ms | mizu_map() directly | 8 | 245 ms | 8.0 |
| 2,000 iterations of ~1 ms | doMizu (legacy engine) | 8 | 309 ms | 6.5 |
| 2,000 iterations of ~1 ms | %do% (sequential) | 1 | 1,955 ms | 1.0 |
| 64 iterations of ~50 ms | doMizu | 8 | 388 ms | 7.8 |
| 64 iterations of ~50 ms | doMC | 8 | 525 ms | 7.2 |
| 64 iterations of ~50 ms | mizu_map() directly | 8 | 397 ms | 7.9 |
| 64 iterations of ~50 ms | doMizu (legacy engine) | 8 | 390 ms | 7.9 |
| 64 iterations of ~50 ms | %do% (sequential) | 1 | 2,950 ms | 1.0 |

Median time per loop, and the average number of CPU cores busy while it
runs (CPU time of the main process and all workers, divided by wall
time). {.table}

The fine-grained loop is where doMizu differs most. doMC forks 8
processes for every loop, and foreach itself spends hundreds of
milliseconds expanding the iterator and combining 10,000 results one by
one; doMizu’s *legacy engine*, which uses foreach’s own machinery on a
mizu pool, is just as slow. doMizu’s fast engine turns the whole loop
into one
[`mizu::mizu_map()`](https://shikokuchuo.net/mizu/reference/mizu_map.html)
call: the loop body is byte-compiled and staged once, and results are
combined in one vectorised step that reproduces foreach’s result
exactly.

For the compute-heavy loops, doMizu keeps all workers busy and runs as
fast as calling `mizu_map()` directly; doMC loses time to forking and to
its static split of the iterations across workers.

Where an exported function lives matters too. A function that only calls
base and package functions, such as `burn()`, is sent with the global
environment as its environment. If it were bound to an environment of
exported variables instead, as foreach backends usually do, every lookup
of `sqrt` or `+` inside its loop would first search that environment and
miss R’s global variable cache: about 18% slower for `burn()`. doMizu
keeps such functions in the global environment, and only rebinds
functions that use other exported variables. The same applies when
calling `mizu_map()` directly: define the task function at top level,
not inside another function.

## Scaling with the number of workers

Speedup over sequential `%do%` for the two compute loops, from 1 worker
up to the number of physical cores. The problem size stays fixed (strong
scaling), and the dashed line is perfect scaling. (The 10,000-iteration
loop measures overhead rather than compute; its speedups are in the
table below.)

![Line charts of speedup over sequential execution against the number of
workers, for the two compute loops. doMizu and mizu_map scale nearly
linearly; doMC scales less
well.](benchmarks_files/figure-html/scaling-plot-1.png)

| Loop                      | Backend             |      1 |      2 |       4 |       8 |
|:--------------------------|:--------------------|-------:|-------:|--------:|--------:|
| 10,000 tiny iterations    | doMizu              | 109.4x | 134.1x |  249.3x |  231.0x |
| 10,000 tiny iterations    | doMC                |   1.2x |   1.2x |    1.1x |    1.1x |
| 10,000 tiny iterations    | mizu_map() directly | 683.0x | 974.5x | 1466.6x | 1466.6x |
| 2,000 iterations of ~1 ms | doMizu              |   1.1x |   2.1x |    4.1x |    8.1x |
| 2,000 iterations of ~1 ms | doMC                |   1.0x |   1.8x |    2.9x |    4.9x |
| 2,000 iterations of ~1 ms | mizu_map() directly |   1.0x |   2.1x |    4.0x |    8.0x |
| 64 iterations of ~50 ms   | doMizu              |   1.0x |   2.0x |    3.9x |    7.6x |
| 64 iterations of ~50 ms   | doMC                |   1.0x |   1.8x |    3.0x |    5.6x |
| 64 iterations of ~50 ms   | mizu_map() directly |   1.0x |   1.9x |    3.8x |    7.4x |

Speedup over sequential %do%, by number of workers. {.table
style="width:100%;"}

## Big data: how the data reaches the workers

A loop body that uses a large object from the calling session:

``` r

bigmat <- matrix(runif(400 * 2^20 / 8), ncol = 64) # 400 MB, 64 columns

foreach(j = 1:64, .combine = c) %dopar% sum(bigmat[, j])
```

The backends get `bigmat` to the workers in different ways:

- **doMC (fork):** each forked worker starts as a copy of the session,
  sharing its memory pages until one is written to (copy-on-write).
  Nothing is sent and nothing is copied, but every loop pays for
  forking.
- **doMizu, by default:** `bigmat` is exported with the loop and written
  once per loop into mizu’s shared memory. Workers read it in place, as
  zero-copy views. Each loop pays for writing the data again.
- **doMizu, `share = TRUE`:** the export is shared once with
  [`mori::share()`](https://rdrr.io/pkg/mori/man/share.html) and reused
  while it is unchanged, so a loop sends only a small reference. But the
  first `[` on a shared vector makes each worker a private copy of the
  whole vector
  ([r-lib/mori#59](https://github.com/r-lib/mori/issues/59)), and `[` on
  it stays slower than on a plain vector
  ([r-lib/mori#60](https://github.com/r-lib/mori/issues/60)).
- **doMizu, `share = TRUE, worker_copy = TRUE`:** each worker makes one
  plain copy of the shared data the first time it sees it, and keeps it
  across loops.

![Bar charts of median time per loop for four ways of getting a 50 MB
and a 400 MB matrix to the workers. With share and worker_copy doMizu is
fastest; the default copied export is slowest at 400
MB.](benchmarks_files/figure-html/data-plot-1.png)

| Data | Variant | Per loop | First loop | Sent per loop | Private memory per worker |
|:---|:---|---:|---:|---:|---:|
| 50 MB | doMC (fork) | 23 ms | 25 ms | nothing | 3 MB |
| 50 MB | doMizu, default | 30 ms | 29 ms | 50 MB | 2 MB |
| 50 MB | doMizu, share = TRUE | 8.08 ms | 45 ms | 14 KB | 55 MB |
| 50 MB | doMizu, share + worker_copy | 5.22 ms | 56 ms | 14 KB | 51 MB |
| 400 MB | doMC (fork) | 44 ms | 50 ms | nothing | 20 MB |
| 400 MB | doMizu, default | 136 ms | 154 ms | 400 MB | 0 MB |
| 400 MB | doMizu, share = TRUE | 51 ms | 169 ms | 14 KB | 399 MB |
| 400 MB | doMizu, share + worker_copy | 27 ms | 204 ms | 14 KB | 400 MB |

Per loop: median of 10 loops after a warm-up. First loop: includes
sharing the data and, with worker_copy, making the copies. Sent per
loop: bytes serialized into shared memory for the loop. Private memory
per worker: memory unique to each worker (USS) while it holds the data,
above an idle worker. {.table}

How to read this:

- **Memory.** The default export holds no copy in the workers, at the
  cost of writing the data into shared memory again for every loop.
  `share = TRUE` writes it once, but each worker ends up with a private
  copy anyway once the loop body uses `[` on it. With
  `worker_copy = TRUE` those copies are made deliberately, as plain
  vectors, which makes `[` 2–3 times faster. doMC never copies the data,
  since the forked workers only read it.
- **Speed.** With `share = TRUE, worker_copy = TRUE`, doMizu is the
  fastest of the four, ahead of doMC, because a loop then only sends a
  small reference to workers that are already running.
- **Loop bodies that don’t subset.** If the loop body only uses
  whole-vector functions such as
  [`sum()`](https://rdrr.io/r/base/sum.html) or
  [`colSums()`](https://rdrr.io/r/base/colSums.html), `share = TRUE`
  stays zero-copy in the workers too: leave `worker_copy` off.

## Measuring

Times are medians from `bench::mark()` after a warm-up loop. CPU use is
measured exactly, not sampled: the CPU time of the main R process, its
reaped child processes (doMC’s forks) and the mizu workers (via
[`ps::ps_cpu_times()`](https://ps.r-lib.org/reference/ps_cpu_times.html)),
divided by wall time. Private memory is each worker’s unique set size
([`ps::ps_memory_full_info()`](https://ps.r-lib.org/reference/ps_memory_info.html)),
which excludes pages it shares with other processes, such as fork’s
copy-on-write pages and shared memory. Memory is measured on fresh
workers, after one loop and a garbage collection, so that leftovers from
the timing runs don’t count.

## Running the benchmarks

The script `bench/benchmarks.R` is in the package’s [GitHub
repository](https://github.com/sol-eng/doMizu/tree/main/bench), not in
the installed package. It needs doMizu, doMC, mori, bench and ps, and a
machine where doMC works (macOS or Linux). From a clone of the
repository:

``` sh
Rscript bench/benchmarks.R
```

It writes `loops.csv`, `data.csv` and `session.csv` to a new folder
`vignettes/benchmarks/<label>/`, and this vignette shows every folder it
finds there. Environment variables adjust a run:

- `DOMIZU_BENCH_MACHINE`: a name for the machine, used as the platform
  label here (for example `"AWS c7a.8xlarge"`). Default: the CPU model.
- `DOMIZU_BENCH_LABEL`: the folder name. Default: the OS and CPU model,
  such as `macos-apple-m4-pro`.
- `DOMIZU_BENCH_SWEEP`: worker counts for the scaling sweep, such as
  `"1,2,4,8,16,24,32"`. Default: powers of two up to the number of
  physical cores.
- `DOMIZU_BENCH_WORKERS`: the worker count for the backend comparison
  and the big-data loops. Default: 8, or fewer on smaller machines.

Use a machine that is otherwise idle, and count physical cores: on CPUs
with simultaneous multithreading (hyper-threading), workers beyond the
number of physical cores share cores, and their speedup says little
about the backends.
