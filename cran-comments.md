## Test environments

* macOS (aarch64, Apple M4 Pro), R 4.4.1: `R CMD check --as-cran` with
  `_R_CHECK_CRAN_INCOMING_REMOTE_=true`, including the PDF manual
* GitHub Actions (`R-CMD-check`, r-lib/actions `check-r-package`):
  macOS (R release), Windows (R release), Ubuntu (R devel, release, oldrel-1)

## R CMD check results

0 errors | 0 warnings | 1 note

* checking CRAN incoming feasibility: this is a new submission.

## Notes for the reviewer

* This is the first submission of doMizu, a parallel backend for the
  `%dopar%` function of 'foreach' that runs loops on a worker pool from the
  'mizu' package. 'mizu' and 'mori' (suggested) are both on CRAN.
* There are no published references describing the methods in this package.
* Examples and tests start at most two worker processes, and stop them when
  they finish. Tests that need 'mori' are skipped when it is not installed.
* The benchmarks vignette does not run any benchmark when it is built. It
  reads precomputed results from CSV files in `vignettes/benchmarks/`; the
  script that produced them (`bench/benchmarks.R`) is not part of the package.
