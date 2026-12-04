# Testing analysis of public repeated-run agent data: tau-bench (Yao et al., 2024) and
# tau^2-bench (Barres et al., 2025), both MIT license, at pinned commits (see
# scripts/fetch_tau_bench.sh and R/tau_data.R).
#
# Each record has task_id, trial, and reward in {0, 1}. Trials are separate episodes
# (run.py loops over trials, each a pass over all tasks). Whether trials are
# conditionally independent given the task is an ASSUMPTION: the sampling settings
# used for these files are not recorded. We check one symptom (trial-batch effects).
# The tasks are a fixed benchmark, not a random sample from a population; the
# exchangeable model theta_i ~ G is a working assumption.
source("R/load.R")
ds <- tau_datasets()
if (!nrow(ds)) stop("No tau-bench files; run scripts/fetch_tau_bench.sh first.")
grid <- make_grid(M = 401)
q <- main_q

rows <- list(); batch <- list(); bounds <- list(); counts <- list()
for (i in seq_len(nrow(ds))) {
  Y <- read_runs(ds$path[i]); name <- ds$name[i]
  x <- rowSums(Y); k <- rep(ncol(Y), nrow(Y))
  counts[[name]] <- data.frame(data = name, x = 0:max(k), n_tasks = tabulate(x + 1, max(k) + 1))

  # Trial-batch check: is the success rate the same in every trial pass?
  tab <- cbind("0" = colSums(1 - Y), "1" = colSums(Y))
  ct <- suppressWarnings(chisq.test(tab))
  batch[[name]] <- data.frame(data = name, trials = nrow(tab),
                              min_trial_rate = min(prop.table(tab, 1)[, "1"]),
                              max_trial_rate = max(prop.table(tab, 1)[, "1"]),
                              chisq_p = ct$p.value)

  fit_np <- fit_npmle(x, k, grid = grid)
  fit_bb <- fit_betabinom(x, k)
  for (tau in c(0.8, 0.9)) {
    lf_np <- lfdr_npmle(fit_np, x, k, tau)
    lf_bb <- lfdr_betabinom(fit_bb, x, k, tau)
    lf_un <- lfdr_unpooled(x, k, tau)
    # ASH-style conservative NPMLE (lambda0 = 10 on the mass at or below tau; Week 4)
    fit_ash <- fit_npmle(x, k, grid = grid, null_penalty = 9, penalty_tau = tau)
    lf_ash <- lfdr_npmle(fit_ash, x, k, tau)
    p <- pval_exact_binom(x, k, tau)
    rows[[length(rows) + 1]] <- data.frame(
      data = name, J = length(x), k = paste(unique(k), collapse = "/"), tau = tau, q = q,
      all_success_tasks = sum(x == k),
      npmle_calls = sum(lf_np <= q), betabinom_calls = sum(lf_bb <= q),
      unpooled_calls = sum(lf_un <= q), BH_calls = sum(reject_bh(p, q)),
      SL_calls = sum(reject_support_line(p, q)), npmle_ash_calls = sum(lf_ash <= q),
      npmle_ash_lfdr_all_success = lfdr_npmle(fit_ash, k[1], k[1], tau),
      npmle_lfdr_all_success = lfdr_npmle(fit_np, k[1], k[1], tau),
      betabinom_lfdr_all_success = lfdr_betabinom(fit_bb, k[1], k[1], tau),
      unpooled_lfdr_all_success = lfdr_unpooled(k[1], k[1], tau),
      min_p_value = min(p),
      npmle_kkt_gap = fit_np$kkt_gap, bb_a = fit_bb$a, bb_b = fit_bb$b, bb_boundary = fit_bb$boundary)
    k0 <- k[1]
    fitted <- setNames(list(npmle_marginal(fit_np, k0)), k0)
    for (x0 in c(k0, k0 - 1)) {
      A <- lfdr_bounds(x0, k0, marginal_constraints(fitted), grid, tau)
      B <- lfdr_bounds(x0, k0, cp_box_constraints(x, k, 0.05), grid, tau)
      bounds[[length(bounds) + 1]] <- data.frame(
        data = name, tau = tau, x0 = x0, k0 = k0, n_tasks_with_x0 = sum(x == x0),
        npmle_plugin = lfdr_npmle(fit_np, x0, k0, tau),
        betabinom_plugin = lfdr_betabinom(fit_bb, x0, k0, tau),
        A_lower = A$lower, A_upper = A$upper, B_lower = B$lower, B_upper = B$upper,
        lp_status = max(c(A$status, B$status)))
    }
  }
}
out <- list(decisions = do.call(rbind, rows), batch = do.call(rbind, batch),
            bounds = do.call(rbind, bounds), counts = do.call(rbind, counts))
for (nm in names(out)) write.csv(out[[nm]], sprintf("results/tables/tau_bench_%s.csv", nm), row.names = FALSE)
for (nm in names(out)) { cat("\n==", nm, "\n"); print(out[[nm]], digits = 3, row.names = FALSE) }
