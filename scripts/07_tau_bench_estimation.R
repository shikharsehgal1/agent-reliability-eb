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
source("R/load.R")
suppressPackageStartupMessages(library(ggplot2))
dir <- "data/raw/tau_bench"
files <- list.files(dir, pattern = "json$", full.names = TRUE)
if (!length(files)) stop("No tau-bench files; run scripts/fetch_tau_bench.sh first.")
grid <- make_grid(M = 401)
tau <- main_tau; q <- main_q
methods <- c("mle", "unpooled", "betabinom", "npmle")
pretty_name <- c("gpt-4o-airline" = "GPT-4o, airline (k = 4)",
                 "gpt-4o-retail" = "GPT-4o, retail (k = 4)",
                 "sonnet-35-new-airline" = "Claude 3.5 Sonnet, airline (k = 8)",
                 "sonnet-35-new-retail" = "Claude 3.5 Sonnet, retail (k = 8)")

read_runs <- function(f) {
  d <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  runs <- data.frame(task = vapply(d, function(r) r$task_id, 0),
                     trial = vapply(d, function(r) r$trial, 0),
                     reward = vapply(d, function(r) r$reward, 0))
  stopifnot(all(runs$reward %in% c(0, 1)), !anyDuplicated(runs[, c("task", "trial")]))
  # task x trial matrix of outcomes; every task has every trial in these files
  Y <- xtabs(reward ~ task + trial, runs)
  stopifnot(all(table(runs$task) == ncol(Y)))
  unclass(Y)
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

full_rows <- list(); fitted_G <- list(); task_loss <- list(); call_rows <- list()
files_J <- list()
for (f in files) {
  name <- sub("\\.json$", "", basename(f))
  Y <- read_runs(f)
  J <- nrow(Y); k <- ncol(Y)
  files_J[[name]] <- c(J = J, k = k)

  # ---- Full-data estimates -------------------------------------------------------
  x <- rowSums(Y); kk <- rep(k, J)
  est <- estimate_theta(x, kk, grid)
  cs <- call_summaries(x, kk, est, m = k)
  full_rows[[name]] <- data.frame(
    data = name, task = as.integer(rownames(Y)), x = x, k = k,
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
  cat(sprintf("%s: J = %d, k = %d, %d held-out splits\n", name, J, k, length(splits)))
}

full <- do.call(rbind, full_rows); Gs <- do.call(rbind, fitted_G)
calls <- do.call(rbind, call_rows)

# MSE estimates with an SE across tasks (treats the per-task losses as independent,
# which ignores the weak dependence through the shared fitted G).
mse <- do.call(rbind, lapply(task_loss, function(tl) {
  do.call(rbind, lapply(methods, function(meth) {
    d <- tl[[meth]] - tl$mle
    data.frame(data = tl$data[1], method = meth, J = nrow(tl),
               mse = mean(tl[[meth]]), mse_se = sd(tl[[meth]]) / sqrt(nrow(tl)),
               diff_vs_mle = mean(d), diff_se = sd(d) / sqrt(nrow(tl)),
               rel_to_mle = mean(tl[[meth]]) / mean(tl$mle))
  }))
}))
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
by_count <- unique(full[, c("data", "x", "k", methods)])
n_at <- aggregate(task ~ data + x, full, length); names(n_at)[3] <- "n_tasks"
by_count <- merge(by_count, n_at)
long <- do.call(rbind, lapply(methods, function(meth)
  data.frame(by_count[, c("data", "x", "k", "n_tasks")], mle = by_count$mle,
             estimate = by_count[[meth]], method = factor(meth_lab[meth], levels = meth_lab), row.names = NULL)))
long$panel <- factor(pretty_name[long$data], levels = pretty_name)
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
Gs$panel <- factor(pretty_name[Gs$data], levels = pretty_name)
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

# Fig 11: held-out MSE relative to the raw rate.
mse$panel <- factor(pretty_name[mse$data], levels = rev(pretty_name))
mse$method_lab <- factor(meth_lab[mse$method], levels = meth_lab)
p11 <- ggplot(mse, aes(mse, panel, colour = method_lab)) +
  geom_pointrange(aes(xmin = mse - 2 * mse_se, xmax = mse + 2 * mse_se),
                  position = position_dodge(width = 0.6), size = 0.3) +
  scale_colour_manual(values = meth_col, name = NULL) +
  labs(x = "Estimated mean squared error for theta (fit on half the trials)", y = NULL,
       title = "Held-out trials: Beta-binomial shrinkage had lower error than raw rates in all four datasets",
       caption = "Bars: +/- 2 SE across tasks. Averaged over every split of trial passes into fitting and held-out halves.")
ggsave("results/figures/fig11_tau_bench_heldout_mse.png", p11, width = 8, height = 3.6, dpi = 150, bg = "white")
