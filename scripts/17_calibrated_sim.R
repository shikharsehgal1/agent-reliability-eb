# Data-calibrated simulation: are the stylised G shapes of the main design realistic, and
# how much do the conclusions depend on which G-consistent-with-the-data is true?
#
# For each of the 16 public datasets (R/tau_data.R) we take three "true" G that all fit
# that dataset's counts: the fitted Beta (Beta-binomial EB), the NPMLE, and the NPMLE
# with ASH's lambda0 = 10 null penalty at tau = 0.9 (Week 4). Atoms of the discrete fits
# are represented as narrow Beta components (concentration 2000) so that the exact
# oracle formulas of R/mixing.R apply. We simulate datasets with the same J and k as the
# real one and record (i) MSE of the raw rate, Beta-binomial and NPMLE posterior means
# relative to the oracle posterior mean, and (ii) FDR / power of the sharp (0.9) and
# margin (0.85) lfdr rules and of the exact test + BH. NREP replicates (default 200),
# seeds 100000 * id + rep with ids 7001...
source("R/load.R")
nrep <- as.integer(Sys.getenv("NREP", "200"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
grid <- make_grid(M = 401, taus = c(0.8, 0.85, 0.9, 0.95))
q <- main_q; tau <- 0.9; tau_m <- 0.85
ds <- tau_datasets()
if (!nrow(ds)) stop("No tau-bench files; run scripts/fetch_tau_bench.sh first.")

atoms_to_G <- function(fit, label, conc = 2000) {
  keep <- fit$w > 1e-6
  u <- pmin(pmax(fit$grid[keep], 0.002), 0.998)
  beta_mix(fit$w[keep], conc * u, conc * (1 - u), label)
}
loglik_G <- function(x, k, G) sum(log(oracle_marginal(k, G)[x + 1]))

# Build the truths in the parent (no forking afterwards: see below).
truths <- list(); fit_rows <- list()
for (i in seq_len(nrow(ds))) {
  Y <- read_runs(ds$path[i]); x <- rowSums(Y); k <- ncol(Y); J <- nrow(Y)
  bb <- fit_betabinom(x, rep(k, J))
  np <- fit_npmle(x, rep(k, J), grid = grid)
  ash <- fit_npmle(x, rep(k, J), grid = grid, null_penalty = 9, penalty_tau = tau)
  Gs <- list(beta = beta_mix(1, bb$a, bb$b, "Beta fit"), npmle = atoms_to_G(np, "NPMLE"),
             ash = atoms_to_G(ash, "ASH-penalised NPMLE"))
  for (g in names(Gs)) {
    truths[[length(truths) + 1]] <- list(data = ds$name[i], G_name = g, G = Gs[[g]], J = J, k = k,
                                         id = 7000 + length(truths) + 1)
    fit_rows[[length(fit_rows) + 1]] <- data.frame(
      data = ds$name[i], G = g, J = J, k = k, loglik = loglik_G(x, k, Gs[[g]]),
      pr_reliable = prob_reliable(Gs[[g]], tau), lfdr_all_success = oracle_lfdr(k, k, Gs[[g]], tau),
      lfdr_margin_all_success = oracle_lfdr(k, k, Gs[[g]], tau_m))
  }
}
fits <- do.call(rbind, fit_rows)
write.csv(fits, "results/tables/calibrated_truths.csv", row.names = FALSE)

one_truth <- function(t) {
  G <- t$G; J <- t$J; kk <- rep(t$k, J)
  reps <- do.call(rbind, lapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(t$id, r))
    theta <- r_mix(J, G); x <- rbinom(J, kk, theta)
    fit <- fit_npmle(x, kk, grid = grid); bb <- fit_betabinom(x, kk)
    mse <- function(e) mean((e - theta)^2)
    or <- mse(oracle_post_moment(x, kk, G))
    m <- function(rej, err_tau) {
      null <- theta <= err_tau; R <- sum(rej)
      c(FDP = if (R) sum(rej & null) / R else 0, power = sum(rej & theta > tau) / max(1, sum(theta > tau)), R = R)
    }
    rules <- list("sharp:oracle" = m(oracle_lfdr(x, kk, G, tau) <= q, tau),
                  "sharp:npmle" = m(lfdr_npmle(fit, x, kk, tau) <= q, tau),
                  "sharp:betabinom" = m(lfdr_betabinom(bb, x, kk, tau) <= q, tau),
                  "sharp:binom_test_BH" = m(reject_bh(pval_exact_binom(x, kk, tau), q), tau),
                  "margin:oracle" = m(oracle_lfdr(x, kk, G, tau_m) <= q, tau_m),
                  "margin:npmle" = m(lfdr_npmle(fit, x, kk, tau_m) <= q, tau_m),
                  "margin:betabinom" = m(lfdr_betabinom(bb, x, kk, tau_m) <= q, tau_m))
    data.frame(rep = r, rule = c(names(rules), "est:raw", "est:betabinom", "est:npmle"),
               FDP = c(vapply(rules, `[`, 0, 1), NA, NA, NA),
               power = c(vapply(rules, `[`, 0, 2), NA, NA, NA),
               R = c(vapply(rules, `[`, 0, 3), mse(x / kk) / or,
                     mse(post_moment_betabinom(bb, x, kk)) / or, mse(post_moment_npmle(fit, x, kk)) / or))
  }))
  do.call(rbind, lapply(split(reps, reps$rule), function(g)
    data.frame(data = t$data, G = t$G_name, J = J, k = t$k, rule = g$rule[1],
               FDR = mean(g$FDP), FDR_mcse = sd(g$FDP) / sqrt(nrow(g)),
               power = mean(g$power), power_mcse = sd(g$power) / sqrt(nrow(g)),
               value = mean(g$R), value_mcse = sd(g$R) / sqrt(nrow(g)), nrep = nrow(g), row.names = NULL)))
}

# Socket workers: the parent has already used BLAS, and forking after that segfaults on macOS.
cl <- parallel::makeCluster(cores)
invisible(parallel::clusterEvalQ(cl, { source("R/load.R"); NULL }))
parallel::clusterExport(cl, c("one_truth", "grid", "q", "tau", "tau_m", "nrep"))
t0 <- Sys.time()
res <- parallel::parLapplyLB(cl, truths, function(t) tryCatch(one_truth(t), error = function(e) conditionMessage(e)))
parallel::stopCluster(cl)
failed <- !vapply(res, is.data.frame, logical(1))
if (any(failed)) message("FAILED: ", paste(unlist(res[failed]), collapse = "; "))
out <- do.call(rbind, res[!failed])
write.csv(out, "results/tables/calibrated_sim.csv", row.names = FALSE)
cat(sprintf("Calibrated simulation: %d of %d truths x %d reps in %.1f min\n", sum(!failed), length(truths), nrep,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
cat("\n== Do the three truths fit the real counts equally well? (log-likelihood)\n")
print(reshape(fits[, c("data", "G", "loglik")], idvar = "data", timevar = "G", direction = "wide"), digits = 5, row.names = FALSE)
cat("\n== Estimation: MSE relative to the oracle posterior mean (mean over datasets; max)\n")
e <- out[grepl("^est:", out$rule), ]
print(aggregate(value ~ rule + G, e, function(v) c(mean = mean(v), max = max(v))), digits = 3)
cat("\n== Testing: FDR (serious errors for margin rules) and power, by truth\n")
print(aggregate(cbind(FDR, power) ~ rule + G, out[!grepl("^est:", out$rule), ], function(v) c(mean = mean(v), max = max(v))), digits = 3)
s <- out[!grepl("^est:", out$rule), ]
cat("\nCells with FDR significantly above q, by rule:\n")
print(tapply(s$FDR - 2 * s$FDR_mcse > q, s$rule, sum))
