# Task-level estimation of theta_i (rather than testing theta_i <= tau).
#
# The maximum likelihood estimate is x_i / k_i. Empirical Bayes replaces it with the
# posterior mean E[theta_i | X_i = x_i] under a fitted G, which shrinks noisy rates
# toward where the other tasks are. Posterior moments E[theta^m | x] also give the
# posterior predictive probability that m further runs all succeed.

# E[theta^m | X = x, k] under a grid NPMLE fit.
post_moment_npmle <- function(fit, x, k, m = 1) {
  cc <- collapse_counts(x, k)
  L <- kernel_matrix(cc$x, cc$k, fit$grid, fit_rho(fit))
  (drop(L %*% (fit$w * fit$grid^m)) / drop(L %*% fit$w))[cc$index]
}

# E[theta^m | X = x, k] under Beta(a, b): the posterior is Beta(a + x, b + k - x).
post_moment_beta <- function(a, b, x, k, m = 1) {
  exp(lbeta(a + x + m, b + k - x) - lbeta(a + x, b + k - x))
}
post_moment_betabinom <- function(fit, x, k, m = 1) post_moment_beta(fit$a, fit$b, x, k, m)

# Oracle posterior moment under a Beta-mixture G (simulation only): the posterior is a
# mixture of Beta(a_c + x, b_c + k - x) with weights proportional to each component's
# marginal probability of x.
oracle_post_moment <- function(x, k, G, m = 1) {
  num <- den <- 0
  for (c in seq_along(G$w)) {
    a2 <- G$a[c] + x; b2 <- G$b[c] + k - x
    wc <- G$w[c] * exp(lchoose(k, x) + lbeta(a2, b2) - lbeta(G$a[c], G$b[c]))
    den <- den + wc
    num <- num + wc * exp(lbeta(a2 + m, b2) - lbeta(a2, b2))
  }
  num / den
}

# All task-level estimators of theta compared in the report.
estimate_theta <- function(x, k, grid = make_grid()) {
  fit_np <- fit_npmle(x, k, grid = grid)
  fit_bb <- fit_betabinom(x, k)
  list(mle = x / k,
       unpooled = post_moment_beta(1, 1, x, k),
       betabinom = post_moment_betabinom(fit_bb, x, k),
       npmle = post_moment_npmle(fit_np, x, k),
       fit_np = fit_np, fit_bb = fit_bb)
}
