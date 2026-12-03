# Follow-up simulation promised in the progress report, plus two lecture methods.
#
#  * Dependence at k = 30, where the box-robust rule can make calls: does any rule keep
#    FDR <= q when runs within a task are correlated (rho = 0.3) or tasks come in
#    clusters of 10 sharing theta?
#  * The split of q between the confidence box and the lfdr threshold (box_share).
#  * A DKW (Kolmogorov-Smirnov) band instead of the Clopper-Pearson box.
#  * ASH-style conservative NPMLE: Dirichlet penalty lambda0 = 10 on the null mass
#    G([0, tau]) (Stephens 2017; Week 4).
#  * Support-line procedure on exact p-values (Soloff, Xiang and Fithian 2024; Week 7).
#
# J = 200, k in {10, 30}, four G shapes, three dependence settings, tau in {0.8, 0.9},
# q = 0.1, NREP replicates (default 100). Seeds 100000 * id + rep with ids 3001...
source("R/load.R")
nrep <- as.integer(Sys.getenv("NREP", "100"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
out_file <- "results/tables/followups_sim.csv"
q <- 0.1; taus <- c(0.8, 0.9); J <- 200
grid <- make_grid()
design <- expand.grid(G = c("beta_single", "separated_hi", "overlap_hi", "near_tau"),
                      k = c("10", "30"), dependence = c("none", "within_corr", "clustered"),
                      stringsAsFactors = FALSE)
design$id <- 3000 + seq_len(nrow(design))

one_rep <- function(sc, r) {
  set.seed(scenario_seed(sc$id, r))
  G <- G_library[[sc$G]]
  d <- simulate_dataset(J, sc$k, G, dependence = sc$dependence)
  x <- d$x; k <- d$k
  fit <- fit_npmle(x, k, grid = grid)
  fit_bb <- fit_betabinom(x, k)
  rows <- list()
  for (tau in taus) {
    fit_ash <- fit_npmle(x, k, grid = grid, null_penalty = 9, penalty_tau = tau)
    p <- pval_exact_binom(x, k, tau)
    rules <- list(
      "oracle:threshold" = oracle_lfdr(x, k, G, tau) <= q,
      "npmle:threshold" = lfdr_npmle(fit, x, k, tau) <= q,
      "npmle:stepup" = reject_lfdr_stepup(lfdr_npmle(fit, x, k, tau), q),
      "npmle_ash:threshold" = lfdr_npmle(fit_ash, x, k, tau) <= q,
      "betabinom:threshold" = lfdr_betabinom(fit_bb, x, k, tau) <= q,
      "binom_test:BH" = reject_bh(p, q),
      "binom_test:BY" = reject_by(p, q),
      "binom_test:SL" = reject_support_line(p, q),
      "robust_cp_s0.25" = reject_robust(x, k, q, tau, grid, box_share = 0.25),
      "robust_cp_s0.5" = reject_robust(x, k, q, tau, grid, box_share = 0.5),
      "robust_cp_s0.75" = reject_robust(x, k, q, tau, grid, box_share = 0.75),
      "robust_dkw_s0.5" = reject_robust(x, k, q, tau, grid, box_share = 0.5, box = "dkw"))
    for (nm in names(rules))
      rows[[length(rows) + 1]] <- c(tau = tau, decision_metrics(rules[[nm]], d$theta, tau))
    rule_names <- names(rules)
  }
  data.frame(rule = rep(rule_names, length(taus)), do.call(rbind, rows), rep = r)
}

one_cell <- function(i) {
  sc <- design[i, ]
  reps <- do.call(rbind, lapply(seq_len(nrep), function(r) one_rep(sc, r)))
  do.call(rbind, lapply(split(reps, list(reps$rule, reps$tau), drop = TRUE), function(g) {
    data.frame(sc[c("id", "G", "k", "dependence")], rule = g$rule[1], tau = g$tau[1], q = q,
               FDR = mean(g$FDP), FDR_mcse = sd(g$FDP) / sqrt(nrow(g)),
               power = mean(g$power, na.rm = TRUE),
               power_mcse = sd(g$power, na.rm = TRUE) / sqrt(sum(!is.na(g$power))),
               mean_R = mean(g$R), P_any_false = mean(g$any_false),
               serious_V_per_rep = mean(g$V - g$near_false),
               nrep = nrow(g), row.names = NULL)
  }))
}

t0 <- Sys.time()
res <- parallel::mclapply(seq_len(nrow(design)), function(i)
  tryCatch(one_cell(i), error = function(e) { message("cell ", i, ": ", conditionMessage(e)); NULL }),
  mc.cores = cores)
failed <- vapply(res, is.null, logical(1))
if (any(failed)) message("FAILED cells: ", paste(which(failed), collapse = ", "))
out <- do.call(rbind, res)
write.csv(out, out_file, row.names = FALSE)
cat(sprintf("Follow-up simulation: %d of %d cells x %d reps in %.1f min -> %s\n",
            sum(!failed), nrow(design), nrep, as.numeric(difftime(Sys.time(), t0, units = "mins")), out_file))
