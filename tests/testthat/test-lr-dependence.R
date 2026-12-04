test_that("beta-binomial kernel is a pmf with mean k * theta and tends to the binomial", {
  p <- dbetabinom_rho(0:12, 12, 0.7, 0.3)
  expect_equal(sum(p), 1, tolerance = 1e-12)
  expect_equal(sum(p * 0:12), 12 * 0.7, tolerance = 1e-10)
  expect_equal(dbetabinom_rho(0:12, 12, 0.7, 1e-7), dbinom(0:12, 12, 0.7), tolerance = 1e-5)
  expect_equal(dbetabinom_rho(0:5, 5, c(0, 1)[c(1, 1, 1, 1, 1, 1)], 0.3), c(1, 0, 0, 0, 0, 0))
})

test_that("rho is not identified: the binomial NPMLE fits correlated runs at least as well", {
  set.seed(11)
  d <- simulate_dataset(150, "10", G_library$overlap_hi, dependence = "within_corr", rho = 0.3)
  grid <- make_grid()
  expect_gte(fit_npmle(d$x, d$k, grid = grid)$loglik,
             fit_npmle(d$x, d$k, grid = grid, rho = 0.3)$loglik - 1e-6)
})

test_that("LR interval contains the identified set at the fitted marginal and is valid", {
  set.seed(12)
  G <- G_library$separated_hi
  d <- simulate_dataset(200, "10", G)
  grid <- make_grid()
  lr <- lr_set(d$x, d$k, 0.05)
  fit <- fit_npmle(d$x, d$k, grid = grid)
  A <- marginal_constraints(list("10" = npmle_marginal(fit, 10)), eps = 1e-7)
  for (x0 in c(10, 9, 5)) {
    b <- lr_bounds(x0, 10, lr, grid, 0.9)
    a <- lfdr_bounds(x0, 10, A, grid, 0.9)
    expect_lte(b$lower, a$lower + 1e-6)
    expect_gte(b$upper, a$upper - 1e-6)
  }
  # Early stopping for the robust rule only decides U <= cut, consistently with the full bound.
  full <- lr_bounds(10, 10, lr, grid, 0.9, which = "upper")$upper
  lr2 <- lr_set(d$x, d$k, 0.05)
  quick <- lr_bounds(10, 10, lr2, grid, 0.9, which = "upper", stop_above = 0.05)$upper
  expect_equal(quick <= 0.05, full <= 0.05)
})
