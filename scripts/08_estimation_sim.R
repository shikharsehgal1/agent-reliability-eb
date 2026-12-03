# Simulation for task-level ESTIMATION of theta_i (complements 02_simulation.R, which
# studies testing theta_i <= tau).
#
# (1) Mean squared error of each estimator of theta_i, relative to the oracle posterior
#     mean E[theta_i | X_i] under the true G (the smallest MSE any rule can achieve).
#     J = 165 tasks (the size of tau-bench), k in {2, 4, 8, 16}, the seven G shapes.
# (2) Identification: at the population level (true marginal known), the range of the
#     posterior mean E[theta | X = x0] over all G with the same count distribution,
#     compared with the same range for lfdr(x0) = Pr(theta <= tau | X = x0).
source("R/load.R")
suppressPackageStartupMessages(library(ggplot2))
nrep <- as.integer(Sys.getenv("NREP", "200"))
cores <- as.integer(Sys.getenv("CORES", max(1, parallel::detectCores() - 1)))
J <- 165; ks <- c(2, 4, 8, 16)
grid <- make_grid()
design <- expand.grid(G = names(G_library), k = ks, stringsAsFactors = FALSE)
design$id <- 2000 + seq_len(nrow(design))
est_names <- c("mle", "unpooled", "betabinom", "npmle", "oracle")

one_cell <- function(i) {
  sc <- design[i, ]; G <- G_library[[sc$G]]
  out <- t(vapply(seq_len(nrep), function(r) {
    set.seed(scenario_seed(sc$id, r))
    d <- simulate_dataset(J, as.character(sc$k), G)
    e <- estimate_theta(d$x, d$k, grid)
    e$oracle <- oracle_post_moment(d$x, d$k, G)
    vapply(est_names, function(m) mean((e[[m]] - d$theta)^2), 0)
  }, numeric(length(est_names))))
  data.frame(G = sc$G, k = sc$k, method = est_names,
             mse = colMeans(out), mse_mcse = apply(out, 2, sd) / sqrt(nrep),
             rel_oracle = colMeans(out) / mean(out[, "oracle"]),
             # paired: replicate-level ratio is noisy; use MCSE of the difference
             diff_oracle_mcse = apply(out - out[, "oracle"], 2, sd) / sqrt(nrep),
             nrep = nrep, row.names = NULL)
}
# Cached like 02_simulation.R: delete the two CSVs (or set RERUN=1) after changing code in R/.
mse_file <- "results/tables/estimation_mse.csv"
ident_file <- "results/tables/estimation_identification.csv"
cached <- file.exists(mse_file) && file.exists(ident_file) && Sys.getenv("RERUN") == "" &&
  all(read.csv(mse_file)$nrep == nrep)
if (cached) {
  cat("Using cached", mse_file, "and", ident_file, "\n")
  mse <- read.csv(mse_file); ident <- read.csv(ident_file)
} else {
t0 <- Sys.time()
mse <- do.call(rbind, parallel::mclapply(seq_len(nrow(design)), one_cell, mc.cores = cores))
cat(sprintf("Estimation simulation: %d cells x %d reps in %.1f min\n", nrow(design), nrep,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))

ident <- do.call(rbind, lapply(names(G_library), function(g) {
  G <- G_library[[g]]
  do.call(rbind, lapply(ks, function(k) {
    con <- marginal_constraints(setNames(list(oracle_marginal(k, G)), k))
    do.call(rbind, lapply(unique(c(k, k - 1, k / 2)), function(x0) {
      pm <- lfdr_bounds(x0, k, con, grid, main_tau, h = grid)
      lf <- lfdr_bounds(x0, k, con, grid, main_tau)
      data.frame(G = g, k = k, x0 = x0,
                 postmean_true = oracle_post_moment(x0, k, G),
                 postmean_lower = pm$lower, postmean_upper = pm$upper,
                 lfdr_true = oracle_lfdr(x0, k, G, main_tau),
                 lfdr_lower = lf$lower, lfdr_upper = lf$upper)
    }))
  }))
}))
ident$postmean_width <- ident$postmean_upper - ident$postmean_lower
ident$lfdr_width <- ident$lfdr_upper - ident$lfdr_lower

write.csv(mse, mse_file, row.names = FALSE)
write.csv(ident, ident_file, row.names = FALSE)
}
print(reshape(mse[, c("G", "k", "method", "rel_oracle")], idvar = c("G", "k"),
              timevar = "method", direction = "wide"), digits = 3, row.names = FALSE)
print(ident[, c("G", "k", "x0", "postmean_width", "lfdr_width")], digits = 3, row.names = FALSE)

# ---- Figures ------------------------------------------------------------------------
theme_set(theme_minimal(base_size = 10) +
            theme(panel.grid.minor = element_blank(), legend.position = "bottom",
                  plot.caption = element_text(hjust = 0, size = 8), plot.title.position = "plot"))
G_lab <- setNames(vapply(G_library, `[[`, "", "label"), names(G_library))
meth_lab <- c(mle = "Raw rate x/k (MLE)", unpooled = "Unpooled Beta(1,1)",
              betabinom = "Beta-binomial EB", npmle = "NPMLE EB")
meth_col <- c("Raw rate x/k (MLE)" = "#52514e", "Unpooled Beta(1,1)" = "#1baf7a",
              "Beta-binomial EB" = "#eb6834", "NPMLE EB" = "#2a78d6")
pm <- mse[mse$method != "oracle", ]
pm$method_lab <- factor(meth_lab[pm$method], levels = meth_lab)
pm$G_lab <- factor(G_lab[pm$G], levels = G_lab)
p12 <- ggplot(pm, aes(k, rel_oracle, colour = method_lab)) +
  geom_hline(yintercept = 1, colour = "grey60") +
  geom_line(linewidth = 0.7) + geom_point(size = 1.8) +
  facet_wrap(~G_lab, nrow = 2) +
  scale_x_continuous(trans = "log2", breaks = ks) +
  scale_y_continuous(trans = "log10", breaks = c(1, 1.5, 2, 3, 5, 10)) +
  scale_colour_manual(values = meth_col, name = NULL) +
  labs(x = "Runs per task k", y = "MSE / oracle MSE (log scale)",
       title = "Estimating each task's success probability: error relative to the oracle posterior mean",
       caption = sprintf("J = %d tasks, %d replicates per cell. 1 = as good as knowing the true G.", J, nrep))
ggsave("results/figures/fig12_estimation_mse.png", p12, width = 10, height = 5.2, dpi = 150, bg = "white")

ia <- ident[ident$x0 == ident$k, ]
ia_long <- rbind(data.frame(G = ia$G, k = ia$k, what = "Posterior mean E[theta | X = k]", width = ia$postmean_width),
                 data.frame(G = ia$G, k = ia$k, what = "lfdr = Pr(theta <= 0.9 | X = k)", width = ia$lfdr_width))
ia_long$G_lab <- factor(G_lab[ia_long$G], levels = G_lab)
ia_long$what <- factor(ia_long$what, levels = c("Posterior mean E[theta | X = k]", "lfdr = Pr(theta <= 0.9 | X = k)"))
p13 <- ggplot(ia_long, aes(k, width, colour = what)) +
  geom_line(linewidth = 0.7) + geom_point(size = 1.8) +
  facet_wrap(~G_lab, nrow = 2) +
  scale_x_continuous(trans = "log2", breaks = ks) +
  scale_colour_manual(values = c("#2a78d6", "#eb6834"), name = NULL) +
  labs(x = "Runs per task k", y = "Width of identified set",
       title = "Same count distribution, different G: how much can the answer change? (all-success task, x = k)",
       caption = "Width = max - min over all G (on a grid) that reproduce the true count distribution exactly.")
ggsave("results/figures/fig13_identification_postmean_vs_lfdr.png", p13, width = 10, height = 5.2, dpi = 150, bg = "white")
