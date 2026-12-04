# Independent re-run of the simulation cells behind the headline claims, with fresh seeds
# and 5x the replicates (NREP, default 1000). Cells: those of Table 2 in the report
# (J = 200; separated / overlapping 40% reliable / mass near tau; k = 10, 30) and every
# cell of the primary design where the NPMLE threshold rule (tau = 0.9) or the NPMLE
# margin rule had FDR significantly above q = 0.1. Seeds 100000 * (9000 + id) + rep,
# disjoint from every other study. Each cell is compared with the original estimate:
# z = (new - original) / sqrt(se_new^2 + se_original^2).
source("R/load.R")
nrep <- as.integer(Sys.getenv("NREP", "1000"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
grid <- make_grid(taus = c(0.8, 0.85, 0.9, 0.95))
q <- 0.1; tau <- 0.9; tau_m <- 0.85
design <- primary_design()
oc <- read.csv("results/tables/operating_characteristics_all.csv")
oc <- oc[oc$id <= 1000 & oc$tau == tau & oc$q == q, ]
mr <- read.csv("results/tables/margin_rule_sim.csv")
flag_sharp <- oc$id[oc$rule == "npmle:threshold" & oc$FDR - 2 * oc$FDR_mcse > q]
flag_margin <- mr$id[mr$rule == "margin:npmle" & mr$FDR_margin - 2 * mr$FDR_margin_mcse > q]
table2 <- design$id[design$J == 200 & design$k %in% c("10", "30") &
                    design$G %in% c("separated_hi", "overlap_hi", "near_tau")]
ids <- sort(unique(c(table2, flag_sharp, flag_margin)))

one_cell <- function(id) {
  sc <- design[design$id == id, ]; G <- G_library[[sc$G]]
  reps <- do.call(rbind, lapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(9000 + id, r))
    d <- simulate_dataset(sc$J, sc$k, G); x <- d$x; k <- d$k; th <- d$theta
    fit <- fit_npmle(x, k, grid = grid)
    lf <- lfdr_npmle(fit, x, k, tau)
    U <- robust_lfdr_upper(x, k, cp_box_constraints(x, k, alpha = q / 2), grid, tau, stop_above = q / 2)
    m <- function(rej, err_tau) {
      R <- sum(rej)
      c(FDP = if (R) sum(rej & th <= err_tau) / R else 0, power = sum(rej & th > tau) / max(1, sum(th > tau)))
    }
    rules <- list("oracle:threshold" = m(oracle_lfdr(x, k, G, tau) <= q, tau),
                  "npmle:threshold" = m(lf <= q, tau),
                  "npmle:stepup" = m(reject_lfdr_stepup(lf, q), tau),
                  "robust_box:threshold" = m(U <= q / 2, tau),
                  "margin:npmle" = m(lfdr_npmle(fit, x, k, tau_m) <= q, tau_m))
    data.frame(rep = r, rule = names(rules), do.call(rbind, rules), row.names = NULL)
  }))
  do.call(rbind, lapply(split(reps, reps$rule), function(g)
    data.frame(id = id, G = sc$G, k = sc$k, J = sc$J, rule = g$rule[1], FDR_new = mean(g$FDP),
               FDR_new_mcse = sd(g$FDP) / sqrt(nrow(g)), power_new = mean(g$power),
               power_new_mcse = sd(g$power) / sqrt(nrow(g)), nrep = nrow(g), row.names = NULL)))
}
t0 <- Sys.time()
res <- parallel::mclapply(ids, function(id)
  tryCatch({ r <- one_cell(id); message("cell ", id, " done"); r },
           error = function(e) { message("cell ", id, ": ", conditionMessage(e)); NULL }),
  mc.cores = cores, mc.preschedule = FALSE)
out <- do.call(rbind, res)
# Attach the original estimates.
orig <- rbind(
  data.frame(id = oc$id, rule = oc$rule, FDR_orig = oc$FDR, FDR_orig_mcse = oc$FDR_mcse,
             power_orig = oc$power, power_orig_mcse = oc$power_mcse),
  data.frame(id = mr$id[mr$rule == "margin:npmle"], rule = "margin:npmle",
             FDR_orig = mr$FDR_margin[mr$rule == "margin:npmle"],
             FDR_orig_mcse = mr$FDR_margin_mcse[mr$rule == "margin:npmle"],
             power_orig = mr$power[mr$rule == "margin:npmle"], power_orig_mcse = NA))
out <- merge(out, orig, all.x = TRUE)
out$z_FDR <- (out$FDR_new - out$FDR_orig) / sqrt(out$FDR_new_mcse^2 + out$FDR_orig_mcse^2)
out$sig_above_q_new <- out$FDR_new - 2 * out$FDR_new_mcse > q
out$flagged_orig <- (out$rule == "npmle:threshold" & out$id %in% flag_sharp) |
                    (out$rule == "margin:npmle" & out$id %in% flag_margin)
write.csv(out, "results/tables/verify_headline.csv", row.names = FALSE)
cat(sprintf("Verification: %d cells x %d reps in %.1f min\n", length(ids), nrep,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
options(width = 160)
print(out[, c("id", "G", "k", "J", "rule", "FDR_orig", "FDR_new", "FDR_new_mcse", "z_FDR",
              "power_orig", "power_new", "flagged_orig", "sig_above_q_new")], digits = 3, row.names = FALSE)
cat("\n|z| > 2 in", sum(abs(out$z_FDR) > 2, na.rm = TRUE), "of", sum(!is.na(out$z_FDR)), "comparisons\n")
cat("Originally flagged cells still significantly above q:",
    sum(out$flagged_orig & out$sig_above_q_new), "of", sum(out$flagged_orig), "\n")
