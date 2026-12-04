# Two follow-ups that the earlier results left open.
#
# (1) A likelihood-ratio (Wilks) confidence set for the count distribution in place of
#     the Bonferroni Clopper-Pearson box (R/bounds.R: lr_set, lr_bounds). Its coverage is
#     only asymptotic, so we check (a) coverage of the lfdr interval at every count, as in
#     10_coverage_margin.R, and (b) FDR and power of the box-robust rule built on it.
# (2) A model for correlated runs. Runs of a task are exchangeable with intra-task
#     correlation rho, so X | theta is beta-binomial with mean k theta. rho is NOT
#     identified from the counts: a beta-binomial mixture over theta ~ G is a binomial
#     mixture over G' = law of the per-task run probability, so the counts fit rho = 0 at
#     least as well as any rho > 0. Like an empirical null (Week 5) it must therefore come
#     from outside the counts. We ask what an assumed rho buys: fit the NPMLE and the
#     robust rule with the beta-binomial kernel at the true rho or a wrong one.
# Seeds 100000 * id + rep, ids 5001...
source("R/load.R")
nrep <- as.integer(Sys.getenv("NREP", "200"))
nrep_cov <- as.integer(Sys.getenv("NREP_COV", "100"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
grid <- make_grid(); q <- 0.1; taus <- c(0.8, 0.9); J <- 200
run <- function(n, f) {
  res <- parallel::mclapply(seq_len(n), function(i)
    tryCatch({ r <- f(i); message("cell ", i, " done"); r }, error = function(e) { message("cell ", i, ": ", conditionMessage(e)); NULL }),
    mc.cores = cores, mc.preschedule = FALSE)
  if (any(vapply(res, is.null, logical(1)))) message("FAILED cells: ", paste(which(vapply(res, is.null, logical(1))), collapse = ", "))
  do.call(rbind, res)
}
summarise_reps <- function(reps, sc)
  do.call(rbind, lapply(split(reps, list(reps$rule, reps$tau), drop = TRUE), function(g)
    data.frame(sc, rule = g$rule[1], tau = g$tau[1], q = q,
               FDR = mean(g$FDP), FDR_mcse = sd(g$FDP) / sqrt(nrow(g)),
               power = mean(g$power, na.rm = TRUE),
               power_mcse = sd(g$power, na.rm = TRUE) / sqrt(sum(!is.na(g$power))),
               mean_R = mean(g$R), nrep = nrow(g), row.names = NULL)))

# ---- (1a) coverage of the LR interval at every count -----------------------------------
t0 <- Sys.time()
if (file.exists("results/tables/lr_interval_coverage.csv") && Sys.getenv("RERUN") != "1") {
  message("(1a) using cached results/tables/lr_interval_coverage.csv; set RERUN=1 to recompute")
} else {
cov_design <- expand.grid(G = names(G_library), k = c(5, 10), stringsAsFactors = FALSE)
cov_design$id <- 4000 + seq_len(nrow(cov_design))       # same replicates as 10_coverage_margin.R
cov <- run(nrow(cov_design), function(i) {
  sc <- cov_design[i, ]; G <- G_library[[sc$G]]; k0 <- sc$k
  do.call(rbind, lapply(seq_len(nrep_cov), function(r) {
    set.seed(scenario_seed(sc$id, r))
    d <- simulate_dataset(200, as.character(k0), G)
    lr <- lr_set(d$x, d$k, 0.05)
    do.call(rbind, lapply(0:k0, function(x0) {
      b <- lr_bounds(x0, k0, lr, grid, main_tau); truth <- oracle_lfdr(x0, k0, G, main_tau)
      data.frame(G = sc$G, k = k0, x0 = x0, rep = r, covered = b$lower - 1e-6 <= truth && truth <= b$upper + 1e-6,
                 width = b$upper - b$lower, converged = all(b$converged))
    }))
  }))
})
covs <- do.call(rbind, lapply(split(cov, list(cov$G, cov$k, cov$x0), drop = TRUE), function(g)
  data.frame(G = g$G[1], k = g$k[1], x0 = g$x0[1], interval = "B_lr", coverage = mean(g$covered, na.rm = TRUE),
             n = sum(!is.na(g$covered)), not_converged = sum(!g$converged), mean_width = mean(g$width, na.rm = TRUE))))
write.csv(covs, "results/tables/lr_interval_coverage.csv", row.names = FALSE)
cat(sprintf("(1a) LR coverage: %d cells x %d reps in %.1f min\n", nrow(cov_design), nrep_cov,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
print(aggregate(cbind(coverage, mean_width) ~ k, covs, function(v) c(min = min(v), mean = mean(v))), digits = 3)
}

# ---- (1b) + (2) operating characteristics -----------------------------------------------
design <- rbind(
  expand.grid(G = c("beta_single", "separated_hi", "overlap_hi", "near_tau"), k = c("10", "30"),
              rho = 0, stringsAsFactors = FALSE),
  expand.grid(G = c("beta_single", "separated_hi", "overlap_hi", "near_tau"), k = c("10", "30"),
              rho = c(0.1, 0.3), stringsAsFactors = FALSE))
design$id <- 5000 + seq_len(nrow(design))
t0 <- Sys.time()
oc <- run(nrow(design), function(i) {
  sc <- design[i, ]; G <- G_library[[sc$G]]; rho <- sc$rho
  wrong <- if (rho == 0.3) 0.1 else 0.3
  reps <- do.call(rbind, lapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(sc$id, r))
    d <- simulate_dataset(J, sc$k, G, dependence = if (rho > 0) "within_corr" else "none", rho = max(rho, 0.01))
    fit0 <- fit_npmle(d$x, d$k, grid = grid)
    fits <- if (rho > 0) list(true = fit_npmle(d$x, d$k, grid = grid, rho = rho),
                              wrong = fit_npmle(d$x, d$k, grid = grid, rho = wrong)) else list()
    do.call(rbind, lapply(taus, function(tau) {
      rules <- list("oracle_binom" = oracle_lfdr(d$x, d$k, G, tau) <= q,
                    "npmle" = lfdr_npmle(fit0, d$x, d$k, tau) <= q,
                    "robust_cp_s0.25" = reject_robust(d$x, d$k, q, tau, grid, box_share = 0.25),
                    "robust_lr_s0.25" = reject_robust(d$x, d$k, q, tau, grid, box_share = 0.25, box = "lr"),
                    "robust_lr_s0.5" = reject_robust(d$x, d$k, q, tau, grid, box_share = 0.5, box = "lr"))
      if (rho > 0) rules <- c(rules, list(
        "oracle_rho" = oracle_lfdr_rho(d$x, d$k, G, tau, rho) <= q,
        "npmle_rho_true" = lfdr_npmle(fits$true, d$x, d$k, tau) <= q,
        "npmle_rho_wrong" = lfdr_npmle(fits$wrong, d$x, d$k, tau) <= q,
        "robust_lr_s0.25_rho_true" = reject_robust(d$x, d$k, q, tau, grid, box_share = 0.25, box = "lr", rho = rho)))
      data.frame(rule = names(rules), tau = tau, rep = r,
                 do.call(rbind, lapply(rules, decision_metrics, theta = d$theta, tau = tau)))
    }))
  }))
  summarise_reps(reps, sc[c("id", "G", "k", "rho")])
})
write.csv(oc, "results/tables/lr_dependence_sim.csv", row.names = FALSE)
cat(sprintf("(1b, 2) operating characteristics: %d cells x %d reps in %.1f min\n", nrow(design), nrep,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
s <- do.call(rbind, lapply(split(oc, list(oc$rule, oc$rho, oc$k), drop = TRUE), function(g)
  data.frame(rule = g$rule[1], rho = g$rho[1], k = g$k[1], max_FDR = max(g$FDR),
             cells_sig_above_q = sum(g$FDR - 2 * g$FDR_mcse > q), mean_power = mean(g$power, na.rm = TRUE))))
print(s[order(s$rho, s$k, s$rule), ], digits = 3, row.names = FALSE)
