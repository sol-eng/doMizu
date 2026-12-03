test_that("basic loops and .combine match %do%", {
  expect_same_as_seq(\() foreach(i = 1:100) %dopar% i^2)
  expect_same_as_seq(\() foreach(i = 1:100, .combine = c) %dopar% i^2)
  expect_same_as_seq(\() {
    foreach(i = 1:20, .combine = rbind) %dopar% c(i, i^2, sqrt(i))
  })
  expect_same_as_seq(
    \() foreach(i = 1:50, .combine = "+") %dopar% (diag(3) * i)
  )
  expect_same_as_seq(\() {
    foreach(i = 1:10, .combine = cbind, .multicombine = TRUE) %dopar% rep(i, 3)
  })
  expect_same_as_seq(\() foreach(i = integer(0)) %dopar% i)
})

test_that("iteration arguments match %do%", {
  expect_same_as_seq(\() {
    foreach(a = 1:10, b = letters[1:10], .combine = c) %dopar% paste0(b, a)
  })
  expect_same_as_seq(\() {
    foreach(
      r = iterators::iter(matrix(1:12, 4), by = "row"),
      .combine = c
    ) %dopar%
      sum(r)
  })
  expect_same_as_seq(\() {
    foreach(x = list(a = 1:3, b = 4:6), .combine = c) %dopar% sum(x)
  })
  expect_same_as_seq(\() foreach(x = c(a = 1, b = 2, c = 3)) %dopar% x)
  expect_same_as_seq(\() {
    foreach(a = 1:10, b = 1:4, c = letters[1:7], .combine = c) %dopar%
      paste0(c, a * b)
  })
  expect_same_as_seq(\() foreach(s = month.name, .combine = c) %dopar% nchar(s))
  expect_same_as_seq(\() {
    foreach(f = factor(c("x", "y", "x")), .combine = c) %dopar% as.character(f)
  })
  expect_same_as_seq(\() {
    foreach(
      row = iterators::iter(data.frame(a = 1:3, b = 4:6), by = "row"),
      .combine = c
    ) %dopar%
      (row$a + row$b)
  })
})

test_that("combine edge cases match %do%", {
  expect_same_as_seq(\() {
    foreach(i = 1:250, .combine = rbind) %dopar% c(a = i, b = i^2)
  })
  expect_same_as_seq(\() foreach(i = 1:30, .combine = c, .init = -1) %dopar% i)
  expect_same_as_seq(
    \() foreach(i = 1:30, .combine = c, .final = sum) %dopar% i
  )
  expect_same_as_seq(\() {
    foreach(
      i = 1:20,
      .combine = \(...) paste(..., sep = "|"),
      .multicombine = TRUE,
      .maxcombine = 3
    ) %dopar%
      as.character(i)
  })
  expect_same_as_seq(\() foreach(i = 1:20, .combine = "-") %dopar% i)
  expect_same_as_seq(\() foreach(i = 1:6) %dopar% if (i %% 2) NULL else i)
  expect_same_as_seq(\() {
    sort(foreach(i = 1:50, .combine = c, .inorder = FALSE) %dopar% i)
  })
  expect_same_as_seq(\() {
    foreach(i = 1:20, .combine = c) %dopar%
      {
        s <- 0
        for (k in 1:i) {
          s <- s + k
        }
        s
      }
  })
})

test_that("filtered and nested loops match %do%", {
  expect_same_as_seq(\() {
    foreach(i = 1:20, .combine = c) %:% when(i %% 3 == 0) %dopar% i^2
  })
  expect_same_as_seq(\() {
    foreach(a = 1:3, .combine = rbind) %:%
      foreach(b = 1:4, .combine = c) %dopar%
      (a * 10 + b)
  })
})

test_that("template writes results straight into shared memory", {
  local_mizu()
  tv <- foreach(
    i = 1:1000,
    .combine = c,
    .options.mizu = list(template = numeric(1))
  ) %dopar%
    sqrt(i)
  expect_identical(tv, sqrt(1:1000))
  tl <- foreach(i = 1:5, .options.mizu = list(template = integer(1))) %dopar% i
  expect_identical(tl, as.list(1:5))
})

test_that("template is ignored when errors are caught", {
  local_mizu()
  expect_snapshot(
    x <- foreach(
      i = 1:3,
      .combine = c,
      .errorhandling = "remove",
      .options.mizu = list(template = integer(1))
    ) %dopar%
      i
  )
  expect_identical(x, 1:3)
})

test_that("fast and legacy engines agree", {
  local_mizu()
  legacy <- foreach(
    i = 1:30,
    .combine = rbind,
    .options.mizu = list(fast = FALSE)
  ) %dopar%
    c(i, i)
  fast <- foreach(i = 1:30, .combine = rbind) %dopar% c(i, i)
  expect_identical(fast, legacy)
})
