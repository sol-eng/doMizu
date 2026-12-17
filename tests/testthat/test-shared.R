skip_if_not_installed("mori")

mat <- matrix(runif(4e5), ncol = 8) # 3.2 MB
ref <- colSums(mat)

test_that("shared objects reach the workers zero-copy", {
  local_mizu()
  mat_s <- mori::share(mat)
  got <- foreach(j = 1:8, .combine = rbind) %dopar%
    c(sum(mat_s[, j]), mori::is_shared(mat_s))
  expect_equal(got[, 1], ref, ignore_attr = TRUE)
  expect_equal(got[, 2], rep(1, 8), ignore_attr = TRUE)
})

test_that("a shared object touched in this process still ships as a reference", {
  mat_s <- mori::share(mat)
  invisible(colSums(mat_s)) # base R's colSums() materializes mat_s here
  env <- build_exports(foreach(j = 1:8), quote(mat_s[, j]), environment())
  expect_lt(length(serialize(get("mat_s", env), NULL)), 1000)
})

test_that("workers cache their mapping across loops", {
  local_mizu()
  mat_s <- mori::share(mat)
  key <- mori::shared_name(mat_s)
  for (r in 1:2) {
    cached <- foreach(j = 1:16, .combine = c) %dopar%
      {
        mat_s
        exists(key, envir = getOption("doMizu.worker_cache"))
      }
  }
  expect_equal(cached, rep(TRUE, 16))
})

test_that("share = TRUE shares large exports and reuses the share", {
  opts <- list(share = TRUE)
  env <- build_exports(foreach(j = 1:8), quote(mat[, j]), environment(), opts)
  expect_true(mori::is_shared(get("mat", env)))
  s1 <- the$master_shm[[1]]$shared
  env <- build_exports(foreach(j = 1:8), quote(mat[, j]), environment(), opts)
  expect_identical(
    mori::shared_name(get("mat", env)),
    mori::shared_name(s1)
  )
  small <- 1:10
  env <- build_exports(foreach(j = 1:2), quote(small[j]), environment(), opts)
  expect_false(mori::is_shared(get("small", env)))

  local_mizu()
  got <- foreach(j = 1:8, .combine = c, .options.mizu = opts) %dopar%
    sum(mat[, j])
  expect_equal(got, ref)
})

test_that("worker_copy gives workers a plain copy, cached across loops", {
  local_mizu()
  opts <- list(worker_copy = TRUE)
  mat_s <- mori::share(mat)
  key <- mori::shared_name(mat_s)
  got <- foreach(j = 1:8, .combine = rbind, .options.mizu = opts) %dopar%
    c(sum(mat_s[, j]), mori::is_shared(mat_s))
  expect_equal(got[, 1], ref, ignore_attr = TRUE)
  expect_equal(got[, 2], rep(0, 8), ignore_attr = TRUE)
  for (r in 1:2) {
    cached <- foreach(j = 1:16, .combine = c, .options.mizu = opts) %dopar%
      {
        mat_s
        isTRUE(getOption("doMizu.worker_cache")[[key]]$copy)
      }
  }
  expect_equal(cached, rep(TRUE, 16))

  df <- data.frame(
    a = runif(1e5),
    f = factor(sample(letters, 1e5, TRUE)),
    s = sample(letters, 1e5, TRUE)
  )
  df_s <- mori::share(df)
  got <- foreach(i = 1:4, .options.mizu = opts) %dopar% df_s
  for (g in got) expect_identical(g, df)
})

test_that("nothing shipped to the workers carries srcrefs", {
  for (f in list(worker_init, call_list, legacy_worker)) {
    expect_false(has_srcref(f))
  }
  shipped <- NULL
  local_mocked_bindings(
    mizu_map = function(.pool, .x, .f, ...) {
      shipped <<- list(.f, ...)
      stop("captured")
    },
    .package = "mizu"
  )
  local_mizu()
  mat_s <- mori::share(mat)
  try(
    foreach(j = 1:2, .errorhandling = "pass", .packages = "stats") %dopar%
      sum(mat_s[, j]),
    silent = TRUE
  )
  expect_type(shipped[[1]], "closure")
  expect_false(has_srcref(shipped))
})
