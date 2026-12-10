# How low must the threshold tau be before "is theta_i <= tau?" is identified with k = 4 runs?
# For a task with x0 of 4 successes, the identified set of lfdr(tau) = Pr(theta <= tau | X)
# is its range over all G that reproduce a given count distribution exactly (same LP as
# 08/10). Scanned for tau = 0.50, 0.51, ..., 0.95:
#   (a) population: the true marginal of each of the seven simulated G;
#   (b) real data: the fitted Beta-binomial marginal of each of the 14 public datasets with
#       k = 4 (a smooth G, so its marginal is interior to the moment space; the NPMLE's
#       fitted marginal sits on the boundary, where the identified set collapses).
# Reported per G: the highest tau with width <= 0.05 / 0.10, whether the width keeps
# falling as tau falls below that, and the largest width at lower tau.
source("R/load.R")
taus <- round(seq(0.50, 0.95, by = 0.01), 2)
grid <- make_grid(M = 301, taus = taus)
k0 <- 4

scan <- function(label, marg, x0) {
  con <- marginal_constraints(setNames(list(marg), k0))
  do.call(rbind, lapply(taus, function(t) {
    b <- lfdr_bounds(x0, k0, con, grid, t)
    data.frame(G = label, x0 = x0, tau = t, lower = b$lower, upper = b$upper, width = b$upper - b$lower)
  }))
}

pop <- do.call(rbind, lapply(names(G_library), function(gn)
  rbind(scan(gn, oracle_marginal(k0, G_library[[gn]]), 4), scan(gn, oracle_marginal(k0, G_library[[gn]]), 3))))
pop$source <- "simulated G (population)"

ds <- tau_datasets()
real <- do.call(rbind, lapply(seq_len(nrow(ds)), function(i) {
  Y <- read_runs(ds$path[i]); if (ncol(Y) != k0) return(NULL)
  x <- rowSums(Y); bb <- fit_betabinom(x, rep(k0, length(x)))
  marg <- oracle_marginal(k0, beta_mix(1, bb$a, bb$b, "Beta fit"))
  rbind(scan(ds$name[i], marg, 4), scan(ds$name[i], marg, 3))
}))
real$source <- "real data (fitted Beta-binomial marginal)"
out <- rbind(pop, real)
write.csv(out, "results/tables/tau_scan_k4.csv", row.names = FALSE)

summ <- do.call(rbind, lapply(split(out, list(out$source, out$G, out$x0), drop = TRUE), function(d) {
  d <- d[order(d$tau), ]
  hi <- function(th) { ok <- d$tau[!is.na(d$width) & d$width <= th]; if (length(ok)) max(ok) else NA }
  # highest tau such that the width is <= th at that tau and at every lower tau
  hi_all <- function(th) { ok <- sapply(seq_along(d$tau), function(j) all(d$width[1:j] <= th, na.rm = TRUE)); if (any(ok)) max(d$tau[ok]) else NA }
  data.frame(source = d$source[1], G = d$G[1], x0 = d$x0[1],
             tau_w05 = hi(0.05), tau_w10 = hi(0.10), tau_w10_all_below = hi_all(0.10),
             width_at_0.9 = d$width[d$tau == 0.9], width_at_0.85 = d$width[d$tau == 0.85],
             width_at_0.8 = d$width[d$tau == 0.8], width_at_0.7 = d$width[d$tau == 0.7],
             width_at_0.5 = d$width[d$tau == 0.5],
             n_failed = sum(is.na(d$width)),
             # largest rise in width as tau falls: max over tau' < tau of width(tau') - width(tau)
             max_rebound = max(sapply(seq_along(d$tau), function(j) max(d$width[1:j] - d$width[j], na.rm = TRUE))))
}))
write.csv(summ, "results/tables/tau_scan_k4_summary.csv", row.names = FALSE)
options(width = 200)
print(summ[order(summ$source, summ$x0, summ$G), ], digits = 3, row.names = FALSE)
