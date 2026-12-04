# Adaptive allocation of runs on real data (Claude 3.5 Sonnet, tau-bench, k = 8).
#
# For each random permutation of a task's 8 runs, runs 1-4 form the pool the design may
# use and runs 5-8 are held out for scoring. With the same budget of 3J runs:
#   uniform    3 runs per task;
#   adaptive   2 runs per task, then 2 more for the J/2 tasks with the largest p (1 - p),
#              p = Pr(theta > 0.9 | X) under the stage-1 NPMLE (ties broken at random).
# The NPMLE is then fitted on each design's runs (unequal k_i in the adaptive design; the
# data-dependent allocation is ignorable for the likelihood). Scored on the 4 held-out
# runs: the corrected held-out MSE of the NPMLE and Beta-binomial posterior means (as in
# 07_tau_bench_estimation.R), and the number and held-out success rate of NPMLE calls at
# 0.9 and with the 0.85 margin rule. SEs: task bootstrap (NBOOT, default 200) that
# repeats everything, including the refits, on resampled tasks.
source("R/load.R")
nperm <- as.integer(Sys.getenv("NPERM", "50"))
nboot <- as.integer(Sys.getenv("NBOOT", "200"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
grid <- make_grid(M = 401, taus = c(0.8, 0.85, 0.9, 0.95))
q <- main_q; tau <- 0.9; tau_m <- 0.85
ds <- tau_datasets(); ds <- ds[ds$bench == "tau" & grepl("sonnet", ds$name), ]
if (!nrow(ds)) stop("No tau-bench files; run scripts/fetch_tau_bench.sh first.")

# One pass over the permutations for outcome matrix Y; perms is a list of run orders.
evaluate <- function(Y, perms) {
  J <- nrow(Y)
  acc <- list()
  for (pi in seq_along(perms)) {
    P <- Y[, perms[[pi]]$order, drop = FALSE]
    pool <- P[, 1:4, drop = FALSE]; xh <- rowSums(P[, 5:8, drop = FALSE]); m <- 4; y <- xh / m
    x1 <- rowSums(pool[, 1:2, drop = FALSE])
    fit1 <- fit_npmle(x1, rep(2, J), grid = grid)
    p <- 1 - lfdr_npmle(fit1, x1, rep(2, J), tau)
    sel <- order(-p * (1 - p), perms[[pi]]$u)[seq_len(J %/% 2)]
    designs <- list(uniform = list(x = rowSums(pool[, 1:3, drop = FALSE]), k = rep(3, J)),
                    adaptive = list(x = x1 + ifelse(seq_len(J) %in% sel, rowSums(pool[, 3:4, drop = FALSE]), 0),
                                    k = ifelse(seq_len(J) %in% sel, 4, 2)))
    for (d in names(designs)) {
      x <- designs[[d]]$x; k <- designs[[d]]$k
      fit <- fit_npmle(x, k, grid = grid); bb <- fit_betabinom(x, k)
      corr <- y * (1 - y) / (m - 1)
      cs <- lfdr_npmle(fit, x, k, tau) <= q; cm <- lfdr_npmle(fit, x, k, tau_m) <= q
      v <- c(mse_npmle = mean((post_moment_npmle(fit, x, k) - y)^2 - corr),
             mse_betabinom = mean((post_moment_betabinom(bb, x, k) - y)^2 - corr),
             mse_raw = mean((x / k - y)^2 - corr),
             sharp_n = sum(cs), sharp_succ = sum(xh[cs]), margin_n = sum(cm), margin_succ = sum(xh[cm]))
      acc[[d]] <- if (is.null(acc[[d]])) v else acc[[d]] + v
    }
  }
  unlist(lapply(names(acc), function(d) setNames(acc[[d]] / length(perms), paste0(d, ".", names(acc[[d]])))))
}
summarise <- function(v) {
  out <- v
  for (d in c("uniform", "adaptive")) {
    out[paste0(d, ".sharp_rate")] <- v[paste0(d, ".sharp_succ")] / (4 * v[paste0(d, ".sharp_n")])
    out[paste0(d, ".margin_rate")] <- v[paste0(d, ".margin_succ")] / (4 * v[paste0(d, ".margin_n")])
  }
  out["diff.mse_npmle"] <- v["adaptive.mse_npmle"] - v["uniform.mse_npmle"]
  out["diff.mse_betabinom"] <- v["adaptive.mse_betabinom"] - v["uniform.mse_betabinom"]
  out
}

cl <- parallel::makeCluster(cores)
invisible(parallel::clusterEvalQ(cl, { source("R/load.R"); NULL }))
parallel::clusterExport(cl, c("evaluate", "summarise", "grid", "q", "tau", "tau_m"))
rows <- list()
for (i in seq_len(nrow(ds))) {
  Y <- read_runs(ds$path[i]); J <- nrow(Y)
  set.seed(20261210 + i)
  perms <- lapply(seq_len(nperm), function(p) list(order = sample.int(8), u = runif(J)))
  point <- summarise(evaluate(Y, perms))
  idx <- replicate(nboot, sample.int(J, J, replace = TRUE))
  bt <- do.call(rbind, parallel::parLapply(cl, seq_len(nboot), function(b, Y, idx, perms) {
    pb <- lapply(perms, function(p) list(order = p$order, u = p$u[idx[, b]]))
    summarise(evaluate(Y[idx[, b], , drop = FALSE], pb))
  }, Y = Y, idx = idx, perms = perms))
  rows[[i]] <- data.frame(data = ds$name[i], quantity = names(point), estimate = unname(point),
                          boot_se = apply(bt, 2, sd, na.rm = TRUE)[names(point)],
                          boot_lo = apply(bt, 2, quantile, 0.025, na.rm = TRUE)[names(point)],
                          boot_hi = apply(bt, 2, quantile, 0.975, na.rm = TRUE)[names(point)], row.names = NULL)
  cat(ds$name[i], "done\n")
}
parallel::stopCluster(cl)
out <- do.call(rbind, rows)
write.csv(out, "results/tables/tau_bench_adaptive.csv", row.names = FALSE)
print(out, digits = 3, row.names = FALSE)
