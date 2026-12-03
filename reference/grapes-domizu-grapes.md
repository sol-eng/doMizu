# Run one foreach loop on mizu

`%domizu%` evaluates a foreach loop on a mizu pool, whatever `%dopar%`
backend is registered.

## Usage

``` r
obj %domizu% ex
```

## Arguments

- obj:

  A foreach object, created by
  [`foreach::foreach()`](https://rdrr.io/pkg/foreach/man/foreach.html).

- ex:

  The loop body.

## Value

The result of the loop, as for `%dopar%`.

## Details

The pool is `getOption("doMizu.pool")` if set, otherwise mizu's default
pool (see
[`mizu::mizu_set_default_pool()`](https://shikokuchuo.net/mizu/reference/mizu_default_pool.html)).

## Examples

``` r
library(foreach)
p <- mizu::mizu_pool(n_workers = 2L)
old <- options(doMizu.pool = p)
foreach(i = 1:4, .combine = c) %domizu% (i * 2)
#> [1] 2 4 6 8
options(old)
mizu::mizu_pool_stop(p)
```
