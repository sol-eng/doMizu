# template is ignored when errors are caught

    Code
      x <- foreach(i = 1:3, .combine = c, .errorhandling = "remove", .options.mizu = list(
        template = integer(1))) %dopar% i
    Condition
      Warning:
      `.options.mizu$template` needs `.errorhandling = "stop"`; ignored.

