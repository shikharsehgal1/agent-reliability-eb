# Task-level estimation on tau-bench (main real-data analysis of the final report).
#
# For each model x domain file: J tasks, each run k times (k = 4 for GPT-4o, 8 for
# Claude 3.5 Sonnet). We estimate every task's success probability theta_i and check
# the estimators against held-out trials, which needs no knowledge of the truth:
#
#   Split the k trials of every task into a fitting half (k/2 trials) and a held-out
#   half (m = k/2 trials). Fit each method on the fitting half only. With y_i the
#   held-out success fraction, E[(est_i - y_i)^2] = E[(est_i - theta_i)^2] +
#   E[theta_i (1 - theta_i)] / m, and y_i (1 - y_i) m / (m - 1) / m is unbiased for
#   the second term, so
#       mean_i[(est_i - y_i)^2 - y_i (1 - y_i) / (m - 1)]
#   estimates the mean squared error of est for theta (from k/2 trials). We average
#   over every way of choosing which trial passes are held out.
#
# The same split checks the reliability calls: a method that calls task i reliable
# (posterior Pr(theta_i <= 0.9) <= 0.1) predicts that all m held-out runs succeed
# with probability E[theta_i^m | fitting half]; we compare with what happened.
#
# Assumptions as in 06_tau_bench.R: trials conditionally independent given the task,
# tasks treated as exchangeable draws from G.
#
# Standard errors. The per-task held-out losses all depend on the same fitted G, so an
# SE that treats them as independent ignores the uncertainty in G-hat. We therefore also
# bootstrap TASKS (NBOOT resamples, default 500): each resample re-runs the whole
# held-out procedure, refitting every method (and so G) on the resampled tasks in every
# split. The bootstrap SE and percentile interval include the variability of G-hat.
source("R/load.R")
suppressPackageStartupMessages(library(ggplot2))
ds <- tau_datasets()
if (!nrow(ds)) stop("No tau-bench files; run scripts/fetch_tau_bench.sh first.")
nboot <- as.integer(Sys.getenv("NBOOT", "500"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
grid <- make_grid(M = 401)
tau <- main_tau; q <- main_q; tau_m <- 0.85
methods <- c("mle", "unpooled", "betabinom", "npmle")
pretty_name <- setNames(ds$label, ds$name)
orig4 <- ds$name[ds$bench == "tau"]

# Held-out procedure on a J x k outcome matrix: mean corrected loss of each method over
# tasks and splits, and the held-out success of NPMLE calls at 0.9 and at the 0.85 margin.
heldout_summary <- function(Y) {
  J <- nrow(Y); k <- ncol(Y); m <- k / 2
  splits <- combn(k, m, simplify = FALSE)
  loss <- setNames(numeric(length(methods)), methods)
  calls <- c(sharp_succ = 0, sharp_n = 0, margin_succ = 0, margin_n = 0)
  for (s in splits) {
    xf <- rowSums(Y[, s, drop = FALSE]); xh <- rowSums(Y[, -s, drop = FALSE]); y <- xh / m
    e <- estimate_theta(xf, rep(m, J), grid)
    for (meth in methods) loss[meth] <- loss[meth] + mean((e[[meth]] - y)^2 - y * (1 - y) / (m - 1))
    cs <- lfdr_npmle(e$fit_np, xf, rep(m, J), tau) <= q
    cm <- lfdr_npmle(e$fit_np, xf, rep(m, J), tau_m) <= q
    calls <- calls + c(sum(xh[cs]), m * sum(cs), sum(xh[cm]), m * sum(cm))
  }
  c(loss / length(splits), calls)
}

# Lfdr and posterior predictive Pr(next m runs all succeed) for each pooled method.
# npmle_ash: NPMLE with ASH's lambda0 = 10 penalty on the mass at or below tau (Week 4).
call_summaries <- function(x, k, est, m) {
  fit_ash <- fit_npmle(x, k, grid = grid, null_penalty = 9, penalty_tau = tau)
  list(lfdr = list(unpooled = lfdr_unpooled(x, k, tau),
                   betabinom = lfdr_betabinom(est$fit_bb, x, k, tau),
                   npmle = lfdr_npmle(est$fit_np, x, k, tau),
                   npmle_ash = lfdr_npmle(fit_ash, x, k, tau)),
       pred_all = list(unpooled = post_moment_beta(1, 1, x, k, m),
                       betabinom = post_moment_betabinom(est$fit_bb, x, k, m),
                       npmle = post_moment_npmle(est$fit_np, x, k, m),
                       npmle_ash = post_moment_npmle(fit_ash, x, k, m)))
}

# Socket workers (not forks: forking after the parent has used macOS BLAS segfaults).
cl <- parallel::makeCluster(cores)
invisible(parallel::clusterEvalQ(cl, { source("R/load.R"); NULL }))
parallel::clusterExport(cl, c("heldout_summary", "grid", "methods", "tau", "tau_m", "q"))
full_rows <- list(); fitted_G <- list(); task_loss <- list(); call_rows <- list()
files_J <- list(); boot_rows <- list()
for (i in seq_len(nrow(ds))) {
  name <- ds$name[i]
  Y <- read_runs(ds$path[i])
  J <- nrow(Y); k <- ncol(Y)
  files_J[[name]] <- c(J = J, k = k)

  # ---- Full-data estimates -------------------------------------------------------
  x <- rowSums(Y); kk <- rep(k, J)
  est <- estimate_theta(x, kk, grid)
  cs <- call_summaries(x, kk, est, m = k)
  full_rows[[name]] <- data.frame(
    data = name, task = rownames(Y), x = x, k = k,
    mle = est$mle, unpooled = est$unpooled, betabinom = est$betabinom, npmle = est$npmle,
    lfdr_unpooled = cs$lfdr$unpooled, lfdr_betabinom = cs$lfdr$betabinom,
    lfdr_npmle = cs$lfdr$npmle, lfdr_npmle_ash = cs$lfdr$npmle_ash)
  keep <- est$fit_np$w > 1e-4
  fitted_G[[name]] <- data.frame(data = name, theta = est$fit_np$grid[keep],
                                 weight = est$fit_np$w[keep],
                                 bb_a = est$fit_bb$a, bb_b = est$fit_bb$b)

  # ---- Held-out trials --------------------------------------------------------------
  m <- k / 2
  splits <- combn(k, m, simplify = FALSE)
  # Each split and its complement are both used (the complement appears in combn too).
  loss <- matrix(0, J, length(methods), dimnames = list(NULL, methods))
  for (s in splits) {
    xf <- rowSums(Y[, s, drop = FALSE]); xh <- rowSums(Y[, -s, drop = FALSE])
    y <- xh / m
    e <- estimate_theta(xf, rep(m, J), grid)
    for (meth in methods) loss[, meth] <- loss[, meth] + ((e[[meth]] - y)^2 - y * (1 - y) / (m - 1))
    cs <- call_summaries(xf, rep(m, J), e, m)
    for (meth in names(cs$lfdr)) {
      called <- which(cs$lfdr[[meth]] <= q)
      if (!length(called)) next
      call_rows[[length(call_rows) + 1]] <- data.frame(
        data = name, split = paste(s, collapse = ""), method = meth, task = called,
        pred_all_success = cs$pred_all[[meth]][called],
        obs_all_success = as.numeric(xh[called] == m), heldout_successes = xh[called], m = m)
    }
  }
  task_loss[[name]] <- data.frame(data = name, loss / length(splits))

  # ---- Task bootstrap, refitting G in every resample and split ----------------------
  set.seed(20261210 + i)
  idx <- replicate(nboot, sample.int(J, J, replace = TRUE))
  bt <- parallel::parLapply(cl, seq_len(nboot), function(b, Y, idx) heldout_summary(Y[idx[, b], , drop = FALSE]),
                            Y = Y, idx = idx)
  boot_rows[[name]] <- data.frame(data = name, rep = seq_len(nboot), do.call(rbind, bt))
  cat(sprintf("%s: J = %d, k = %d, %d held-out splits, %d bootstrap resamples\n", name, J, k, length(splits), nboot))
}

full <- do.call(rbind, full_rows); Gs <- do.call(rbind, fitted_G)
calls <- do.call(rbind, call_rows)

parallel::stopCluster(cl)
boot <- do.call(rbind, boot_rows)
write.csv(boot, "results/tables/tau_bench_heldout_bootstrap.csv", row.names = FALSE)

# MSE estimates. diff_se treats the per-task losses as independent (ignores G-hat);
# diff_se_boot and the 95% percentile intervals come from the task bootstrap, which
# refits G in every resample.
mse <- do.call(rbind, lapply(task_loss, function(tl) {
  bt <- boot[boot$data == tl$data[1], ]
  do.call(rbind, lapply(methods, function(meth) {
    d <- tl[[meth]] - tl$mle
    bd <- bt[[meth]] - bt$mle; br <- bt[[meth]] / bt$mle
    data.frame(data = tl$data[1], method = meth, J = nrow(tl),
               mse = mean(tl[[meth]]), mse_se = sd(tl[[meth]]) / sqrt(nrow(tl)),
               mse_se_boot = sd(bt[[meth]]),
               diff_vs_mle = mean(d), diff_se = sd(d) / sqrt(nrow(tl)),
               diff_se_boot = sd(bd), diff_lo = unname(quantile(bd, 0.025)), diff_hi = unname(quantile(bd, 0.975)),
               rel_to_mle = mean(tl[[meth]]) / mean(tl$mle),
               rel_lo = unname(quantile(br, 0.025)), rel_hi = unname(quantile(br, 0.975)))
  }))
}))
boot_calls <- do.call(rbind, lapply(split(boot, boot$data), function(b)
  data.frame(data = b$data[1], threshold = c(tau, tau_m),
             boot_rate_se = c(sd(b$sharp_succ / b$sharp_n, na.rm = TRUE), sd(b$margin_succ / b$margin_n, na.rm = TRUE)),
             boot_rate_lo = c(quantile(b$sharp_succ / b$sharp_n, 0.025, na.rm = TRUE), quantile(b$margin_succ / b$margin_n, 0.025, na.rm = TRUE)),
             boot_rate_hi = c(quantile(b$sharp_succ / b$sharp_n, 0.975, na.rm = TRUE), quantile(b$margin_succ / b$margin_n, 0.975, na.rm = TRUE)),
             boot_share_with_calls = c(mean(b$sharp_n > 0), mean(b$margin_n > 0)))))
write.csv(boot_calls, "results/tables/tau_bench_heldout_calls_bootstrap.csv", row.names = FALSE)

# Ratio estimates pooled over splits, with SEs clustered by task (the same task is
# called in many splits, so splits are not independent replications).
ratio_se <- function(a, n, cluster) {
  A <- tapply(a, cluster, sum); N <- tapply(n, cluster, sum); r <- sum(A) / sum(N)
  T <- length(A)
  c(r, if (T > 1) sqrt(T / (T - 1) * sum((A - r * N)^2)) / sum(N) else NA_real_)
}
call_tab <- do.call(rbind, lapply(names(files_J), function(nm) {
  do.call(rbind, lapply(c("unpooled", "betabinom", "npmle", "npmle_ash"), function(meth) {
    g <- calls[calls$data == nm & calls$method == meth, ]
    n_splits <- choose(files_J[[nm]]["k"], files_J[[nm]]["k"] / 2)
    if (!nrow(g)) return(data.frame(data = nm, method = meth, mean_called = 0, distinct_tasks = 0,
                                    predicted_all_success = NA, observed_all_success = NA,
                                    observed_all_success_se = NA, heldout_success_rate = NA,
                                    heldout_success_rate_se = NA))
    obs <- ratio_se(g$obs_all_success, rep(1, nrow(g)), g$task)
    rate <- ratio_se(g$heldout_successes, g$m, g$task)
    data.frame(data = nm, method = meth, mean_called = nrow(g) / n_splits,
               distinct_tasks = length(unique(g$task)),
               predicted_all_success = mean(g$pred_all_success),
               observed_all_success = obs[1], observed_all_success_se = obs[2],
               heldout_success_rate = rate[1], heldout_success_rate_se = rate[2])
  }))
}))

write.csv(full, "results/tables/tau_bench_task_estimates.csv", row.names = FALSE)
write.csv(Gs, "results/tables/tau_bench_fitted_G.csv", row.names = FALSE)
write.csv(mse, "results/tables/tau_bench_heldout_mse.csv", row.names = FALSE)
write.csv(call_tab, "results/tables/tau_bench_heldout_calls.csv", row.names = FALSE)
cat("\n== Held-out MSE for theta (fit on half the trials)\n"); print(mse, digits = 3, row.names = FALSE)
cat("\n== Bootstrap (G refitted) for held-out success of NPMLE calls\n"); print(boot_calls, digits = 3, row.names = FALSE)
cat("\n== Held-out check of reliability calls (tau = 0.9, lfdr <= 0.1)\n"); print(call_tab, digits = 3, row.names = FALSE)

# ---- Figures ------------------------------------------------------------------------
theme_set(theme_minimal(base_size = 10) +
            theme(panel.grid.minor = element_blank(), legend.position = "bottom",
                  plot.caption = element_text(hjust = 0, size = 8), plot.title.position = "plot"))
dir.create("results/figures", recursive = TRUE, showWarnings = FALSE)
meth_lab <- c(mle = "Raw rate x/k (MLE)", unpooled = "Unpooled Beta(1,1)",
              betabinom = "Beta-binomial EB", npmle = "NPMLE EB")
meth_col <- c("Raw rate x/k (MLE)" = "#52514e", "Unpooled Beta(1,1)" = "#1baf7a",
              "Beta-binomial EB" = "#eb6834", "NPMLE EB" = "#2a78d6")

# Fig 9: shrinkage. One row per observed count; estimate on y, raw rate on x.
by_count <- unique(full[full$data %in% orig4, c("data", "x", "k", methods)])
n_at <- aggregate(task ~ data + x, full[full$data %in% orig4, ], length); names(n_at)[3] <- "n_tasks"
by_count <- merge(by_count, n_at)
long <- do.call(rbind, lapply(methods, function(meth)
  data.frame(by_count[, c("data", "x", "k", "n_tasks")], mle = by_count$mle,
             estimate = by_count[[meth]], method = factor(meth_lab[meth], levels = meth_lab), row.names = NULL)))
long$panel <- factor(pretty_name[long$data], levels = pretty_name[orig4])
p9 <- ggplot(long, aes(mle, estimate, colour = method)) +
  geom_abline(slope = 1, intercept = 0, colour = "grey80") +
  geom_hline(yintercept = tau, linetype = "dashed", colour = "grey60") +
  geom_line(linewidth = 0.7) + geom_point(aes(size = n_tasks)) +
  facet_wrap(~panel, nrow = 1) +
  scale_colour_manual(values = meth_col, name = NULL) +
  scale_size_area(max_size = 3.5, name = "tasks with this count") +
  coord_equal() +
  labs(x = "Raw success rate x / k", y = "Estimated success probability",
       title = "Empirical Bayes shrinks each task's raw success rate",
       caption = "Each point is one possible count x out of k runs; size = number of tasks with that count. Dashed line: reliability threshold 0.9.")
ggsave("results/figures/fig9_tau_bench_shrinkage.png", p9, width = 11, height = 3.9, dpi = 150, bg = "white")

# Fig 10: fitted mixing distributions (NPMLE atoms and the Beta-binomial density).
Gs <- Gs[Gs$data %in% orig4, ]
Gs$panel <- factor(pretty_name[Gs$data], levels = pretty_name[orig4])
pg <- seq(0.001, 0.999, length.out = 300)
bb_curves <- do.call(rbind, lapply(split(Gs, Gs$data), function(g)
  data.frame(panel = g$panel[1], theta = pg, density = dbeta(pg, g$bb_a[1], g$bb_b[1]))))
scale_bb <- 0.1  # display the Beta density on the weight axis: density x 0.1
p10 <- ggplot() +
  geom_line(data = bb_curves, aes(theta, density * scale_bb), colour = "#eb6834", linewidth = 0.7) +
  geom_segment(data = Gs, aes(x = theta, xend = theta, y = 0, yend = weight), colour = "#2a78d6", linewidth = 1.2) +
  geom_vline(xintercept = tau, linetype = "dashed", colour = "grey60") +
  facet_wrap(~panel, nrow = 1) + coord_cartesian(ylim = c(0, 0.8)) +
  labs(x = expression("Task success probability " * theta), y = "NPMLE weight",
       title = "Fitted distributions of task success probabilities G",
       caption = "Blue bars: NPMLE atoms (weight on the y-axis). Orange curve: fitted Beta density x 0.1. Dashed line: tau = 0.9.")
ggsave("results/figures/fig10_tau_bench_fitted_G.png", p10, width = 11, height = 3.4, dpi = 150, bg = "white")

# Fig 11: held-out MSE relative to the raw rate, all datasets, with bootstrap intervals.
rel <- mse[mse$method != "mle", ]
rel$panel <- factor(pretty_name[rel$data], levels = rev(pretty_name))
rel$method_lab <- factor(meth_lab[rel$method], levels = meth_lab)
p11 <- ggplot(rel, aes(rel_to_mle, panel, colour = method_lab)) +
  geom_vline(xintercept = 1, colour = "grey60") +
  geom_pointrange(aes(xmin = rel_lo, xmax = rel_hi), position = position_dodge(width = 0.6), size = 0.25) +
  scale_colour_manual(values = meth_col, name = NULL) +
  labs(x = "Held-out MSE relative to the raw rate x/k (below 1 = better)", y = NULL,
       title = "Held-out runs, 16 model-by-domain datasets: shrinkage beats raw rates",
       caption = "Bars: 95% task-bootstrap intervals, refitting G in every resample. Fit on half of each task's runs.")
ggsave("results/figures/fig11_tau_bench_heldout_mse.png", p11, width = 8, height = 5.6, dpi = 150, bg = "white")
