test_that("registerDoMizu() sets up the backend", {
  local_mizu()
  expect_equal(foreach::getDoParName(), "doMizu")
  expect_equal(foreach::getDoParWorkers(), 2L)
  expect_match(foreach::getDoParVersion(), "^mizu ")
  expect_true(foreach::getDoParRegistered())
})

test_that("registerDoMizu() rejects non-pools", {
  expect_snapshot(registerDoMizu(1), error = TRUE)
})

test_that("%domizu% runs on mizu without touching the registered backend", {
  foreach::registerDoSEQ()
  withr::local_options(doMizu.pool = test_pool())
  x <- foreach(i = 1:20, .combine = c) %domizu% (i * 2)
  expect_identical(x, (1:20) * 2)
  expect_equal(foreach::getDoParName(), "doSEQ")
})

test_that("non-list .options.mizu is ignored with a warning", {
  local_mizu()
  expect_snapshot(
    x <- foreach(i = 1:3, .combine = c, .options.mizu = 1) %dopar% i
  )
  expect_identical(x, 1:3)
})
