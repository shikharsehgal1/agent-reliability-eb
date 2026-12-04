# Operating characteristics of a margin rule. Section 4.3 of the report shows that
# Pr(theta <= tau - delta | X) is far better identified than Pr(theta <= tau | X). The
# margin rule calls task i reliable when Pr(theta_i <= 0.85 | X_i) <= q, i.e. it is the
# lfdr rule with threshold 0.85, and its error is a call on a task with theta <= 0.85
# (a "serious" false call). We report that error rate, the sharp error rate (calls with
# theta <= 0.9) and power to find tasks with theta > 0.9, next to the sharp rule at 0.9,
# on the same 105-cell primary design and seeds as 02_simulation.R.
source("R/load.R")
nrep <- as.integer(Sys.getenv("NREP", "200"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
q <- 0.1; tau <- 0.9; tau_m <- 0.85
grid <- make_grid(taus = c(0.8, 0.85, 0.9, 0.95))
design <- primary_design()

one_cell <- function(i) {
  sc <- design[i, ]; G <- G_library[[sc$G]]
  reps <- do.call(rbind, lapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(sc$id, r))
    d <- simulate_dataset(sc$J, sc$k, G)
    fit <- fit_npmle(d$x, d$k, grid = grid); bb <- fit_betabinom(d$x, d$k)
    rules <- list(
      "sharp:oracle" = oracle_lfdr(d$x, d$k, G, tau) <= q,
      "sharp:npmle" = lfdr_npmle(fit, d$x, d$k, tau) <= q,
      "margin:oracle" = oracle_lfdr(d$x, d$k, G, tau_m) <= q,
      "margin:npmle" = lfdr_npmle(fit, d$x, d$k, tau_m) <= q,
      "margin:betabinom" = lfdr_betabinom(bb, d$x, d$k, tau_m) <= q,
      "margin:binom_test_BH" = reject_bh(pval_exact_binom(d$x, d$k, tau_m), q),
      "margin:robust_cp_s0.25" = reject_robust(d$x, d$k, q, tau_m, grid, box_share = 0.25),
      "margin:robust_lr_s0.25" = reject_robust(d$x, d$k, q, tau_m, grid, box_share = 0.25, box = "lr"))
    do.call(rbind, lapply(names(rules), function(nm) {
      m <- decision_metrics(rules[[nm]], d$theta, tau_m); s <- decision_metrics(rules[[nm]], d$theta, tau)
      data.frame(rule = nm, rep = r, R = s[["R"]], FDP_margin = m[["FDP"]], FDP_sharp = s[["FDP"]], power = s[["power"]])
    }))
  }))
  do.call(rbind, lapply(split(reps, reps$rule), function(g)
    data.frame(sc[c("id", "G", "k", "J")], rule = g$rule[1], q = q,
               FDR_margin = mean(g$FDP_margin), FDR_margin_mcse = sd(g$FDP_margin) / sqrt(nrow(g)),
               FDR_sharp = mean(g$FDP_sharp), FDR_sharp_mcse = sd(g$FDP_sharp) / sqrt(nrow(g)),
               power = mean(g$power, na.rm = TRUE), mean_R = mean(g$R), nrep = nrow(g), row.names = NULL)))
}
t0 <- Sys.time()
res <- parallel::mclapply(seq_len(nrow(design)), function(i)
  tryCatch({ r <- one_cell(i); message("cell ", i, " done"); r }, error = function(e) { message("cell ", i, ": ", conditionMessage(e)); NULL }),
  mc.cores = cores, mc.preschedule = FALSE)
out <- do.call(rbind, res)
write.csv(out, "results/tables/margin_rule_sim.csv", row.names = FALSE)
cat(sprintf("Margin-rule simulation: %d of %d cells x %d reps in %.1f min\n",
            sum(!vapply(res, is.null, logical(1))), nrow(design), nrep,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
s <- do.call(rbind, lapply(split(out, out$rule), function(g)
  data.frame(rule = g$rule[1], max_FDR_margin = max(g$FDR_margin),
             cells_margin_sig_above_q = sum(g$FDR_margin - 2 * g$FDR_margin_mcse > q),
             max_FDR_sharp = max(g$FDR_sharp), mean_power = mean(g$power, na.rm = TRUE),
             cells_with_calls = sum(g$mean_R > 0.5))))
print(s, digits = 3, row.names = FALSE)
