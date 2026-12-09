# Larger, single-message versions of figures 13 and 14 for the slides, drawn from the
# tables written by 08_estimation_sim.R and 10_coverage_margin.R (no new computation).
# Colours: navy = posterior mean, red = the sharp "above 0.9?" question, amber = the
# 0.85 margin question. Method colours (figs 9 and 11) are not reused here.
suppressPackageStartupMessages(library(ggplot2))
navy <- "#1F2A44"; red <- "#c0392b"; amber <- "#eda100"
theme_slide <- theme_minimal(base_size = 18) +
  theme(legend.position = "bottom", panel.grid.minor = element_blank(),
        strip.text = element_text(face = "bold", size = 17), plot.title = element_blank())

# Identification: posterior mean vs lfdr, two contrasting G.
ident <- read.csv("results/tables/estimation_identification.csv")
ia <- ident[ident$x0 == ident$k & ident$G %in% c("separated_hi", "near_tau"), ]
lab_G <- c(separated_hi = "Reliable tasks well above 0.9", near_tau = "Many tasks near 0.9")
d1 <- rbind(data.frame(G = ia$G, k = ia$k, what = "Posterior mean", width = ia$postmean_width),
            data.frame(G = ia$G, k = ia$k, what = "Is it above 0.9? (lfdr)", width = ia$lfdr_width))
d1$G <- factor(lab_G[d1$G], levels = lab_G)
d1$what <- factor(d1$what, levels = c("Posterior mean", "Is it above 0.9? (lfdr)"))
p1 <- ggplot(d1, aes(k, width, colour = what)) +
  geom_line(linewidth = 1.4) + geom_point(size = 3.5) +
  facet_wrap(~G, nrow = 1) +
  scale_x_continuous(trans = "log2", breaks = c(2, 4, 8, 16)) +
  scale_y_continuous(limits = c(0, 1)) +
  scale_colour_manual(values = c(navy, red), name = NULL) +
  labs(x = "Runs per task (task succeeded every time)", y = "Range of possible answers") +
  theme_slide
ggsave("results/figures/figS1_identification_focus.png", p1, width = 10, height = 4.6, dpi = 150, bg = "white")

# Margin: one G (many tasks near 0.9), three questions.
m <- read.csv("results/tables/margin_identification.csv")
m <- m[m$G == "near_tau" & m$functional %in% c("Pr(theta <= 0.90 | X)", "Pr(theta <= 0.85 | X)", "E[theta | X]"), ]
lab_f <- c("Pr(theta <= 0.90 | X)" = "Above 0.9?", "Pr(theta <= 0.85 | X)" = "Not below 0.85? (margin)",
           "E[theta | X]" = "Posterior mean")
m$q <- factor(lab_f[m$functional], levels = lab_f)
m$kf <- factor(m$k)
p2 <- ggplot(m, aes(kf, width, fill = q)) +
  geom_col(position = position_dodge(width = 0.85), width = 0.8) +
  geom_text(aes(label = sprintf("%.2f", width)), position = position_dodge(width = 0.85),
            vjust = -0.35, size = 5.5, colour = navy) +
  scale_fill_manual(values = c(red, amber, navy), name = NULL) +
  scale_y_continuous(limits = c(0, 1.08), breaks = c(0, 0.25, 0.5, 0.75, 1)) +
  labs(x = "Runs per task (task succeeded every time)", y = "Range of possible answers") +
  theme_slide
ggsave("results/figures/figS2_margin_focus.png", p2, width = 10, height = 4.8, dpi = 150, bg = "white")
cat("Wrote figS1_identification_focus.png and figS2_margin_focus.png\n")
