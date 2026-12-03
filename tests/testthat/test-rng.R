rng_loop <- function(seed) {
  foreach(i = 1:50, .combine = c, .options.mizu = list(seed = seed)) %dopar%
    rnorm(1)
}

test_that("seed gives reproducible streams, whatever the number of workers", {
  local_mizu()
  a <- rng_loop(42)
  expect_identical(rng_loop(42), a)
  expect_false(identical(rng_loop(43), a))

  p1 <- mizu::mizu_pool(n_workers = 1L)
  withr::defer(mizu::mizu_pool_stop(p1))
  local_mizu(p1)
  expect_identical(rng_loop(42), a)
})
