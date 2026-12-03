test_that("posterior moments match closed forms and direct integration", {
  # Beta(2, 3) prior, 1 success in 4 runs: posterior Beta(3, 6), mean 1/3.
  expect_equal(post_moment_beta(2, 3, 1, 4), 1 / 3)
  expect_equal(post_moment_beta(2, 3, 1, 4, m = 2), (3 * 4) / (9 * 10))
  G <- beta_mix(c(0.6, 0.4), c(16, 45), c(4, 3))
  f <- function(p, m) p^m * dbinom(3, 5, p) * d_mix(p, G)
  direct <- integrate(f, 0, 1, m = 1)$value / integrate(f, 0, 1, m = 0)$value
  expect_equal(oracle_post_moment(3, 5, G), direct, tolerance = 1e-6)
})

test_that("NPMLE posterior moments use the fitted weights", {
  fit <- list(grid = c(0.2, 0.95), w = c(0.5, 0.5))
  lik <- dbinom(4, 4, fit$grid) * fit$w
  expect_equal(post_moment_npmle(fit, 4, 4), sum(lik * fit$grid) / sum(lik))
  expect_equal(post_moment_npmle(fit, c(4, 0, 4), c(4, 4, 4))[c(1, 3)], rep(sum(lik * fit$grid) / sum(lik), 2))
})

test_that("empirical Bayes shrinkage beats the raw rate when k is small", {
  set.seed(11)
  G <- G_library$overlap_hi
  d <- simulate_dataset(400, "4", G)
  e <- estimate_theta(d$x, d$k, make_grid(M = 201))
  mse <- function(t) mean((t - d$theta)^2)
  expect_lt(mse(e$betabinom), mse(e$mle))
  expect_lt(mse(e$npmle), mse(e$mle))
  expect_lte(mse(oracle_post_moment(d$x, d$k, G)), mse(e$npmle) + 1e-3)
})

test_that("posterior-mean identified set contains the truth and is narrower than lfdr's", {
  g <- make_grid(M = 401, taus = 0.9)
  G <- G_library$near_tau
  con <- marginal_constraints(list("8" = oracle_marginal(8, G)))
  pm <- lfdr_bounds(8, 8, con, g, 0.9, h = g)
  lf <- lfdr_bounds(8, 8, con, g, 0.9)
  truth <- oracle_post_moment(8, 8, G)
  expect_true(pm$lower - 1e-6 <= truth && truth <= pm$upper + 1e-6)
  expect_lt(pm$upper - pm$lower, 0.01)
  expect_gt(lf$upper - lf$lower, 0.3)
})
