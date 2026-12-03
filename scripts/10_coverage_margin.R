# (1) Coverage of the lfdr intervals at EVERY count x0 = 0..k (the main simulation
#     checked only x0 = k and k - 1): the identified set at the fitted NPMLE marginal (A),
#     the Clopper-Pearson-box interval (B, CP) and the DKW-band interval (B, DKW), all at
#     95%. Seven G shapes, k in {5, 10}, J = 200, NREP replicates (default 100).
# (2) Margin hypotheses. lfdr at a sharp threshold is not identified because it depends
#     on how G splits mass just below vs just above tau. Week 5 showed lfdr under the
#     zero assumption is really Pr(|theta| small | z); in the same spirit we compare the
#     identified sets (population level) of
#        Pr(theta <= tau | X),  Pr(theta <= tau - delta | X) for delta = 0.05, 0.10,
#        E[(tau - theta)_+ | X] (expected shortfall below tau), and E[theta | X].
# (3) From the main simulation: how much of the NPMLE rule's excess FDR comes from
#     near misses (theta in (tau - 0.05, tau]) rather than serious errors.
source("R/load.R")
suppressPackageStartupMessages(library(ggplot2))
nrep <- as.integer(Sys.getenv("NREP", "100"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
grid <- make_grid()
tau <- main_tau

# ---- (1) coverage at every count ------------------------------------------------------
design <- expand.grid(G = names(G_library), k = c(5, 10), stringsAsFactors = FALSE)
design$id <- 4000 + seq_len(nrow(design))
cov_cell <- function(i) {
  sc <- design[i, ]; G <- G_library[[sc$G]]; k0 <- sc$k
  do.call(rbind, lapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(sc$id, r))
    d <- simulate_dataset(200, as.character(k0), G)
    fit <- fit_npmle(d$x, d$k, grid = grid)
    cons <- list(A = marginal_constraints(setNames(list(npmle_marginal(fit, k0)), k0)),
                 B_cp = cp_box_constraints(d$x, d$k, 0.05),
                 B_dkw = dkw_constraints(d$x, d$k, 0.05))
    do.call(rbind, lapply(0:k0, function(x0) {
      truth <- oracle_lfdr(x0, k0, G, tau)
      do.call(rbind, lapply(names(cons), function(nm) {
        b <- lfdr_bounds(x0, k0, cons[[nm]], grid, tau)
        data.frame(G = sc$G, k = k0, x0 = x0, interval = nm, rep = r,
                   covered = if (is.na(b$lower) || is.na(b$upper)) NA else
                     b$lower - 1e-6 <= truth && truth <= b$upper + 1e-6,
                   width = b$upper - b$lower)
      }))
    }))
  }))
}
t0 <- Sys.time()
cov_raw <- do.call(rbind, parallel::mclapply(seq_len(nrow(design)), cov_cell, mc.cores = cores))
coverage <- do.call(rbind, lapply(split(cov_raw, list(cov_raw$G, cov_raw$k, cov_raw$x0, cov_raw$interval), drop = TRUE), function(g)
  data.frame(G = g$G[1], k = g$k[1], x0 = g$x0[1], interval = g$interval[1],
             coverage = mean(g$covered, na.rm = TRUE), n = sum(!is.na(g$covered)),
             lp_failures = sum(is.na(g$covered)), mean_width = mean(g$width, na.rm = TRUE))))
coverage <- coverage[order(coverage$interval, coverage$G, coverage$k, coverage$x0), ]
write.csv(coverage, "results/tables/interval_coverage_all_counts.csv", row.names = FALSE)
cat(sprintf("Coverage at every count: %d cells x %d reps in %.1f min\n", nrow(design), nrep,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
summ <- aggregate(cbind(coverage, mean_width) ~ interval + k, coverage, function(v) c(min = min(v), mean = mean(v)))
print(summ, digits = 3)

# ---- (2) margin hypotheses: population identified sets ----------------------------------
functionals <- list(
  "Pr(theta <= 0.90 | X)" = function(g) as.numeric(g <= tau),
  "Pr(theta <= 0.85 | X)" = function(g) as.numeric(g <= tau - 0.05),
  "Pr(theta <= 0.80 | X)" = function(g) as.numeric(g <= tau - 0.10),
  "E[(0.9 - theta)+ | X]" = function(g) pmax(tau - g, 0),
  "E[theta | X]" = function(g) g)
margin <- do.call(rbind, lapply(names(G_library), function(gn) {
  G <- G_library[[gn]]
  do.call(rbind, lapply(c(4, 8, 16), function(k0) {
    con <- marginal_constraints(setNames(list(oracle_marginal(k0, G)), k0))
    do.call(rbind, lapply(names(functionals), function(fn) {
      b <- lfdr_bounds(k0, k0, con, grid, tau, h = functionals[[fn]](grid))
      data.frame(G = gn, k = k0, x0 = k0, functional = fn, lower = b$lower, upper = b$upper,
                 width = b$upper - b$lower)
    }))
  }))
}))
write.csv(margin, "results/tables/margin_identification.csv", row.names = FALSE)
print(aggregate(width ~ functional + k, margin, max), digits = 3)

# ---- (3) near misses vs serious errors in the main simulation ---------------------------
oc <- read.csv("results/tables/operating_characteristics_all.csv")
oc <- oc[oc$id <= 1000 & oc$tau == tau & oc$q == main_q & oc$rule %in% c("npmle:threshold", "npmle:stepup", "betabinom:threshold"), ]
# Ratio-of-means error rates (pooled over replicates): all false calls vs false calls with
# theta <= tau - 0.05.
oc$mFDR_serious <- ifelse(oc$mean_R > 0, oc$mFDR - oc$near_false_per_rep / oc$mean_R, 0)
near <- do.call(rbind, lapply(split(oc, oc$rule), function(g)
  data.frame(rule = g$rule[1], cells = nrow(g),
             cells_mFDR_above_q = sum(g$mFDR > main_q),
             cells_serious_above_q = sum(g$mFDR_serious > main_q),
             max_mFDR = max(g$mFDR), max_serious = max(g$mFDR_serious),
             median_share_near = median(ifelse(g$mFDR > 0, 1 - g$mFDR_serious / g$mFDR, NA), na.rm = TRUE))))
write.csv(near, "results/tables/near_miss_decomposition.csv", row.names = FALSE)
print(near, digits = 3)

# ---- Figure 14: margin identification ------------------------------------------------
theme_set(theme_minimal(base_size = 10) +
            theme(panel.grid.minor = element_blank(), legend.position = "bottom",
                  plot.caption = element_text(hjust = 0, size = 8), plot.title.position = "plot"))
G_lab <- setNames(vapply(G_library, `[[`, "", "label"), names(G_library))
margin$G_lab <- factor(G_lab[margin$G], levels = G_lab)
margin$functional <- factor(margin$functional, levels = names(functionals))
p14 <- ggplot(margin, aes(factor(k), width, fill = functional)) +
  geom_col(position = position_dodge(width = 0.8), width = 0.75) +
  facet_wrap(~G_lab, nrow = 2) +
  scale_fill_manual(values = c("#eb6834", "#eda100", "#e87ba4", "#6250d6", "#2a78d6"), name = NULL) +
  labs(x = "Runs per task k (task succeeded in all k runs)", y = "Width of identified set",
       title = "Which questions do k runs answer? Sharp thresholds are not identified; smooth summaries are",
       caption = "Width = max - min over all G (on a grid) with the true count distribution. E[(0.9 - theta)+ | X] is the expected shortfall below 0.9.") +
  guides(fill = guide_legend(nrow = 2))
ggsave("results/figures/fig14_margin_identification.png", p14, width = 10, height = 5.4, dpi = 150, bg = "white")
