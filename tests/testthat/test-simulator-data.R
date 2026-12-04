test_that("simulator and exact oracle formulas agree (Monte Carlo)", {
  set.seed(42)
  G <- G_library$overlap_hi; k <- 8; n <- 4e5
  d <- simulate_dataset(n, as.character(k), G)
  for (x0 in c(5, 7, 8)) {
    sel <- d$x == x0
    emp <- mean(d$theta[sel] <= 0.9)
    se <- sqrt(emp * (1 - emp) / sum(sel))
    expect_lt(abs(emp - oracle_lfdr(x0, k, G, 0.9)), 4 * se + 1e-3)
    expect_lt(abs(mean(d$theta[sel]) - oracle_post_moment(x0, k, G)), 4 * sd(d$theta[sel]) / sqrt(sum(sel)) + 1e-3)
  }
  f <- tabulate(d$x + 1, k + 1) / n
  expect_lt(max(abs(f - oracle_marginal(k, G))), 0.003)
})

test_that("read_runs handles both tau-bench and tau^2-bench formats", {
  tmp <- tempfile(fileext = ".json")
  recs <- list(list(task_id = 1, trial = 0, reward = 1), list(task_id = 1, trial = 1, reward = 0),
               list(task_id = 2, trial = 0, reward = 1), list(task_id = 2, trial = 1, reward = 1))
  jsonlite::write_json(recs, tmp, auto_unbox = TRUE)
  Y <- read_runs(tmp)
  expect_equal(dim(Y), c(2, 2)); expect_equal(unname(rowSums(Y)), c(1, 2))
  sims <- list(simulations = lapply(recs, function(r)
    list(task_id = as.character(r$task_id), trial = r$trial, reward_info = list(reward = r$reward))))
  jsonlite::write_json(sims, tmp, auto_unbox = TRUE)
  Y2 <- read_runs(tmp)
  expect_equal(unname(rowSums(Y2)), c(1, 2))
  bad <- recs; bad[[4]]$reward <- 0.5
  jsonlite::write_json(bad, tmp, auto_unbox = TRUE)
  expect_error(read_runs(tmp))
})

test_that("a lr_set from first-stage counts bounds the lfdr of a longer final count", {
  set.seed(3)
  G <- G_library$separated_hi; J <- 300
  th <- r_mix(J, G); x1 <- rbinom(J, 4, th)
  lr <- lr_set(x1, rep(4, J), alpha = 0.05)
  grid <- make_grid()
  b <- lr_bounds(20, 20, lr, grid, 0.9)
  truth <- oracle_lfdr(20, 20, G, 0.9)
  expect_true(b$lower - 1e-6 <= truth && truth <= b$upper + 1e-6)
})
