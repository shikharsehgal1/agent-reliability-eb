# Decision rules. A "discovery" (rejection of H_i: theta_i <= tau) means the
# task is declared reliable.

# Exact one-sided binomial p-value for H_i: theta_i <= tau, evaluated at the
# least-favourable null theta_i = tau: Pr(Bin(k_i, tau) >= x_i). Valid (super-uniform)
# for every theta_i <= tau because the binomial family is stochastically increasing.
pval_exact_binom <- function(x, k, tau) pbinom(x - 1, k, tau, lower.tail = FALSE)

# Benjamini-Hochberg step-up at level q. Under independence (or PRDS) of the
# null p-values, FDR <= q * m0 / m.
reject_bh <- function(p, q) {
  m <- length(p)
  o <- order(p)
  ok <- which(p[o] <= q * seq_len(m) / m)
  rej <- logical(m)
  if (length(ok)) rej[o[seq_len(max(ok))]] <- TRUE
  rej
}

# Benjamini-Yekutieli: BH at q / sum(1/i). Controls FDR under arbitrary dependence.
reject_by <- function(p, q) reject_bh(p, q / sum(1 / seq_along(p)))

# Threshold rule: declare reliable when the (estimated) posterior null probability
# is at most q. Each individual call has posterior error probability <= q *if* the
# lfdr is correct; it is not a frequentist FDR guarantee.
reject_lfdr_threshold <- function(lfdr, q) lfdr <= q

# Box-robust rule with a frequentist guarantee. Build a (1 - q/2) confidence box for
# the marginal pmf, take U_i = the largest lfdr(x_i, k_i; G) over every G consistent
# with the box, and call task i reliable when U_i <= q/2 (or use the step-up rule on
# U at level q/2). On the event that the box covers the true marginal, every call has
# true lfdr <= U_i, so E[V / R | X] = sum_called lfdr_i / R <= q/2. The box fails with
# probability <= q/2, where FDP <= 1. Hence FDR <= q under the model
# (theta_i iid ~ G, independent binomial runs, k_i independent of theta_i), for ANY
# G. No assumption about the shape of G and no consistency of an estimator is needed.
# Caveats: G is restricted to a fine grid (an inner approximation of the sup), and the
# guarantee is for FDR averaged over theta ~ G, not conditional on fixed theta's.
#
# The split of q is a choice: any box level alpha = s * q with threshold (1 - s) * q gives
# FDR <= alpha + (1 - s) q = q by the same argument (box_share = s, default 1/2). The box
# can be the Clopper-Pearson cell box, the DKW band on the CDF (box = "dkw"), or the
# likelihood-ratio set (box = "lr", asymptotic coverage). rho > 0 uses the beta-binomial
# kernel for correlated runs (then the guarantee holds under that model with that rho).
reject_robust <- function(x, k, q, tau, grid, rule = c("threshold", "stepup"),
                          box_share = 0.5, box = c("cp", "dkw", "lr"), rho = 0) {
  rule <- match.arg(rule); box <- match.arg(box)
  alpha <- box_share * q; cut <- (1 - box_share) * q
  con <- switch(box, cp = cp_box_constraints(x, k, alpha = alpha),
                dkw = dkw_constraints(x, k, alpha = alpha), lr = lr_set(x, k, alpha = alpha))
  # For the threshold rule only U_i <= cut matters; for step-up, values above the
  # stopping point are set to 1, which can only lose power.
  U <- robust_lfdr_upper(x, k, con, grid, tau, stop_above = cut, rho = rho)
  if (rule == "threshold") U <= cut else reject_lfdr_stepup(U, cut)
}

# Support-line procedure (Soloff, Xiang and Fithian, 2024; Week 7): reject the R*
# smallest p-values, R* = argmax_k (k q / m - p_(k)) with p_(0) = 0. Controls the
# boundary FDR (the chance the least promising rejection is null) at pi0 * q for
# independent uniform null p-values; with discrete super-uniform p-values it is
# conservative. It always rejects a subset of BH.
reject_support_line <- function(p, q) {
  m <- length(p); o <- order(p)
  z <- c(0, seq_len(m) * q / m - p[o])
  R <- which.max(z) - 1
  rej <- logical(m)
  if (R > 0) rej[o[seq_len(R)]] <- TRUE
  rej
}

# Step-up rule: reject the largest set of smallest lfdr values whose average is <= q.
# If the lfdr values are correct, the posterior expected FDP of that set is <= q.
reject_lfdr_stepup <- function(lfdr, q) {
  o <- order(lfdr)
  ok <- which(cumsum(lfdr[o]) / seq_along(o) <= q)
  rej <- logical(length(lfdr))
  if (length(ok)) rej[o[seq_len(max(ok))]] <- TRUE
  rej
}
