# Reproduce every table and figure, in order. From the project root:
#   Rscript scripts/install_deps.R   # once
#   sh scripts/fetch_tau_bench.sh    # once (optional; public data download)
#   Rscript scripts/run_all.R
# Set NREP / NCORES to change the Monte Carlo size or parallelism (see 02_simulation.R).
# BLAS is pinned to one thread: the scripts parallelise over processes, and multithreaded
# vecLib/OpenBLAS in every worker oversubscribes the CPU.
Sys.setenv(VECLIB_MAXIMUM_THREADS = "1", OMP_NUM_THREADS = "1", OPENBLAS_NUM_THREADS = "1")
has_data <- nrow(local({ source("R/tau_data.R", local = TRUE); tau_datasets() })) > 0
steps <- c("tests/run_tests.R", "scripts/01_examples.R", "scripts/02_simulation.R",
           "scripts/03_grid_sensitivity.R", "scripts/04_stability.R")
if (has_data) steps <- c(steps, "scripts/06_tau_bench.R", "scripts/07_tau_bench_estimation.R")
steps <- c(steps, "scripts/08_estimation_sim.R", "scripts/05_figures_tables.R")
if (has_data) steps <- c(steps, "scripts/20_tau_scan.R")
# Long follow-up studies (several hours on 9 cores; 11 alone took 12 h); opt in with FOLLOWUPS=1.
if (Sys.getenv("FOLLOWUPS") == "1")
  steps <- c(steps, "scripts/09_followups_sim.R", "scripts/10_coverage_margin.R", "scripts/11_ash_penalty_sim.R",
             "scripts/12_lr_dependence_sim.R", "scripts/13_margin_rule_sim.R",
             "scripts/15_adaptive_design_sim.R", "scripts/18_verify_headline.R",
             if (has_data) c("scripts/14_tau_bench_followups.R", "scripts/16_tau_bench_adaptive.R",
                             "scripts/17_calibrated_sim.R"))
for (s in steps) {
  cat("\n==========", s, "==========\n")
  t0 <- Sys.time()
  status <- system2("Rscript", s)
  cat(sprintf("---------- %s finished in %.1f min (exit %d)\n", s,
              as.numeric(Sys.time() - t0, units = "mins"), status))
  if (status != 0) stop("Step failed: ", s)
}
