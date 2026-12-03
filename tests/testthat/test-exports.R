test_that("local variables and closures are exported", {
  f <- function() {
    k <- 10
    helper <- function(x) x * k
    foreach(i = 1:10, .combine = c) %dopar% helper(i)
  }
  expect_same_as_seq(f)
})

test_that("global data and global functions are exported", {
  withr::defer(rm(list = c("dm_big", "dm_gfun"), envir = globalenv()))
  assign("dm_big", matrix(runif(1e4), 100), envir = globalenv())
  assign(
    "dm_gfun",
    local(function(j) sum(dm_big[, j]), envir = globalenv()),
    envir = globalenv()
  )
  expect_same_as_seq(\() {
    foreach(j = 1:100, .combine = c) %dopar% dm_gfun(j)
  })
})

test_that(".export and ... are honoured", {
  g <- function(x) x + 1000
  expect_same_as_seq(
    \() foreach(i = 1:5, .combine = c, .export = "g") %dopar% g(i)
  )
  dots_loop <- function(...) foreach(i = 1:5, .combine = c) %dopar% sum(i, ...)
  expect_same_as_seq(\() dots_loop(100, 200))
})

test_that("exported functions arrive byte-compiled on every run", {
  local_mizu()
  loopy <- function(n) {
    s <- 0
    for (k in seq_len(n)) {
      s <- s + k
    }
    s
  }
  bc <- unlist(lapply(1:3, \(run) {
    foreach(i = 1:8, .combine = c) %dopar%
      {
        loopy(10)
        typeof(.Internal(bodyCode(loopy))) == "bytecode"
      }
  }))
  expect_equal(bc, rep(TRUE, 24))
})

test_that(".packages are loaded on the workers", {
  expect_same_as_seq(\() {
    foreach(i = 1:4, .combine = c, .packages = "iterators") %dopar%
      nextElem(iter(i:(i + 2)))
  })
})

test_that("global functions that need no user globals keep globalenv()", {
  withr::defer(rm(
    list = c("dm_pure", "dm_data", "dm_uses"),
    envir = globalenv()
  ))
  assign(
    "dm_pure",
    local(function(n) sum(sqrt(seq_len(n))), envir = globalenv()),
    envir = globalenv()
  )
  assign("dm_data", 1:3, envir = globalenv())
  assign(
    "dm_uses",
    local(function(i) dm_data[i] + dm_pure(i), envir = globalenv()),
    envir = globalenv()
  )
  local_mizu()
  envs <- foreach(i = 1:2) %dopar%
    {
      dm_uses(i)
      c(
        pure = identical(environment(dm_pure), globalenv()),
        uses = identical(environment(dm_uses), globalenv())
      )
    }
  expect_equal(envs[[1]], c(pure = TRUE, uses = FALSE))
  expect_same_as_seq(\() foreach(i = 1:3, .combine = c) %dopar% dm_uses(i))
})
