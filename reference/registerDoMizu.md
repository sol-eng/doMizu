# Register the mizu backend for foreach

Makes `%dopar%` run loops on a mizu worker pool.

## Usage

``` r
registerDoMizu(pool = mizu::mizu_default_pool())
```

## Arguments

- pool:

  A mizu pool, created with
  [`mizu::mizu_pool()`](https://shikokuchuo.net/mizu/reference/mizu_pool.html).
  Defaults to mizu's default pool.

## Value

`pool`, invisibly.

## See also

[`%domizu%`](https://sol-eng.github.io/doMizu/reference/grapes-domizu-grapes.md)
to run a single loop on mizu without registering it, and
[doMizu-package](https://sol-eng.github.io/doMizu/reference/doMizu-package.md)
for the options available via `.options.mizu`.

## Examples

``` r
library(foreach)
p <- mizu::mizu_pool(n_workers = 2L)
registerDoMizu(p)
foreach(i = 1:4, .combine = c) %dopar% sqrt(i)
#> [1] 1.000000 1.414214 1.732051 2.000000

# reproducible random numbers, whatever the number of workers
foreach(i = 1:4, .combine = c, .options.mizu = list(seed = 42)) %dopar%
  rnorm(1)
#> [1]  1.119328457 -0.208480914  0.001100034  0.226260465

foreach::registerDoSEQ()
mizu::mizu_pool_stop(p)
```
