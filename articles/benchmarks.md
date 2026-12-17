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

|  | Apple M4 Pro | AWS c7a.8xlarge |
|:---|:---|:---|
| CPU | Apple M4 Pro | AMD EPYC 9R14 |
| Cores (physical / logical) | 14 / 14 | 32 / 32 |
| OS | macOS 27.2.1 | Ubuntu 24.04.5 LTS |
| R | 4.4.1 (aarch64-apple-darwin20) | 4.4.1 (x86_64-pc-linux-gnu) |
| mizu | 0.1.1 | 0.1.1 |
| mori | 0.2.2 | 0.2.2 |
| foreach | 1.5.2 | 1.5.2 |
| doMC | 1.3.8 | 1.3.8 |
| Workers compared | 8 | 8 |
| Pool start-up | 0.28 s | 0.17 s |
| Date | 2026-12-03 | 2026-12-03 |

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
| Apple M4 Pro | 10,000 tiny iterations | doMizu | 8 | 2.18 ms | 2.4 |
| Apple M4 Pro | 10,000 tiny iterations | doMC | 8 | 410 ms | 1.3 |
| Apple M4 Pro | 10,000 tiny iterations | mizu_map() directly | 8 | 0.23 ms | 4.5 |
| Apple M4 Pro | 10,000 tiny iterations | doMizu (legacy engine) | 8 | 395 ms | 1.2 |
| Apple M4 Pro | 10,000 tiny iterations | %do% (sequential) | 1 | 419 ms | 1.0 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMizu | 8 | 271 ms | 7.9 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMC | 8 | 431 ms | 5.9 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | mizu_map() directly | 8 | 277 ms | 8.0 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMizu (legacy engine) | 8 | 341 ms | 6.6 |
| Apple M4 Pro | 2,000 iterations of ~1 ms | %do% (sequential) | 1 | 2,088 ms | 1.0 |
| Apple M4 Pro | 64 iterations of ~50 ms | doMizu | 8 | 439 ms | 7.9 |
| Apple M4 Pro | 64 iterations of ~50 ms | doMC | 8 | 546 ms | 7.2 |
| Apple M4 Pro | 64 iterations of ~50 ms | mizu_map() directly | 8 | 444 ms | 8.0 |
| Apple M4 Pro | 64 iterations of ~50 ms | doMizu (legacy engine) | 8 | 442 ms | 7.8 |
| Apple M4 Pro | 64 iterations of ~50 ms | %do% (sequential) | 1 | 3,239 ms | 1.0 |
| AWS c7a.8xlarge | 10,000 tiny iterations | doMizu | 8 | 3.19 ms | 2.3 |
| AWS c7a.8xlarge | 10,000 tiny iterations | doMC | 8 | 806 ms | 1.3 |
| AWS c7a.8xlarge | 10,000 tiny iterations | mizu_map() directly | 8 | 0.50 ms | 3.7 |
| AWS c7a.8xlarge | 10,000 tiny iterations | doMizu (legacy engine) | 8 | 738 ms | 1.2 |
| AWS c7a.8xlarge | 10,000 tiny iterations | %do% (sequential) | 1 | 828 ms | 1.0 |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | doMizu | 8 | 254 ms | 7.9 |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | doMC | 8 | 482 ms | 5.2 |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | mizu_map() directly | 8 | 259 ms | 8.0 |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | doMizu (legacy engine) | 8 | 384 ms | 5.6 |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | %do% (sequential) | 1 | 2,187 ms | 1.0 |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | doMizu | 8 | 397 ms | 7.9 |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | doMC | 8 | 445 ms | 7.5 |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | mizu_map() directly | 8 | 424 ms | 7.7 |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | doMizu (legacy engine) | 8 | 409 ms | 7.8 |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | %do% (sequential) | 1 | 3,213 ms | 1.0 |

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

The more cores, the bigger the difference. On AWS c7a.8xlarge with 32
workers, the loop of 1 ms iterations runs 30x faster than sequential
with doMizu, but only 6x faster with doMC: forking 32 processes and
splitting the iterations into fixed blocks cost doMC more than the extra
workers gain. The 50 ms loop reaches 27x with doMizu and 14x with doMC;
with only 64 iterations for 32 workers, how evenly the iterations are
spread starts to matter for both.

![Line charts of speedup over sequential execution against 1 to 32
workers on the largest machine, for the 1 ms and 50 ms loops. doMizu and
mizu_map stay close to perfect scaling up to 32 workers; doMC levels off
from 16 workers on.](benchmarks_files/figure-html/scaling-big-1.png)

| Platform | Loop | Backend | 1 | 2 | 4 | 8 | 16 | 24 | 32 |
|:---|:---|:---|---:|---:|---:|---:|---:|---:|---:|
| Apple M4 Pro | 10,000 tiny iterations | doMizu | 97.4x | 119.9x | 203.8x | 191.9x |  |  |  |
| Apple M4 Pro | 10,000 tiny iterations | doMC | 1.1x | 1.1x | 1.1x | 1.0x |  |  |  |
| Apple M4 Pro | 10,000 tiny iterations | mizu_map() directly | 641.0x | 898.3x | 1337.4x | 1836.0x |  |  |  |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMizu | 1.0x | 2.0x | 3.9x | 7.7x |  |  |  |
| Apple M4 Pro | 2,000 iterations of ~1 ms | doMC | 1.0x | 1.7x | 2.9x | 4.8x |  |  |  |
| Apple M4 Pro | 2,000 iterations of ~1 ms | mizu_map() directly | 1.0x | 2.0x | 3.8x | 7.5x |  |  |  |
| Apple M4 Pro | 64 iterations of ~50 ms | doMizu | 1.0x | 1.9x | 3.8x | 7.4x |  |  |  |
| Apple M4 Pro | 64 iterations of ~50 ms | doMC | 1.0x | 1.8x | 3.0x | 5.9x |  |  |  |
| Apple M4 Pro | 64 iterations of ~50 ms | mizu_map() directly | 1.0x | 1.9x | 3.6x | 7.3x |  |  |  |
| AWS c7a.8xlarge | 10,000 tiny iterations | doMizu | 92.4x | 111.8x | 200.3x | 259.4x | 245.1x | 233.6x | 218.4x |
| AWS c7a.8xlarge | 10,000 tiny iterations | doMC | 1.2x | 1.0x | 1.0x | 1.0x | 1.1x | 1.0x | 1.0x |
| AWS c7a.8xlarge | 10,000 tiny iterations | mizu_map() directly | 679.6x | 936.3x | 1442.0x | 1665.4x | 1742.6x | 1521.6x | 1241.0x |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | doMizu | 1.1x | 2.2x | 4.4x | 8.6x | 16.9x | 21.9x | 30.2x |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | doMC | 1.0x | 1.8x | 3.1x | 4.5x | 6.2x | 5.7x | 6.0x |
| AWS c7a.8xlarge | 2,000 iterations of ~1 ms | mizu_map() directly | 1.1x | 2.2x | 4.3x | 8.4x | 17.2x | 22.6x | 31.6x |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | doMizu | 1.0x | 2.0x | 4.1x | 8.1x | 15.6x | 20.7x | 27.5x |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | doMC | 1.0x | 2.0x | 3.9x | 7.2x | 12.2x | 15.0x | 14.2x |
| AWS c7a.8xlarge | 64 iterations of ~50 ms | mizu_map() directly | 1.0x | 2.0x | 4.0x | 7.6x | 14.9x | 20.7x | 29.0x |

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
  But with mori 0.2.2, the first `[` on a shared vector makes each
  worker a private copy of the whole vector
  ([r-lib/mori#59](https://github.com/r-lib/mori/issues/59), fixed in
  mori’s development version, see
  [below](#with-moris-development-version)), and `[` on it stays slower
  than on a plain vector
  ([r-lib/mori#60](https://github.com/r-lib/mori/issues/60)).
- **doMizu, `share = TRUE, worker_copy = TRUE`:** each worker makes one
  plain copy of the shared data the first time it sees it, and keeps it
  across loops.

![Bar charts of median time per loop for four ways of getting a 50 MB
and a 400 MB matrix to the workers. With share and worker_copy doMizu is
fastest; the default copied export is slowest at 400
MB.](benchmarks_files/figure-html/data-plot-1.png)

| Platform | Data | Variant | Per loop | First loop | Sent per loop | Private memory per worker |
|:---|:---|:---|---:|---:|---:|---:|
| Apple M4 Pro | 50 MB | doMC (fork) | 24 ms | 27 ms | nothing | 3 MB |
| Apple M4 Pro | 50 MB | doMizu, default | 31 ms | 32 ms | 50 MB | 52 MB |
| Apple M4 Pro | 50 MB | doMizu, share = TRUE | 8.00 ms | 29 ms | 14 KB | 52 MB |
| Apple M4 Pro | 50 MB | doMizu, share + worker_copy | 5.14 ms | 59 ms | 14 KB | 51 MB |
| Apple M4 Pro | 400 MB | doMC (fork) | 45 ms | 50 ms | nothing | 19 MB |
| Apple M4 Pro | 400 MB | doMizu, default | 179 ms | 172 ms | 400 MB | 400 MB |
| Apple M4 Pro | 400 MB | doMizu, share = TRUE | 51 ms | 167 ms | 14 KB | 398 MB |
| Apple M4 Pro | 400 MB | doMizu, share + worker_copy | 29 ms | 204 ms | 14 KB | 399 MB |
| AWS c7a.8xlarge | 50 MB | doMC (fork) | 59 ms | 62 ms | nothing | 1 MB |
| AWS c7a.8xlarge | 50 MB | doMizu, default | 73 ms | 66 ms | 50 MB | 50 MB |
| AWS c7a.8xlarge | 50 MB | doMizu, share = TRUE | 14 ms | 90 ms | 14 KB | 50 MB |
| AWS c7a.8xlarge | 50 MB | doMizu, share + worker_copy | 11 ms | 184 ms | 14 KB | 50 MB |
| AWS c7a.8xlarge | 400 MB | doMC (fork) | 162 ms | 167 ms | nothing | 9 MB |
| AWS c7a.8xlarge | 400 MB | doMizu, default | 387 ms | 357 ms | 400 MB | 409 MB |
| AWS c7a.8xlarge | 400 MB | doMizu, share = TRUE | 83 ms | 680 ms | 14 KB | 409 MB |
| AWS c7a.8xlarge | 400 MB | doMizu, share + worker_copy | 52 ms | 888 ms | 14 KB | 409 MB |

Per loop: median of 10 loops after a warm-up. First loop: includes
sharing the data and, with worker_copy, making the copies. Sent per
loop: bytes serialized into shared memory for the loop. Private memory
per worker: memory unique to each worker (USS) while it holds the data,
above an idle worker. {.table}

How to read this:

- **Memory.** With a loop body that subsets the data and mori 0.2.2,
  every doMizu variant ends up with one private copy of it per worker:
  the default export copies it in every loop, `share = TRUE` copies it
  at the first `[`, and `worker_copy = TRUE` copies it once,
  deliberately, as a plain vector, which makes `[` 2–3 times faster.
  doMC never copies the data, since the forked workers only read it:
  when memory is tight, doMC is the frugal choice.
- **Speed.** With `share = TRUE, worker_copy = TRUE`, doMizu is the
  fastest of the four, ahead of doMC, because a loop then only sends a
  small reference to workers that are already running.
- **Loop bodies that don’t subset.** If the loop body only uses
  functions that read the data without copying it, such as
  [`sum()`](https://rdrr.io/r/base/sum.html), `share = TRUE` stays
  zero-copy in the workers: leave `worker_copy` off. Not every
  whole-vector function qualifies:
  [`colSums()`](https://rdrr.io/r/base/colSums.html), for one, also
  makes each worker a private copy of a shared matrix. That is a base R
  issue, not a mori one: R’s
  [`colSums()`](https://rdrr.io/r/base/colSums.html) asks for write
  access to the data, although it only reads it, and write access to
  shared data forces a copy. [`sum()`](https://rdrr.io/r/base/sum.html)
  asks for read access only.

### With mori’s development version

mori’s development version (0.2.2.9000) fixes the copy at the first `[`.
The same benchmark on the Apple M4 Pro, with mori 0.2.2 from CRAN and
with mori 0.2.2.9000, 8 workers:

| Data | Variant | mori | Per loop | First loop | Private memory per worker |
|:---|:---|:---|---:|---:|---:|
| 50 MB | share = TRUE | 0.2.2 | 8.00 ms | 29 ms | 52 MB |
| 50 MB | share = TRUE | 0.2.2.9000 | 7.65 ms | 18 ms | 2 MB |
| 50 MB | share + worker_copy | 0.2.2 | 5.14 ms | 59 ms | 51 MB |
| 50 MB | share + worker_copy | 0.2.2.9000 | 5.18 ms | 57 ms | 51 MB |
| 400 MB | share = TRUE | 0.2.2 | 51 ms | 167 ms | 398 MB |
| 400 MB | share = TRUE | 0.2.2.9000 | 46 ms | 77 ms | 0 MB |
| 400 MB | share + worker_copy | 0.2.2 | 29 ms | 204 ms | 399 MB |
| 400 MB | share + worker_copy | 0.2.2.9000 | 31 ms | 204 ms | 400 MB |

share = TRUE with mori from CRAN and mori’s development version, on the
same machine. Measured as above. {.table style="width:100%;"}

With the development version, `share = TRUE` keeps the data zero-copy in
the workers even when the loop body subsets it: no private copy, and a
faster first loop. Each `[` is still slower on shared data than on a
plain vector ([r-lib/mori#60](https://github.com/r-lib/mori/issues/60)
is open), so `worker_copy = TRUE` stays the fastest per loop. From the
next mori release on, it trades one copy of the data per worker for that
speed.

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
