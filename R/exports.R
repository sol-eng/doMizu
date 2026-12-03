# Building the environment of exported variables for the workers:
# doParallel's logic, plus globals discovery and byte-compilation.

build_exports <- function(obj, expr, envir, opts = NULL) {
  exportenv <- tryCatch(
    {
      args <- eval(quote(list(...)), envir)
      environment(do.call(make_dots_env, args))
    },
    error = function(e) new.env(parent = emptyenv())
  )
  noexport <- union(obj$noexport, obj$argnames)
  foreach::getexports(expr, exportenv, envir, bad = noexport)
  # getexports() rebinds every function it finds to exportenv; undo that for
  # functions that don't need it (see rebind_export())
  for (nm in ls(exportenv, all.names = TRUE)) {
    v <- get(nm, envir = exportenv, inherits = FALSE)
    orig <- get0(nm, envir = envir, inherits = FALSE)
    if (
      is.function(v) &&
        identical(environment(v), exportenv) &&
        is.function(orig) &&
        can_live_in_globalenv(orig)
    ) {
      environment(orig) <- globalenv()
      assign(nm, orig, envir = exportenv)
    }
  }
  add_globals(expr, envir, exportenv, bad = noexport)
  if (isTRUE(obj$verbose)) {
    vars <- ls(exportenv)
    if (length(vars) > 0) {
      cat(
        "automatically exporting the following variables",
        "from the local environment:\n"
      )
      cat(" ", paste(vars, collapse = ", "), "\n")
    } else {
      cat("no variables are automatically exported\n")
    }
  }
  for (sym in obj$export) {
    if (!exists(sym, envir, inherits = TRUE)) {
      stop(sprintf("Unable to find variable `%s`.", sym), call. = FALSE)
    }
    val <- get(sym, envir = envir, inherits = TRUE)
    if (
      is.function(val) &&
        !is.primitive(val) &&
        (identical(environment(val), globalenv()) ||
          identical(environment(val), envir))
    ) {
      val <- rebind_export(val, exportenv)
    }
    assign(sym, val, pos = exportenv, inherits = FALSE)
  }
  # Re-parent so that, on the worker, lookups fall through to its globalenv
  # (and attached packages) rather than the empty env.
  parent.env(exportenv) <- globalenv()
  compile_exports(exportenv)
  prepare_shared(exportenv, opts)
  exportenv
}

make_dots_env <- function(...) {
  list(...)
  function() NULL
}

# Ship exported closures as bytecode. This matters a lot: `environment<-`
# discards a closure's bytecode, and R's JIT on the workers declines to
# recompile freshly deserialized closures from non-toplevel environments after
# the first run, so without this exported functions run in the AST
# interpreter (~7x slower for loop-heavy code). Compile after any rebinding.
compile_exports <- function(exportenv) {
  for (nm in ls(exportenv, all.names = TRUE)) {
    v <- get(nm, envir = exportenv, inherits = FALSE)
    if (is.function(v) && !is.primitive(v)) {
      v <- tryCatch(compiler::cmpfun(v), error = function(e) v)
      assign(nm, v, envir = exportenv)
    }
  }
  invisible(exportenv)
}

# Is `env` a "user" environment whose bindings must be shipped to workers?
# (globalenv or a function frame, not a namespace, imports env, base, or
# attached package)
is_user_env <- function(env) {
  if (identical(env, globalenv())) {
    return(TRUE)
  }
  if (
    identical(env, emptyenv()) ||
      identical(env, baseenv()) ||
      isNamespace(env) ||
      !is.null(attr(env, "name"))
  ) {
    return(FALSE)
  }
  for (i in seq_along(search())[-1]) {
    if (identical(env, as.environment(i))) {
      return(FALSE)
    }
  }
  TRUE
}

find_env <- function(name, env) {
  while (!identical(env, emptyenv())) {
    if (exists(name, envir = env, inherits = FALSE)) {
      return(env)
    }
    env <- parent.env(env)
  }
  NULL
}

# Free variables of `code` (a function or an expression) that resolve, from
# `env`, to a user environment
user_globals <- function(code, env, bad = character(0)) {
  fn <- if (is.function(code)) {
    code
  } else {
    eval(call("function", as.pairlist(alist()), code))
  }
  names <- suppressWarnings(codetools::findGlobals(fn, merge = TRUE))
  names <- setdiff(names, c(bad, "..."))
  Filter(
    function(nm) {
      where <- find_env(nm, env)
      !is.null(where) && is_user_env(where)
    },
    names
  )
}

# Can `f` run with globalenv() as its environment without changing what it
# sees? True when every free variable resolves, from its own environment, to
# the same non-user environment (base, an attached package) as from
# globalenv(), or to nothing from both.
can_live_in_globalenv <- function(f) {
  if (!is.function(f) || is.primitive(f)) {
    return(FALSE)
  }
  fenv <- environment(f)
  names <- suppressWarnings(codetools::findGlobals(f, merge = TRUE))
  for (nm in setdiff(names, "...")) {
    where <- find_env(nm, fenv)
    if (!is.null(where) && is_user_env(where)) {
      return(FALSE)
    }
    if (!identical(where, find_env(nm, globalenv()))) {
      return(FALSE)
    }
  }
  TRUE
}

# The environment an exported function gets on the workers. Functions that
# only use base and package functions get globalenv(): an extra environment
# in front of globalenv() bypasses R's global variable cache, so every
# base-function lookup in a hot loop pays for it (~18% for
# `for (k in seq_len(n)) s <- s + sqrt(k)`). Others are rebound to the
# export env, where their user globals are.
rebind_export <- function(f, exportenv) {
  environment(f) <- if (can_live_in_globalenv(f)) globalenv() else exportenv
  f
}

# foreach::getexports() only looks in the calling frame. Like doFuture, also
# pick up free variables that resolve to globalenv (or intermediate user
# frames), and recurse into global functions so their own globals come too.
# Global functions that need other user globals are rebound to the export
# env (and followed); others keep globalenv() (see rebind_export()).
add_globals <- function(expr, envir, exportenv, bad) {
  todo <- list(list(code = expr, env = envir))
  seen <- character(0)
  while (length(todo)) {
    item <- todo[[1]]
    todo <- todo[-1]
    for (nm in setdiff(user_globals(item$code, item$env, bad), seen)) {
      seen <- c(seen, nm)
      if (exists(nm, envir = exportenv, inherits = FALSE)) {
        next
      }
      where <- find_env(nm, item$env)
      val <- get(nm, envir = where, inherits = FALSE)
      if (
        is.function(val) &&
          !is.primitive(val) &&
          identical(environment(val), globalenv())
      ) {
        val <- rebind_export(val, exportenv)
        if (identical(environment(val), exportenv)) {
          todo[[length(todo) + 1L]] <- list(code = val, env = globalenv())
        }
      }
      assign(nm, val, envir = exportenv)
    }
  }
  invisible(exportenv)
}
