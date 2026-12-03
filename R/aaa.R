# Prepare a function that is shipped to and run on the workers:
# * environment globalenv(), so it serializes without a reference to this
#   package's namespace (workers never need doMizu itself);
# * no srcrefs: when the package is installed with source references, a
#   srcref's srcfile environment holds lazy-load promises whose environment
#   reaches this package's internal state (e.g. the auto-share cache holding
#   the original, unshared data), which serialize() would then ship with
#   every loop;
# * byte-compiled once, here.
as_worker_fn <- function(f) {
  environment(f) <- globalenv()
  compiler::cmpfun(utils::removeSource(f))
}
