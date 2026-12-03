# Benchmarks behind vignette("benchmarks", package = "doMizu").
#
# Run with the package root as working directory (needs doMC, mori, bench and
# ps; macOS or Linux), e.g. Rscript bench/benchmarks.R. See bench/README.md.
#
# Writes vignettes/benchmarks/<label>/{loops,data,session}.csv, which the
# vignette reads (one folder per machine). Takes 10-30 minutes and up to
# ~8 GB of memory.
#
# Environment variables (all optional):
#   DOMIZU_BENCH_MACHINE  free-text machine name for the vignette,
#                         e.g. "AWS c7a.8xlarge"
#   DOMIZU_BENCH_LABEL    output folder name (default: OS + CPU)
#   DOMIZU_BENCH_SWEEP    worker counts for the scaling runs, e.g. "1,2,4,8,16,32"
#                         (default: powers of two up to the physical cores)
#   DOMIZU_BENCH_WORKERS  workers for the backend comparison and the big-data
#                         runs (default: 8)
suppressPackageStartupMessages({
  library(foreach)
  library(doMC)
  library(doMizu)
})
stopifnot(file.exists("DESCRIPTION"))

`%||%` <- function(x, y) if (is.null(x) || (length(x) == 1 && is.na(x))) y else x
env_int <- function(name, default) {
  x <- Sys.getenv(name)
  if (!nzchar(x)) {
    return(default)
  }
  as.integer(strsplit(x, "[, ]+")[[1]])
}
physical_cores <- parallel::detectCores(logical = FALSE)
if (is.na(physical_cores)) physical_cores <- parallel::detectCores()
W <- env_int("DOMIZU_BENCH_WORKERS", min(8L, physical_cores))
SWEEP <- sort(unique(env_int(
  "DOMIZU_BENCH_SWEEP",
  2L^(0:floor(log2(physical_cores)))
)))

cpu <- tryCatch(
  if (Sys.info()[["sysname"]] == "Darwin") {
    system("sysctl -n machdep.cpu.brand_string", intern = TRUE)
  } else {
    trimws(sub(
      ".*: ",
      "",
      grep("model name", readLines("/proc/cpuinfo"), value = TRUE)[1]
    ))
  },
  error = function(e) NA_character_
)
os <- if (Sys.info()[["sysname"]] == "Darwin") "macos" else tolower(Sys.info()[["sysname"]])
label <- Sys.getenv(
  "DOMIZU_BENCH_LABEL",
  paste(os, gsub("[^a-z0-9]+", "-", tolower(cpu %||% "unknown")), sep = "-")
)
label <- gsub("^-|-$", "", label)
out_dir <- file.path("vignettes", "benchmarks", label)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
cat(sprintf(
  "Writing to %s | %d physical cores | sweep %s | comparison at %d workers\n",
  out_dir, physical_cores, paste(SWEEP, collapse = ","), W
))

# ---- measurement helpers ------------------------------------------------------

med <- function(f, iters) {
  f() # warm-up: worker package loads, JIT, page faults, caches
  as.numeric(
    bench::mark(
      f(),
      iterations = iters,
      check = FALSE,
      memory = FALSE,
      filter_gc = FALSE
    )$median
  )
}

# PIDs of a mizu pool's workers
worker_pids <- function(pool) {
  n <- mizu::mizu_pool_info(pool)$max_workers
  unique(unlist(mizu::mizu_collect(mizu::mizu_map(
    pool,
    seq_len(4L * n),
    function(i) {
      Sys.sleep(0.05)
      Sys.getpid()
    }
  ))))
}

# CPU seconds used by this process, its reaped children (doMC's forks), and
# the given (mizu worker) processes
cpu_seconds <- function(pids = integer(0)) {
  pt <- proc.time()
  own <- sum(
    pt[c("user.self", "sys.self", "user.child", "sys.child")],
    na.rm = TRUE
  )
  workers <- vapply(
    pids,
    function(pid) {
      ct <- ps::ps_cpu_times(ps::ps_handle(pid))
      ct[["user"]] + ct[["system"]]
    },
    0
  )
  own + sum(workers)
}

# Average number of CPU cores kept busy while `f` runs (repeated for ~2 s)
cores_busy <- function(f, pids = integer(0), seconds = 2) {
  t1 <- system.time(f())[["elapsed"]]
  reps <- max(1L, ceiling(seconds / max(t1, 1e-3)))
  c0 <- cpu_seconds(pids)
  el <- system.time(for (k in seq_len(reps)) f())[["elapsed"]]
  (cpu_seconds(pids) - c0) / el
}

# Memory unique to the calling process (not shared with any other process:
# pages shared copy-on-write after fork() or mapped from shared memory are
# excluded), in MB
private_mb <- function() ps::ps_memory_full_info()[["uss"]] / 2^20

# ---- 1. Loop overhead and compute ------------------------------------------
burn <- function(n) {
  s <- 0
  for (k in seq_len(n)) s <- s + sqrt(k)
  s
}
calib <- local({
  t <- system.time(for (r in 1:5) burn(1e6))[["elapsed"]] / 5
  1e6 / (t * 1000) # iterations per ms
})
n_1ms <- round(calib)
n_50ms <- round(50 * calib)

# Task function for calling mizu_map() directly (same work as burn()). It is
# self-contained, as mizu_map() ships only the function. Defined at top level on
# purpose: a function created inside another function keeps that function's
# frame as its environment, and every base-function lookup in its loop then
# misses R's global variable cache (~18% slower here).
burn_task <- function(i, n) {
  s <- 0
  for (k in seq_len(n)) s <- s + sqrt(k)
  s
}

workloads <- list(
  fine = list(
    label = "10,000 tiny iterations",
    iters = 10,
    loop = function(o)
      foreach(i = 1:10000, .combine = c, .options.mizu = o) %dopar% sqrt(i),
    raw = function(p)
      mizu::mizu_collect(mizu::mizu_map(
        p,
        1:10000,
        sqrt,
        .template = numeric(1)
      ))
  ),
  medium = list(
    label = "2,000 iterations of ~1 ms",
    iters = 5,
    loop = function(o)
      foreach(i = 1:2000, .combine = c, .options.mizu = o) %dopar% burn(n_1ms),
    raw = function(p)
      mizu::mizu_collect(mizu::mizu_map(
        p,
        1:2000,
        burn_task,
        n = n_1ms,
        .template = numeric(1)
      ))
  ),
  coarse = list(
    label = "64 iterations of ~50 ms",
    iters = 3,
    loop = function(o)
      foreach(i = 1:64, .combine = c, .options.mizu = o) %dopar% burn(n_50ms),
    raw = function(p)
      mizu::mizu_collect(mizu::mizu_map(
        p,
        1:64,
        burn_task,
        n = n_50ms,
        .template = numeric(1)
      ))
  )
)

loops <- list()
add_loop <- function(wl, backend, workers, f, pids = integer(0)) {
  secs <- med(f, workloads[[wl]]$iters)
  cores <- cores_busy(f, pids)
  loops[[length(loops) + 1L]] <<- data.frame(
    workload = wl,
    label = workloads[[wl]]$label,
    backend = backend,
    workers = workers,
    median_ms = round(secs * 1e3, 3),
    cores_busy = round(cores, 2)
  )
  cat(sprintf(
    "  %-7s %-24s W=%-2d %10.2f ms  %5.2f cores busy\n",
    wl,
    backend,
    workers,
    secs * 1e3,
    cores
  ))
}

cat("Loop overhead and compute\n")
registerDoSEQ()
for (wl in names(workloads)) {
  add_loop(wl, "%do% (sequential)", 1L, \() workloads[[wl]]$loop(list()))
}
startup_s <- NA_real_
for (w_n in sort(unique(c(SWEEP, W)))) {
  t_start <- system.time(p <- mizu::mizu_pool(n_workers = w_n))[["elapsed"]]
  if (w_n == W) startup_s <- t_start
  p_pids <- worker_pids(p)
  for (wl in names(workloads)) {
    w <- workloads[[wl]]
    registerDoMC(w_n)
    add_loop(wl, "doMC", w_n, \() w$loop(list()))
    registerDoMizu(p)
    if (w_n == W) {
      add_loop(
        wl,
        "doMizu (legacy engine)",
        w_n,
        \() w$loop(list(fast = FALSE)),
        p_pids
      )
    }
    add_loop(wl, "doMizu", w_n, \() w$loop(list()), p_pids)
    add_loop(wl, "mizu_map() directly", w_n, \() w$raw(p), p_pids)
  }
  mizu::mizu_pool_stop(p)
}
registerDoSEQ()

# ---- 2. Big data: how the data reaches the workers -------------------------

# Bytes serialized into shared memory for one loop: the staged function with
# its environment of exports, plus the constants
staged_bytes <- function(f) {
  acc <- new.env()
  acc$bytes <- 0
  suppressMessages(trace(
    "mizu_map",
    where = asNamespace("mizu"),
    print = FALSE,
    tracer = bquote(assign(
      "bytes",
      length(serialize(list(.f, ...), NULL)),
      envir = .(acc)
    ))
  ))
  on.exit(suppressMessages(untrace("mizu_map", where = asNamespace("mizu"))))
  f()
  acc$bytes
}

variants <- list(
  "doMC (fork)" = list(backend = "doMC", opts = list()),
  "doMizu, copied" = list(backend = "doMizu", opts = list()),
  "doMizu, share = TRUE" = list(backend = "doMizu", opts = list(share = TRUE)),
  "doMizu, share + worker_copy" = list(
    backend = "doMizu",
    opts = list(share = TRUE, worker_copy = TRUE)
  )
)

data_rows <- list()
for (mb in c(50, 400)) {
  bigmat <- matrix(runif(mb * 2^20 / 8), ncol = 64)
  cat(sprintf(
    "\nBig data: %d MB global matrix, 64 column sums, %d workers\n",
    mb,
    W
  ))
  for (nm in names(variants)) {
    v <- variants[[nm]]
    # forget shares made for an earlier variant, so each one pays its own
    assign("master_shm", NULL, envir = doMizu:::the)
    invisible(gc())
    loop <- function() {
      foreach(j = 1:64, .combine = c, .options.mizu = v$opts) %dopar%
        sum(bigmat[, j])
    }
    # Each worker's private memory after one more column (and a gc(), so
    # temporaries don't count): what the worker holds of the data
    mem_probe <- function(touch = TRUE) {
      foreach(i = 1:(4 * W), .combine = c, .options.mizu = v$opts) %dopar%
        {
          if (touch) invisible(bigmat[, 1 + i %% 64])
          invisible(gc())
          private_mb()
        }
    }
    idle_probe <- function() {
      median(
        foreach(i = 1:(4 * W), .combine = c) %dopar%
          {
            invisible(gc())
            private_mb()
          }
      )
    }
    use_backend <- function() {
      if (v$backend == "doMC") {
        registerDoMC(W)
        return(NULL)
      }
      pool <- mizu::mizu_pool(n_workers = W)
      registerDoMizu(pool)
      pool
    }

    # timing and CPU
    pool <- use_backend()
    pids <- if (is.null(pool)) integer(0) else worker_pids(pool)
    first <- system.time(loop())[["elapsed"]]
    median_s <- med(loop, 10)
    bytes <- if (is.null(pool)) 0 else staged_bytes(loop)
    cores <- cores_busy(loop, pids)
    if (!is.null(pool)) mizu::mizu_pool_stop(pool)

    # memory, on fresh workers, in their first loop with the data: the
    # repeated loops above leave garbage copies behind (until R's GC runs),
    # and under that memory pressure the OS compresses pages, which then no
    # longer count as resident. And no warm-up loop: on macOS a worker that
    # already held a copy reuses the same pages for the next one, and USS
    # then doesn't count them.
    assign("master_shm", NULL, envir = doMizu:::the)
    invisible(gc())
    pool <- use_backend()
    idle_mb <- idle_probe()
    held_mb <- median(mem_probe()) - idle_mb
    if (!is.null(pool)) mizu::mizu_pool_stop(pool)
    registerDoSEQ()
    row <- data.frame(
      size_mb = mb,
      variant = nm,
      first_ms = round(first * 1e3, 1),
      median_ms = round(median_s * 1e3, 2),
      staged_bytes = bytes,
      worker_private_mb = round(held_mb),
      cores_busy = round(cores, 2)
    )
    data_rows[[length(data_rows) + 1L]] <- row
    cat(sprintf(
      "  %-28s first %6.1f | median %7.2f ms | staged %10.0f B | private per worker %5.0f MB | %4.2f cores\n",
      nm,
      row$first_ms,
      row$median_ms,
      bytes,
      row$worker_private_mb,
      row$cores_busy
    ))
  }
  rm(bigmat)
  invisible(gc())
}

# ---- write ------------------------------------------------------------------
pkgs <- c("mizu", "mori", "foreach", "doMC", "doMizu")
session <- data.frame(
  key = c(
    "date",
    "machine",
    "R",
    "platform",
    "os",
    "cpu",
    "cores",
    "logical_cores",
    "workers",
    pkgs,
    "pool_startup_s"
  ),
  value = c(
    format(Sys.Date()),
    Sys.getenv("DOMIZU_BENCH_MACHINE", NA_character_),
    as.character(getRversion()),
    R.version$platform,
    utils::osVersion %||% NA_character_,
    cpu,
    physical_cores,
    parallel::detectCores(),
    W,
    vapply(pkgs, \(p) as.character(packageVersion(p)), ""),
    round(startup_s, 2)
  )
)
write.csv(
  do.call(rbind, loops),
  file.path(out_dir, "loops.csv"),
  row.names = FALSE
)
write.csv(
  do.call(rbind, data_rows),
  file.path(out_dir, "data.csv"),
  row.names = FALSE
)
write.csv(session, file.path(out_dir, "session.csv"), row.names = FALSE)
cat("\nWrote", out_dir, "\n")
