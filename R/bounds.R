# Bounds on lfdr(x0, k0; G) = Pr(theta <= tau | X = x0, k0 runs) over every mixing
# distribution G on a grid whose binomial marginals satisfy linear constraints
#   lower_g(x) <= int dbinom(x; k_g, p) dG(p) <= upper_g(x),   x = 0..k_g,
# for each run-budget group g.
#
# Two uses, which must not be confused:
#   (A) Identified set. lower = upper = a known marginal (the true one in a
#       population calculation, or the fitted one as a plug-in). The result is the
#       range of lfdr values that are observationally equivalent. It is NOT a
#       confidence interval: it ignores that the marginal is estimated.
#   (B) Inferential interval. lower/upper form a simultaneous confidence box for the
#       marginal (cp_box_constraints). Whenever the box contains the true marginal,
#       the true G is feasible, so the interval contains the true lfdr. Coverage
#       >= 1 - alpha follows from the box's coverage, up to grid discretisation.
#       This is the F-localization idea of Ignatiadis and Wager (2022) specialised
#       to binomial counts with a Bonferroni Clopper-Pearson box.
#
# The ratio objective is linearised with the Charnes-Cooper transform:
# y_j = t * w_j, t >= 0, normalised so int dbinom(x0; k0, p) dG = 1 after scaling.
# Restricting G to a grid gives an inner approximation of the bounds over all G on
# [0, 1]; the grid contains tau and tau + 1e-6 so the closure is approximated.

# The same LP bounds any posterior expectation E[h(theta) | X = x0, k0 runs]: pass h
# evaluated on the grid (default: the null indicator, which gives lfdr). With
# h = grid this bounds the posterior mean, which depends on G only through moments up
# to k0 + 1 and so is far better identified than lfdr, whose indicator h is not smooth.
lfdr_bounds <- function(x0, k0, constraints, grid, tau, return_extremes = FALSE,
                        h = as.numeric(grid <= tau), rho = 0) {
  M <- length(grid)
  b0 <- drop(kernel_matrix(x0, k0, grid, rho))
  rows <- list(c(b0, 0), c(rep(1, M), -1))
  dirs <- c("=", "=")
  rhs <- c(1, 0)
  for (con in constraints) {
    B <- kernel_matrix(0:con$k, rep(con$k, con$k + 1), grid, rho)
    # "cdf" constraints bound the cumulative probabilities Pr(X <= x), x = 0..k-1.
    if (identical(con$type, "cdf")) B <- apply(B, 2, cumsum)[seq_len(con$k), , drop = FALSE]
    for (r in seq_len(nrow(B))) {
      rows <- c(rows, list(c(B[r, ], -con$upper[r]), c(B[r, ], -con$lower[r])))
      dirs <- c(dirs, "<=", ">=")
      rhs <- c(rhs, 0, 0)
    }
  }
  A <- do.call(rbind, rows)
  obj <- c(b0 * h, 0)
  # lpSolve occasionally reports a numerical failure (status 5) on badly scaled
  # problems; retry with other scaling modes before giving up.
  solve <- function(direction) {
    for (sc in c(196, 4, 0)) {
      s <- lpSolve::lp(direction, obj, A, dirs, rhs, scale = sc)
      if (s$status %in% c(0, 2)) break
    }
    s
  }
  lo <- solve("min")
  hi <- solve("max")
  out <- list(lower = if (lo$status == 0) lo$objval else NA_real_,
              upper = if (hi$status == 0) hi$objval else NA_real_,
              status = c(lo$status, hi$status))
  if (return_extremes) {
    to_w <- function(s) if (s$status == 0) s$solution[1:M] / s$solution[M + 1] else NULL
    out$w_lower <- to_w(lo); out$w_upper <- to_w(hi)
  }
  out
}

# Per-task upper end of the (B) interval: U_i = sup lfdr(x_i, k_i; G) over all G whose
# marginals lie in the confidence box. Because the binomial family has monotone
# likelihood ratio, lfdr(x, k; G) is nonincreasing in x for every G, and so is the
# supremum. For each k we therefore scan x downward from k and stop after the first
# value whose bound exceeds `stop_above`; tasks with smaller x are then also above it
# and get U_i = 1 (a valid, conservative bound). LP failures also give U_i = 1.
robust_lfdr_upper <- function(x, k, constraints, grid, tau, stop_above = 1, rho = 0) {
  U <- rep(1, length(x))
  for (kk in sort(unique(k))) {
    for (x0 in kk:0) {
      idx <- k == kk & x == x0
      if (!any(idx)) next
      u <- if (inherits(constraints, "lr_set")) lr_bounds(x0, kk, constraints, grid, tau, rho = rho, which = "upper", stop_above = stop_above)$upper
           else lfdr_bounds(x0, kk, constraints, grid, tau, rho = rho)$upper
      if (is.na(u)) u <- 1
      U[idx] <- u
      if (u > stop_above) break
    }
  }
  U
}

# (B') Simultaneous (1 - alpha) DKW band for the CDF of the counts in each run-budget
# group: sup_x |F_hat(x) - F(x)| <= sqrt(log(2 / a) / (2 N)) with probability >= 1 - a
# (Massart's constant; valid for discrete distributions), Bonferroni over groups. This is
# the Kolmogorov-Smirnov-type F-localization used by Ignatiadis and Wager (2022).
dkw_constraints <- function(x, k, alpha = 0.05) {
  ks <- sort(unique(k))
  a <- alpha / length(ks)
  lapply(ks, function(kk) {
    xs <- x[k == kk]; N <- length(xs)
    Fhat <- cumsum(tabulate(xs + 1, nbins = kk + 1))[seq_len(kk)] / N
    eps <- sqrt(log(2 / a) / (2 * N))
    list(k = kk, type = "cdf", lower = pmax(Fhat - eps, 0), upper = pmin(Fhat + eps, 1))
  })
}

# (A) Equality constraints on a known marginal pmf, one entry per run budget.
# A small band (eps) absorbs floating-point error; it is reported, not hidden.
marginal_constraints <- function(marginals, eps = 1e-9) {
  lapply(names(marginals), function(kk) {
    f <- marginals[[kk]]
    list(k = as.integer(kk), lower = pmax(f - eps, 0), upper = pmin(f + eps, 1))
  })
}

# (B) Simultaneous (1 - alpha) confidence box for the marginal pmf of every run
# budget present: Clopper-Pearson intervals for each cell count, Bonferroni-adjusted
# over all cells in all groups. Valid conditional on the group sizes when k_i is
# independent of theta_i and tasks are independent.
cp_box_constraints <- function(x, k, alpha = 0.05) {
  ks <- sort(unique(k))
  n_cells <- sum(ks + 1)
  a <- alpha / n_cells
  lapply(ks, function(kk) {
    xs <- x[k == kk]
    N <- length(xs)
    n <- tabulate(xs + 1, nbins = kk + 1)
    lower <- ifelse(n == 0, 0, qbeta(a / 2, n, N - n + 1))
    upper <- ifelse(n == N, 1, qbeta(1 - a / 2, n + 1, N - n))
    list(k = kk, lower = lower, upper = upper)
  })
}

# (B'') Likelihood-ratio confidence set for the count distributions:
#   { f : 2 sum_g sum_x n_gx log(phat_gx / f_gx) <= qchisq(1 - alpha, sum_g k_g) },
# the multinomial Wilks set (asymptotic coverage 1 - alpha; checked by simulation in
# scripts/12_lr_dependence_sim.R). Unlike the Bonferroni box it is one joint set, shaped
# by the data, so it can be much smaller in directions where cells are well estimated.
# The set is convex in f, and f = B w is linear in the grid weights, so bounds on a
# posterior expectation are found by Charnes-Cooper LPs with tangent-plane cuts
# (outer approximation; see lr_bounds). Cuts are supporting hyperplanes at the point where
# the segment from the NPMLE marginal (the most interior point) to the LP optimiser leaves
# the set, which converges much faster than cutting at the optimiser itself. Cuts are valid for every objective, so they are
# stored in an environment and shared across calls.
lr_set <- function(x, k, alpha = 0.05) {
  ks <- sort(unique(k))
  groups <- lapply(ks, function(kk) list(k = kk, n = tabulate(x[k == kk] + 1, nbins = kk + 1)))
  crit <- qchisq(1 - alpha, df = sum(ks)) / 2
  # Implied lower bounds on cells with n > 0: n_x log(phat_x / f_x) <= crit + (N - n_x)
  # log(1 / (1 - phat_x)), since the other terms total at least (N - n_x) log((1 - phat_x)
  # / (1 - f_x)) >= -(N - n_x) log(1 / (1 - phat_x)) by the log-sum inequality.
  for (g in seq_along(groups)) {
    n <- groups[[g]]$n; N <- sum(n); ph <- n / N
    slack <- ifelse(ph < 1, (N - n) * -log1p(-ph), 0)
    groups[[g]]$floor <- ifelse(n > 0, ph * exp(-(crit + slack) / pmax(n, 1)), 0)
  }
  structure(list(groups = groups, crit = crit, alpha = alpha, x = x, k = k, cuts = new.env()), class = "lr_set")
}

# Bounds on E[h(theta) | X = x0, k0 runs] over all grid G whose count distributions lie
# in the LR set. Each LP is over a polytope containing the set, so its optimum is a valid
# (conservative) bound; we add a cut at the optimiser until it lies in the set (relative
# tolerance tol on the LR statistic), at which point the bound is attained.
lr_bounds <- function(x0, k0, lr, grid, tau, h = as.numeric(grid <= tau), rho = 0,
                      which = c("both", "upper", "lower"), tol = 1e-3, max_cuts = 200,
                      stop_above = Inf, max_keep = 150) {
  which <- match.arg(which)
  M <- length(grid)
  b0 <- drop(kernel_matrix(x0, k0, grid, rho))
  Bs <- lapply(lr$groups, function(g) kernel_matrix(0:g$k, rep(g$k, g$k + 1), grid, rho))
  B <- do.call(rbind, Bs)                       # all cells of all groups
  n <- unlist(lapply(lr$groups, `[[`, "n")); fl <- unlist(lapply(lr$groups, `[[`, "floor"))
  pos <- n > 0
  ph <- unlist(lapply(lr$groups, function(g) g$n / sum(g$n)))
  stat <- function(f) sum(n[pos] * log(ph[pos] / f[pos]))
  key <- paste0("rho", rho, "_M", M)
  if (is.null(lr$cuts[[key]])) {
    lr$cuts[[key]] <- list()
    fit <- fit_npmle(lr$x, lr$k, grid = grid, rho = rho)
    lr$cuts[[paste0(key, "_center")]] <- fit$w
  }
  center_w <- lr$cuts[[paste0(key, "_center")]]
  center <- drop(B %*% center_w)
  ratio <- function(w) sum(b0 * h * w) / sum(b0 * w)
  # The set contains no binomial (or beta-binomial) mixture when even the NPMLE fails it.
  if (stat(center) > lr$crit) return(list(lower = 0, upper = 1, converged = c(FALSE, FALSE)))
  base_A <- rbind(c(b0, 0), c(rep(1, M), -1), cbind(B[pos, , drop = FALSE], -fl[pos]))
  base_dir <- c("=", "=", rep(">=", sum(pos)))
  base_rhs <- c(1, 0, rep(0, sum(pos)))
  obj <- c(b0 * h, 0)
  # Each LP value bounds the optimum from outside; each boundary point is a feasible G
  # and bounds it from inside. Stop when the two agree to within gap_tol, or (for the
  # upper bound, when only the comparison with stop_above matters) as soon as either
  # side settles it. In the last case the returned upper value is a feasible lfdr above
  # stop_above, not the supremum.
  gap_tol <- 1e-3
  solve <- function(direction) {
    inner <- if (direction == "max") -Inf else Inf
    for (it in seq_len(max_cuts)) {
      cuts <- lr$cuts[[key]]
      A <- base_A; dirs <- base_dir; rhs <- base_rhs
      if (length(cuts)) {
        A <- rbind(A, do.call(rbind, lapply(cuts, function(cu) c(drop(cu$a %*% B), -cu$b))))
        dirs <- c(dirs, rep("<=", length(cuts))); rhs <- c(rhs, rep(0, length(cuts)))
      }
      s <- NULL
      for (sc in c(196, 4, 0)) {
        s <- lpSolve::lp(direction, obj, A, dirs, rhs, scale = sc)
        if (s$status == 0) break
      }
      if (s$status != 0) return(list(value = NA_real_, converged = FALSE))
      w <- s$solution[1:M] / s$solution[M + 1]
      f <- drop(B %*% w)
      if (all(f[pos] > 0) && stat(f) <= lr$crit * (1 + tol)) return(list(value = s$objval, converged = TRUE))
      if (direction == "max" && is.finite(stop_above) && s$objval <= stop_above) return(list(value = s$objval, converged = TRUE))
      # Boundary point on the segment center -> f (stat is convex along it), then the
      # tangent cut of the convex constraint sum n log(phat / f) <= crit there:
      #   sum_x (-n_x / f_x) f'_x <= crit - stat(f) - N.
      lo_l <- 0; hi_l <- 1
      for (b_it in 1:50) {
        mid <- (lo_l + hi_l) / 2; fm <- center + mid * (f - center)
        if (all(fm[pos] > 0) && stat(fm) <= lr$crit) lo_l <- mid else hi_l <- mid
      }
      wb <- center_w + lo_l * (w - center_w)
      rb <- ratio(wb)
      inner <- if (direction == "max") max(inner, rb) else min(inner, rb)
      if (abs(s$objval - inner) <= gap_tol) return(list(value = s$objval, converged = TRUE))
      if (direction == "max" && inner > stop_above) return(list(value = inner, converged = TRUE))
      f <- center + lo_l * (f - center)
      f <- pmax(f, fl * 0.5, 1e-300)
      a <- numeric(length(n)); a[pos] <- -n[pos] / f[pos]
      # Scale each cut to unit max coefficient; raw coefficients reach 1e7 when a cell
      # probability is tiny, which made lpSolve's dual simplex stall.
      sc_a <- max(abs(a))
      # Keep the most recent max_keep cuts so the LPs stay small; dropping a cut only
      # loosens the outer approximation, so every bound stays valid.
      cuts <- c(lr$cuts[[key]], list(list(a = a / sc_a, b = (lr$crit - stat(f) - sum(n)) / sc_a)))
      lr$cuts[[key]] <- utils::tail(cuts, max_keep)
    }
    list(value = s$objval, converged = FALSE)   # still a valid outer bound
  }
  hi <- if (which != "lower") solve("max") else list(value = NA_real_, converged = NA)
  lo <- if (which != "upper") solve("min") else list(value = NA_real_, converged = NA)
  list(lower = lo$value, upper = hi$value, converged = c(lo$converged, hi$converged))
}
