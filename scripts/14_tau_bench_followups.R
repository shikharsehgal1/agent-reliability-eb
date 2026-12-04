# tau-bench applications of the three follow-ups (scripts 12 and 13 give the simulations).
#
# (A) Calls on the full data with the likelihood-ratio box-robust rule and with the
#     margin rule (Pr(theta <= 0.85 | X) <= q), next to the sharp rules.
# (B) Held-out check of margin calls: fit on half of each task's runs, call with the
#     margin rule, and compare the held-out success of the called tasks with 0.85 and
#     with the predicted Pr(all held-out runs succeed), as in 07_tau_bench_estimation.R.
# (C) Sensitivity to correlated runs. rho is not identified from the counts (see
#     12_lr_dependence_sim.R), so we refit with the beta-binomial kernel for a range of
#     assumed rho and report how the estimate and lfdr of an all-success task, and the
#     number of calls, change.
source("R/load.R")
dir <- "data/raw/tau_bench"
files <- list.files(dir, pattern = "json$", full.names = TRUE)
if (!length(files)) stop("No tau-bench files; run scripts/fetch_tau_bench.sh first.")
grid <- make_grid(M = 401, taus = c(0.8, 0.85, 0.9, 0.95))
q <- main_q; tau <- 0.9; tau_m <- 0.85
rhos <- c(0, 0.05, 0.1, 0.2, 0.3)
read_runs <- function(f) {
  d <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  runs <- data.frame(task = vapply(d, function(r) r$task_id, 0), trial = vapply(d, function(r) r$trial, 0),
                     reward = vapply(d, function(r) r$reward, 0))
  unclass(xtabs(reward ~ task + trial, runs))
}
ratio_se <- function(a, n, cluster) {
  A <- tapply(a, cluster, sum); N <- tapply(n, cluster, sum); r <- sum(A) / sum(N); T <- length(A)
  c(r, if (T > 1) sqrt(T / (T - 1) * sum((A - r * N)^2)) / sum(N) else NA_real_)
}
callA <- list(); callB <- list(); sens <- list()
for (f in files) {
  name <- sub("\\.json$", "", basename(f)); Y <- read_runs(f); J <- nrow(Y); k <- ncol(Y)
  x <- rowSums(Y); kk <- rep(k, J)
  # ---- (A) full-data calls ----------------------------------------------------------
  fit <- fit_npmle(x, kk, grid = grid); bb <- fit_betabinom(x, kk)
  lr <- lr_set(x, kk, alpha = 0.025)
  U_all <- lr_bounds(k, k, lr, grid, tau, which = "upper")$upper
  U_all_m <- lr_bounds(k, k, lr, grid, tau_m, which = "upper")$upper
  for (th in c(tau, tau_m)) {
    rules <- list(npmle = lfdr_npmle(fit, x, kk, th) <= q, betabinom = lfdr_betabinom(bb, x, kk, th) <= q,
                  binom_test_BH = reject_bh(pval_exact_binom(x, kk, th), q),
                  robust_cp_s0.25 = reject_robust(x, kk, q, th, grid, box_share = 0.25),
                  robust_lr_s0.25 = reject_robust(x, kk, q, th, grid, box_share = 0.25, box = "lr"))
    callA[[length(callA) + 1]] <- data.frame(data = name, J = J, k = k, threshold = th, rule = names(rules),
                                             calls = vapply(rules, sum, 0),
                                             lr_upper_all_success = if (th == tau) U_all else U_all_m, row.names = NULL)
  }
  # ---- (B) held-out check of margin calls -----------------------------------------
  m <- k / 2
  for (s in combn(k, m, simplify = FALSE)) {
    xf <- rowSums(Y[, s, drop = FALSE]); xh <- rowSums(Y[, -s, drop = FALSE]); km <- rep(m, J)
    ff <- fit_npmle(xf, km, grid = grid); fb <- fit_betabinom(xf, km)
    rules <- list(npmle = lfdr_npmle(ff, xf, km, tau_m) <= q, betabinom = lfdr_betabinom(fb, xf, km, tau_m) <= q,
                  robust_lr_s0.25 = reject_robust(xf, km, q, tau_m, grid, box_share = 0.25, box = "lr"))
    pred <- list(npmle = post_moment_npmle(ff, xf, km, m), betabinom = post_moment_betabinom(fb, xf, km, m),
                 robust_lr_s0.25 = rep(NA_real_, J))
    for (nm in names(rules)) {
      called <- which(rules[[nm]]); if (!length(called)) next
      callB[[length(callB) + 1]] <- data.frame(data = name, method = nm, split = paste(s, collapse = ""),
                                               task = called, pred_all = pred[[nm]][called],
                                               obs_all = as.numeric(xh[called] == m), xh = xh[called], m = m)
    }
  }
  # ---- (C) sensitivity to the assumed run correlation --------------------------------
  for (rho in rhos) {
    fr <- fit_npmle(x, kk, grid = grid, rho = rho)
    sens[[length(sens) + 1]] <- data.frame(
      data = name, k = k, rho = rho, loglik = fr$loglik, kkt_gap = fr$kkt_gap,
      post_mean_all_success = post_moment_npmle(fr, k, k), lfdr_all_success = lfdr_npmle(fr, k, k, tau),
      lfdr_margin_all_success = lfdr_npmle(fr, k, k, tau_m),
      calls_sharp = sum(lfdr_npmle(fr, x, kk, tau) <= q), calls_margin = sum(lfdr_npmle(fr, x, kk, tau_m) <= q),
      robust_lr_calls_sharp = sum(reject_robust(x, kk, q, tau, grid, box_share = 0.25, box = "lr", rho = rho)))
  }
  cat(name, "done\n")
}
A <- do.call(rbind, callA); Bc <- do.call(rbind, callB); C <- do.call(rbind, sens)
Btab <- do.call(rbind, lapply(split(Bc, list(Bc$data, Bc$method), drop = TRUE), function(g) {
  n_splits <- length(unique(g$split)); k <- 2 * g$m[1]
  obs <- ratio_se(g$obs_all, rep(1, nrow(g)), g$task); rate <- ratio_se(g$xh, g$m, g$task)
  data.frame(data = g$data[1], method = g$method[1], mean_called = nrow(g) / choose(k, k / 2),
             distinct_tasks = length(unique(g$task)), predicted_all_success = mean(g$pred_all),
             observed_all_success = obs[1], observed_all_success_se = obs[2],
             heldout_success_rate = rate[1], heldout_success_rate_se = rate[2])
}))
write.csv(A, "results/tables/tau_bench_followup_calls.csv", row.names = FALSE)
write.csv(Btab, "results/tables/tau_bench_margin_heldout.csv", row.names = FALSE)
write.csv(C, "results/tables/tau_bench_rho_sensitivity.csv", row.names = FALSE)
cat("\n== (A) calls on the full data\n"); print(A, digits = 3, row.names = FALSE)
cat("\n== (B) held-out check of margin calls (threshold 0.85)\n"); print(Btab, digits = 3, row.names = FALSE)
cat("\n== (C) sensitivity to assumed run correlation rho\n"); print(C, digits = 3, row.names = FALSE)
