# ASH-style conservative NPMLE across the full primary design (105 cells).
#
# Stephens (2017; Week 4) adds a Dirichlet penalty lambda0 = 10 on the null proportion so
# that ASH's lfdr is conservative. Here "null" is theta <= tau, and the penalty is
# (lambda0 - 1) log G([0, tau]) (fit_npmle(..., null_penalty = lambda0 - 1)). We compare
# its threshold rule with the plain NPMLE threshold rule and the oracle on the same
# replicates and seeds as 02_simulation.R (seed 100000 * id + rep), for tau in {0.8, 0.9},
# q = 0.1, and lambda0 in {4, 10}.
source("R/load.R")
nrep <- as.integer(Sys.getenv("NREP", "200"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
q <- 0.1; taus <- c(0.8, 0.9); lambdas <- c(4, 10)
grid <- make_grid()
design <- primary_design()

one_cell <- function(i) {
  sc <- design[i, ]; G <- G_library[[sc$G]]
  reps <- do.call(rbind, lapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(sc$id, r))
    d <- simulate_dataset(sc$J, sc$k, G)
    fit <- fit_npmle(d$x, d$k, grid = grid)
    do.call(rbind, lapply(taus, function(tau) {
      rules <- list(oracle = oracle_lfdr(d$x, d$k, G, tau) <= q,
                    npmle = lfdr_npmle(fit, d$x, d$k, tau) <= q)
      for (l in lambdas) {
        f <- fit_npmle(d$x, d$k, grid = grid, null_penalty = l - 1, penalty_tau = tau)
        rules[[paste0("npmle_ash", l)]] <- lfdr_npmle(f, d$x, d$k, tau) <= q
      }
      data.frame(rule = names(rules), tau = tau, rep = r,
                 do.call(rbind, lapply(rules, decision_metrics, theta = d$theta, tau = tau)))
    }))
  }))
  do.call(rbind, lapply(split(reps, list(reps$rule, reps$tau), drop = TRUE), function(g)
    data.frame(sc[c("id", "G", "k", "J")], rule = g$rule[1], tau = g$tau[1], q = q,
               FDR = mean(g$FDP), FDR_mcse = sd(g$FDP) / sqrt(nrow(g)),
               power = mean(g$power, na.rm = TRUE),
               power_mcse = sd(g$power, na.rm = TRUE) / sqrt(sum(!is.na(g$power))),
               mean_R = mean(g$R), nrep = nrow(g), row.names = NULL)))
}
t0 <- Sys.time()
res <- parallel::mclapply(seq_len(nrow(design)), function(i)
  tryCatch(one_cell(i), error = function(e) { message("cell ", i, ": ", conditionMessage(e)); NULL }),
  mc.cores = cores)
out <- do.call(rbind, res)
write.csv(out, "results/tables/ash_penalty_sim.csv", row.names = FALSE)
cat(sprintf("ASH-penalty simulation: %d of %d cells x %d reps in %.1f min\n",
            sum(!vapply(res, is.null, logical(1))), nrow(design), nrep,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
s <- do.call(rbind, lapply(split(out, list(out$rule, out$tau)), function(g)
  data.frame(rule = g$rule[1], tau = g$tau[1], max_FDR = max(g$FDR),
             cells_FDR_sig_above_q = sum(g$FDR - 2 * g$FDR_mcse > q),
             mean_power = mean(g$power, na.rm = TRUE))))
print(s, digits = 3, row.names = FALSE)
