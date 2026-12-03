# .errorhandling = 'stop' reports the failing task

    Code
      err_loop("stop")
    Condition
      Error in `{
          if (i %% 3 == 0) {
            stop("boom at ", i)
          }
          i
        }`:
      ! task 3 failed - "boom at 3"

---

    Code
      foreach(i = 1:5) %dopar% if (i == 2) stop("bad") else i
    Condition
      Error in `if (i == 2) ...`:
      ! task 2 failed - "bad"

