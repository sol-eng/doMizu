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

|  | Apple M4 Pro | AWS c6i.32xlarge |
|:---|:---|:---|
| CPU | Apple M4 Pro | Intel(R) Xeon(R) Platinum 8375C CPU @ 2.90GHz |
| Cores (physical / logical) | 14 / 14 | 64 / 64 |
| OS | macOS 27.2.1 | Ubuntu 24.04.5 LTS |
| R | 4.4.1 (aarch64-apple-darwin20) | 4.6.0 (x86_64-pc-linux-gnu) |
| mizu | 0.1.1 | 0.1.1 |
| mori | 0.3.0 | 0.3.0 |
| foreach | 1.5.2 | 1.5.2 |
| doMC | 1.3.8 | 1.3.8 |
| Workers compared | 8 | 8 |
| Pool start-up | 0.28 s | 0.23 s |
| Date | 2026-12-17 | 2026-12-17 |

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

| Platform | Loop | Backend | Workers | Median time | Cores busy |
|:---|:---|:---|---:|---:|---:|
| Apple M4 Pro | 10,000 tiny iterations | doMizu | 8 | 1.79 ms | 2.0 |
| Apple M4 Pro | 10,000 tiny iterations | doMC | 8 | 386 ms | 1.3 |
| Apple M4 Pro | 10,000 tiny iterations | mizu_map() directly | 8 | 0.27 ms | 4.4 |
| Apple M4 Pro | 10,000 tiny iterations | doMizu (legacy engine) | 8 | 351 ms | 1.2 |
| Apple M4 Pro | 10,000 tiny iterations | %do% (sequential) | 1 | 418 ms | 1.0 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMizu | 8 | 268 ms | 7.8 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMC | 8 | 464 ms | 6.2 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | mizu_map() directly | 8 | 272 ms | 7.9 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMizu (legacy engine) | 8 | 339 ms | 6.4 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | %do% (sequential) | 1 | 2,104 ms | 1.0 |
| Apple M4 Pro | 64 iterations of ~50 ms | doMizu | 8 | 451 ms | 7.9 |
| Apple M4 Pro | 64 iterations of ~50 ms | doMC | 8 | 549 ms | 7.4 |
| Apple M4 Pro | 64 iterations of ~50 ms | mizu_map() directly | 8 | 451 ms | 7.9 |
| Apple M4 Pro | 64 iterations of ~50 ms | doMizu (legacy engine) | 8 | 433 ms | 7.8 |
| Apple M4 Pro | 64 iterations of ~50 ms | %do% (sequential) | 1 | 3,220 ms | 1.0 |
| AWS c6i.32xlarge | 10,000 tiny iterations | doMizu | 8 | 3.86 ms | 2.3 |
| AWS c6i.32xlarge | 10,000 tiny iterations | doMC | 8 | 802 ms | 1.2 |
| AWS c6i.32xlarge | 10,000 tiny iterations | mizu_map() directly | 8 | 0.58 ms | 4.0 |
| AWS c6i.32xlarge | 10,000 tiny iterations | doMizu (legacy engine) | 8 | 754 ms | 1.2 |
| AWS c6i.32xlarge | 10,000 tiny iterations | %do% (sequential) | 1 | 897 ms | 1.0 |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | doMizu | 8 | 263 ms | 7.9 |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | doMC | 8 | 433 ms | 5.1 |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | mizu_map() directly | 8 | 255 ms | 8.0 |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | doMizu (legacy engine) | 8 | 406 ms | 5.5 |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | %do% (sequential) | 1 | 2,171 ms | 1.0 |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | doMizu | 8 | 425 ms | 7.7 |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | doMC | 8 | 417 ms | 7.5 |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | mizu_map() directly | 8 | 422 ms | 7.7 |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | doMizu (legacy engine) | 8 | 418 ms | 7.6 |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | %do% (sequential) | 1 | 3,132 ms | 1.0 |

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

The more cores, the bigger the difference. On AWS c6i.32xlarge with 64
workers, the loop of 1 ms iterations runs 54x faster than sequential
with doMizu, but only 6x faster with doMC: forking 64 processes and
splitting the iterations into fixed blocks cost doMC more than the extra
workers gain. The 50 ms loop reaches 36x with doMizu and 17x with doMC;
with only 64 iterations for 64 workers, how evenly the iterations are
spread starts to matter for both.

![Line charts of speedup over sequential execution against the number of
workers on the largest machine, for the 1 ms and 50 ms loops. doMizu and
mizu_map keep gaining up to the highest worker count; doMC gains much
less and levels off at the higher worker
counts.](benchmarks_files/figure-html/scaling-big-1.png)

| Platform | Loop | Backend | 1 | 2 | 4 | 8 | 16 | 32 | 64 |
|:---|:---|:---|---:|---:|---:|---:|---:|---:|---:|
| Apple M4 Pro | 10,000 tiny iterations | doMizu | 100.5x | 108.3x | 207.5x | 233.4x |  |  |  |
| Apple M4 Pro | 10,000 tiny iterations | doMC | 1.2x | 1.0x | 1.1x | 1.1x |  |  |  |
| Apple M4 Pro | 10,000 tiny iterations | mizu_map() directly | 695.6x | 914.8x | 1446.6x | 1542.6x |  |  |  |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMizu | 1.0x | 2.0x | 4.0x | 7.8x |  |  |  |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMC | 1.0x | 1.8x | 2.9x | 4.5x |  |  |  |
| Apple M4 Pro | 2,000 iterations of ~1 ms | mizu_map() directly | 1.0x | 2.0x | 3.9x | 7.7x |  |  |  |
| Apple M4 Pro | 64 iterations of ~50 ms | doMizu | 1.0x | 1.9x | 3.8x | 7.1x |  |  |  |
| Apple M4 Pro | 64 iterations of ~50 ms | doMC | 1.0x | 1.8x | 3.2x | 5.9x |  |  |  |
| Apple M4 Pro | 64 iterations of ~50 ms | mizu_map() directly | 1.0x | 1.9x | 3.8x | 7.1x |  |  |  |
| AWS c6i.32xlarge | 10,000 tiny iterations | doMizu | 90.1x | 112.0x | 208.6x | 232.6x | 220.2x | 210.4x | 208.3x |
| AWS c6i.32xlarge | 10,000 tiny iterations | doMC | 1.2x | 1.1x | 1.1x | 1.1x | 1.1x | 1.1x | 1.0x |
| AWS c6i.32xlarge | 10,000 tiny iterations | mizu_map() directly | 608.2x | 896.1x | 1369.5x | 1546.6x | 1676.7x | 1419.4x | 795.9x |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | doMizu | 1.1x | 2.1x | 4.2x | 8.2x | 16.0x | 31.0x | 53.9x |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | doMC | 1.0x | 1.9x | 3.1x | 5.0x | 6.3x | 7.3x | 6.3x |
| AWS c6i.32xlarge | 2,000 iterations of ~1 ms | mizu_map() directly | 1.1x | 2.2x | 4.3x | 8.5x | 16.8x | 33.5x | 61.4x |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | doMizu | 1.0x | 1.9x | 3.8x | 7.4x | 13.7x | 27.9x | 36.0x |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | doMC | 1.0x | 2.0x | 3.9x | 7.5x | 13.2x | 18.6x | 17.4x |
| AWS c6i.32xlarge | 64 iterations of ~50 ms | mizu_map() directly | 1.0x | 2.0x | 3.9x | 7.4x | 12.8x | 29.9x | 40.6x |

Speedup over sequential %do%, by number of workers. {.table}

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
- **doMizu, by default:** `bigmat` is exported with the loop: it is
  serialized once per loop into mizu’s shared memory, and each worker
  deserializes its own copy from there. Each loop pays for writing the
  data again, and for every worker’s copy.
- **doMizu, `share = TRUE`:** the export is shared once with
  [`mori::share()`](https://mori.r-lib.org/reference/share.html) and
  reused while it is unchanged, so a loop sends only a small reference.
  The workers map the shared memory and read it in place, without
  copying it, but `[` on shared data is slower than on a plain vector.
- **doMizu, `share = TRUE, worker_copy = TRUE`:** each worker makes one
  plain copy of the shared data the first time it sees it, and keeps it
  across loops, to get the speed of `[` on a plain vector.

![Bar charts of median time per loop for four ways of getting a 50 MB
and a 400 MB matrix to the workers. With share and worker_copy doMizu is
fastest; the default copied export is slowest at 400
MB.](benchmarks_files/figure-html/data-plot-1.png)

| Platform | Data | Variant | Per loop | First loop | Sent per loop | Private memory per worker |
|:---|:---|:---|---:|---:|---:|---:|
| Apple M4 Pro | 50 MB | doMC (fork) | 25 ms | 30 ms | nothing | 3 MB |
| Apple M4 Pro | 50 MB | doMizu, default | 32 ms | 37 ms | 50 MB | 52 MB |
| Apple M4 Pro | 50 MB | doMizu, share = TRUE | 7.44 ms | 20 ms | 14 KB | 2 MB |
| Apple M4 Pro | 50 MB | doMizu, share + worker_copy | 5.09 ms | 63 ms | 14 KB | 52 MB |
| Apple M4 Pro | 400 MB | doMC (fork) | 44 ms | 47 ms | nothing | 19 MB |
| Apple M4 Pro | 400 MB | doMizu, default | 189 ms | 186 ms | 400 MB | 400 MB |
| Apple M4 Pro | 400 MB | doMizu, share = TRUE | 48 ms | 79 ms | 14 KB | 0 MB |
| Apple M4 Pro | 400 MB | doMizu, share + worker_copy | 30 ms | 216 ms | 14 KB | 400 MB |
| AWS c6i.32xlarge | 50 MB | doMC (fork) | 39 ms | 46 ms | nothing | 1 MB |
| AWS c6i.32xlarge | 50 MB | doMizu, default | 75 ms | 74 ms | 50 MB | 51 MB |
| AWS c6i.32xlarge | 50 MB | doMizu, share = TRUE | 14 ms | 63 ms | 14 KB | 1 MB |
| AWS c6i.32xlarge | 50 MB | doMizu, share + worker_copy | 10 ms | 116 ms | 14 KB | 51 MB |
| AWS c6i.32xlarge | 400 MB | doMC (fork) | 104 ms | 107 ms | nothing | 9 MB |
| AWS c6i.32xlarge | 400 MB | doMizu, default | 407 ms | 444 ms | 400 MB | 409 MB |
| AWS c6i.32xlarge | 400 MB | doMizu, share = TRUE | 65 ms | 237 ms | 14 KB | 9 MB |
| AWS c6i.32xlarge | 400 MB | doMizu, share + worker_copy | 37 ms | 467 ms | 14 KB | 409 MB |

Per loop: median of 10 loops after a warm-up. First loop: includes
sharing the data and, with worker_copy, making the copies. Sent per
loop: bytes serialized into shared memory for the loop. Private memory
per worker: memory unique to each worker (USS) while it holds the data,
above an idle worker. {.table}

How to read this:

- **Memory.** The default export gives every worker a private copy of
  the data, in every loop. With `share = TRUE`, the workers read the
  same shared memory and need next to no private memory of their own,
  like doMC’s forked workers, even when the loop body subsets the data
  with `[`. `worker_copy = TRUE` copies it once per worker,
  deliberately, as a plain vector: that is the price of the faster `[`.
- **Speed.** With `share = TRUE, worker_copy = TRUE`, doMizu is the
  fastest of the four, ahead of doMC, because a loop then only sends a
  small reference to workers that are already running. `share = TRUE`
  alone is slower per loop, because `[` on shared data is slower, but it
  is usually still faster than doMC and needs no extra memory.
- **Loop bodies that don’t subset.** If the loop body only uses
  functions that read the data without copying it, such as
  [`sum()`](https://rdrr.io/r/base/sum.html), there is nothing to gain
  from `worker_copy`: leave it off. Not every whole-vector function
  qualifies: [`colSums()`](https://rdrr.io/r/base/colSums.html), for
  one, also makes each worker a private copy of a shared matrix. That is
  a base R issue, not a mori one: R’s
  [`colSums()`](https://rdrr.io/r/base/colSums.html) asks for write
  access to the data, although it only reads it, and write access to
  shared data forces a copy. [`sum()`](https://rdrr.io/r/base/sum.html)
  asks for read access only.

## Measuring

Times are medians from `bench::mark()` after a warm-up loop. CPU use is
measured exactly, not sampled: the CPU time of the main R process, its
reaped child processes (doMC’s forks) and the mizu workers (via
[`ps::ps_cpu_times()`](https://ps.r-lib.org/reference/ps_cpu_times.html)),
divided by wall time. Private memory is each worker’s unique set size
([`ps::ps_memory_full_info()`](https://ps.r-lib.org/reference/ps_memory_info.html)),
which excludes pages it shares with other processes, such as fork’s
copy-on-write pages and shared memory. Memory is measured on fresh
workers, in their first loop with the data and after a garbage
collection, so that leftovers from the timing runs don’t count. (On
macOS, a worker that already held a copy reuses the same memory for the
next one, and its unique set size then doesn’t count it.)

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
  label here (for example `"AWS c6i.32xlarge"`). Default: the CPU model.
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
