# Benchmarks

`benchmarks.R` produces the results shown in
`vignette("benchmarks", package = "doMizu")`. Each run writes
`loops.csv`, `data.csv` and `session.csv` to
`vignettes/benchmarks/<label>/`, and the vignette shows every folder it finds
there, one platform each.

Run it from the package root:

``` sh
Rscript bench/benchmarks.R
```

It needs doMizu, doMC, mori, bench and ps, on macOS or Linux (doMC does not
work on Windows). A run takes 10 to 30 minutes and up to about 8 GB of memory.
Use a machine that is otherwise idle.

| Variable | Meaning | Default |
|---|---|---|
| `DOMIZU_BENCH_MACHINE` | Machine name, the platform label in the vignette | the CPU model |
| `DOMIZU_BENCH_LABEL` | Output folder name | OS and CPU, e.g. `macos-apple-m4-pro` |
| `DOMIZU_BENCH_SWEEP` | Worker counts for the scaling runs, e.g. `1,2,4,8,16,24,32` | powers of two up to the number of physical cores |
| `DOMIZU_BENCH_WORKERS` | Workers for the backend comparison and the big-data runs | 8, or the number of physical cores if smaller |

Keep `DOMIZU_BENCH_WORKERS` at 8 so that platforms compare directly; the
scaling sweep is what shows how far each backend goes.

## Many-core run on AWS

The instance type is **c7a.8xlarge**: 32 vCPUs, 64 GiB, AMD EPYC (Genoa).
c7a has no simultaneous multithreading, so its 32 vCPUs are 32 physical cores.
That matters for a scaling sweep: on Intel types such as c7i, 32 vCPUs are 16
cores with hyper-threading, and the speedup above 16 workers would show
hyper-threading rather than the backends. c7a.4xlarge (16 cores) also works.

1. Launch a c7a.8xlarge with Ubuntu 24.04 and a 30 GB gp3 disk, and log in.

2. Install R 4.4.1 with [rig](https://github.com/r-lib/rig). rig sets up
   Posit Package Manager, so packages install as Linux binaries:

   ``` sh
   sudo curl -L https://rig.r-pkg.org/deb/rig.gpg -o /etc/apt/trusted.gpg.d/rig.gpg
   sudo sh -c 'echo "deb http://rig.r-pkg.org/deb rig main" > /etc/apt/sources.list.d/rig.list'
   sudo apt update && sudo apt install -y r-rig git
   sudo rig add 4.4.1
   ```

3. Get doMizu and install it with the benchmark packages:

   ``` sh
   git clone https://github.com/sol-eng/doMizu.git
   cd doMizu
   Rscript -e 'install.packages("pak"); pak::pak(c("doMC", "mori", "bench", "ps", "local::."))'
   ```

4. Check that R sees 32 physical cores, then run the benchmarks:

   ``` sh
   Rscript -e 'parallel::detectCores(logical = FALSE)'
   DOMIZU_BENCH_MACHINE="AWS c7a.8xlarge" Rscript bench/benchmarks.R
   ```

   The first line it prints names the output folder, the worker counts of the
   sweep, and the worker count for the comparison.

5. Bring back the new `vignettes/benchmarks/<label>/` folder: commit it on a
   branch and open a pull request, or copy it off the machine with `scp`.
   Then stop or terminate the instance.
