# Adaptive designs: spend extra runs on the tasks whose reliability is most uncertain.
#
# Budget: 8 runs per task on average (8J runs). Designs, with common random numbers
# (each task has one stream of runs, and every design uses a prefix of it):
#   uniform8      every task gets 8 runs;
#   adapt_half    4 runs each, then 8 more for the J/2 tasks with the largest
#                 p (1 - p), p = Pr(theta > 0.9 | X) under the stage-1 NPMLE;
#   adapt_quarter 4 runs each, then 16 more for the J/4 most uncertain tasks.
#
# Inference after adaptive sampling. The second-stage allocation depends only on observed
# data, so it is ignorable for the likelihood: the binomial NPMLE on all runs (with
# unequal k_i) and the oracle posterior given (x_i, k_i) are still correct. Assumption A3
# fails, so the group-wise count distributions are no longer draws from f_k under G,
# and a confidence set built from them is not valid. The guaranteed rule therefore builds
# its likelihood-ratio set from the stage-1 counts only (an unselected sample of k = 4
# runs per task) and bounds the lfdr of each task's final count over that set.
#
# Rules: oracle lfdr <= q, NPMLE lfdr <= q, NPMLE margin rule Pr(theta <= 0.85 | X) <= q,
# Beta-binomial lfdr <= q, exact binomial test + BH, box-robust LR (alpha = q/4).
# Estimation: MSE of the NPMLE and oracle posterior means and of the raw rate.
# J = 200, four G, tau = 0.9, q = 0.1, NREP replicates (default 200), ids 6001...
source("R/load.R")
nrep <- as.integer(Sys.getenv("NREP", "200"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
grid <- make_grid(taus = c(0.8, 0.85, 0.9, 0.95))
J <- 200; q <- 0.1; tau <- 0.9; tau_m <- 0.85; box_share <- 0.25
Gs <- c("beta_single", "separated_hi", "overlap_hi", "near_tau")
design <- data.frame(G = Gs, id = 6000 + seq_along(Gs), stringsAsFactors = FALSE)

allocate <- function(x1, k1, extra_each, n_sel) {
  fit1 <- fit_npmle(x1, rep(k1, length(x1)), grid = grid)
  p <- 1 - lfdr_npmle(fit1, x1, rep(k1, length(x1)), tau)
  sel <- order(-p * (1 - p), runif(length(x1)))[seq_len(n_sel)]   # random tie-break
  add <- integer(length(x1)); add[sel] <- extra_each
  add
}

rules_for <- function(x, k, theta, G, robust_x, robust_k) {
  fit <- fit_npmle(x, k, grid = grid); bb <- fit_betabinom(x, k)
  lr <- lr_set(robust_x, robust_k, alpha = box_share * q)
  U <- robust_lfdr_upper(x, k, lr, grid, tau, stop_above = (1 - box_share) * q)
  Um <- robust_lfdr_upper(x, k, lr, grid, tau_m, stop_above = (1 - box_share) * q)
  sharp <- list(oracle = oracle_lfdr(x, k, G, tau) <= q, npmle = lfdr_npmle(fit, x, k, tau) <= q,
                betabinom = lfdr_betabinom(bb, x, k, tau) <= q,
                binom_test_BH = reject_bh(pval_exact_binom(x, k, tau), q),
                robust_lr = U <= (1 - box_share) * q)
  margin <- list(oracle = oracle_lfdr(x, k, G, tau_m) <= q, npmle = lfdr_npmle(fit, x, k, tau_m) <= q,
                 robust_lr = Um <= (1 - box_share) * q)
  m <- function(rej, err_tau) {
    null <- theta <= err_tau; R <- sum(rej)
    c(FDP = if (R) sum(rej & null) / R else 0, power = sum(rej & theta > tau) / max(1, sum(theta > tau)), R = R)
  }
  est <- c(mse_npmle = mean((post_moment_npmle(fit, x, k) - theta)^2),
           mse_oracle = mean((oracle_post_moment(x, k, G) - theta)^2),
           mse_raw = mean((x / k - theta)^2))
  rbind(data.frame(question = "sharp", rule = names(sharp), t(vapply(sharp, m, numeric(3), err_tau = tau))),
        data.frame(question = "margin", rule = names(margin), t(vapply(margin, m, numeric(3), err_tau = tau_m))),
        data.frame(question = "estimation", rule = names(est), FDP = NA, power = NA, R = unname(est)))
}

one_cell <- function(i) {
  sc <- design[i, ]; G <- G_library[[sc$G]]
  reps <- do.call(rbind, lapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(sc$id, r))
    theta <- r_mix(J, G)
    runs <- matrix(rbinom(J * 20, 1, rep(theta, 20)), J, 20)   # one run stream per task
    x1 <- rowSums(runs[, 1:4]); k1 <- rep(4L, J)
    out <- list()
    out$uniform8 <- rules_for(rowSums(runs[, 1:8]), rep(8L, J), theta, G,
                              rowSums(runs[, 1:8]), rep(8L, J))
    for (d in list(c("adapt_half", 8, J / 2), c("adapt_quarter", 16, J / 4))) {
      add <- allocate(x1, 4, as.integer(d[2]), as.integer(d[3]))
      k <- k1 + add
      x <- vapply(seq_len(J), function(j) sum(runs[j, seq_len(k[j])]), 0)
      out[[d[1]]] <- rules_for(x, k, theta, G, x1, k1)
    }
    do.call(rbind, lapply(names(out), function(nm) data.frame(design = nm, rep = r, out[[nm]])))
  }))
  do.call(rbind, lapply(split(reps, list(reps$design, reps$question, reps$rule), drop = TRUE), function(g)
    data.frame(sc["G"], design = g$design[1], question = g$question[1], rule = g$rule[1],
               FDR = mean(g$FDP), FDR_mcse = sd(g$FDP) / sqrt(nrow(g)),
               power = mean(g$power), power_mcse = sd(g$power) / sqrt(nrow(g)),
               mean_R = mean(g$R), R_mcse = sd(g$R) / sqrt(nrow(g)), nrep = nrow(g), row.names = NULL)))
}

t0 <- Sys.time()
res <- parallel::mclapply(seq_len(nrow(design)), function(i)
  tryCatch({ r <- one_cell(i); message("cell ", i, " done"); r },
           error = function(e) { message("cell ", i, ": ", conditionMessage(e)); NULL }),
  mc.cores = cores, mc.preschedule = FALSE)
failed <- vapply(res, is.null, logical(1))
if (any(failed)) message("FAILED cells: ", paste(which(failed), collapse = ", "))
out <- do.call(rbind, res)
write.csv(out, "results/tables/adaptive_design_sim.csv", row.names = FALSE)
cat(sprintf("Adaptive-design simulation: %d of %d cells x %d reps in %.1f min\n", sum(!failed), nrow(design),
            nrep, as.numeric(difftime(Sys.time(), t0, units = "mins"))))
o <- out; o$val <- ifelse(o$question == "estimation", sprintf("%.4f", o$mean_R), sprintf("%.3f/%.2f", o$FDR, o$power))
w <- reshape(o[, c("G", "question", "rule", "design", "val")], idvar = c("G", "question", "rule"),
             timevar = "design", direction = "wide")
options(width = 160); print(w[order(w$question, w$rule, w$G), ], row.names = FALSE)
