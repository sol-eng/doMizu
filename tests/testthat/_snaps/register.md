# registerDoMizu() rejects non-pools

    Code
      registerDoMizu(1)
    Condition
      Error:
      ! `pool` must be a mizu pool (see mizu::mizu_pool()).

# non-list .options.mizu is ignored with a warning

    Code
      x <- foreach(i = 1:3, .combine = c, .options.mizu = 1) %dopar% i
    Condition
      Warning:
      Ignoring `.options.mizu`: it must be a list.

