err_loop <- function(eh) {
  foreach(i = 1:10, .combine = c, .errorhandling = eh) %dopar%
    {
      if (i %% 3 == 0) {
        stop("boom at ", i)
      }
      i
    }
}

test_that(".errorhandling = 'remove' matches %do%", {
  expect_same_as_seq(\() err_loop("remove"))
  expect_same_as_seq(\() {
    foreach(i = 1:12, .combine = rbind, .errorhandling = "remove") %dopar%
      {
        if (i %% 4 == 0) {
          stop("x")
        }
        c(i, -i)
      }
  })
})

test_that(".errorhandling = 'pass' returns the condition", {
  local_mizu()
  r <- foreach(i = 1:6, .errorhandling = "pass") %dopar%
    {
      if (i == 4) {
        stop("bad 4")
      }
      i
    }
  expect_s3_class(r[[4]], "error")
  expect_equal(conditionMessage(r[[4]]), "bad 4")
  expect_identical(r[-4], as.list(c(1:3, 5:6)))
})

test_that(".errorhandling = 'stop' reports the failing task", {
  local_mizu()
  expect_snapshot(err_loop("stop"), error = TRUE)
  expect_snapshot(
    foreach(i = 1:5) %dopar% if (i == 2) stop("bad") else i,
    error = TRUE
  )
  expect_identical(foreach(i = 1:3, .combine = c) %dopar% i, 1:3)
})
