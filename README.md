# Empirical-Bayes reliability testing for stochastic AI-agent tasks

STAT 27855 course project (empirical Bayes, local false discovery rates, multiple
testing). Written in R. Simulation study plus 16 public model-by-domain datasets
(tau-bench and tau^2-bench; 6 models, 1,442 task-model pairs).

## Research question

A benchmark has *J* tasks. Task *i* is run *k_i* times and each run succeeds or
fails. With only a few runs per task:

1. How well can each task's success probability be estimated, and does
   empirical-Bayes shrinkage beat the raw success rate? (Main real-data analysis.)
2. Can empirical-Bayes borrowing across tasks improve decisions about which tasks
   meet a prespecified reliability threshold?
3. How misleading is a plug-in local false discovery rate when the mixing
   distribution is not identified by the available run counts?

## Model and notation

For tasks *i = 1, ..., J*:

    theta_i  iid ~ G on [0, 1]
    X_i | theta_i ~ Binomial(k_i, theta_i), independent across tasks
    H_i  : theta_i <= tau   (task is NOT reliable)
    H_i^A: theta_i >  tau   (task is reliable)

    lfdr_i = lfdr(x_i, k_i; G) = int_[0,tau] Bin(x_i; k_i, p) dG(p) / int_[0,1] Bin(x_i; k_i, p) dG(p)

**Two thresholds, two meanings.** `tau` (main value 0.90) is the *reliability
threshold*: the per-run success probability a task must exceed. `q` (main value
0.10) is the *decision threshold*: the cutoff on lfdr (or the BH/BY level) for
declaring a task reliable. Sensitivity: tau in {0.80, 0.90, 0.95}, q in {0.05, 0.10, 0.20}.

A "discovery" means rejecting H_i, i.e. *calling the task reliable*.

The primary analysis uses one binary success criterion per task. Multiple criteria
from the same run are not analysed; they are not independent and treating them as
such would overstate the evidence.

### Assumptions, stated once

* **A1 (exchangeable tasks).** theta_i iid from one G. On a real benchmark the
  tasks are a fixed, curated set; this is a working model, not a sampling fact.
* **A2 (independent runs).** Given theta_i, the k_i runs are independent
  Bernoulli(theta_i). Violated by caching, shared seeds, or correlated infrastructure
  failures (stress case `within_corr`).
* **A3 (independent tasks).** X_i independent across tasks given theta. Violated by
  near-duplicate tasks (stress case `clustered`) or by run-batch effects.
* **A4 (non-informative budgets).** k_i is independent of theta_i. Violated if
  extra runs are spent on tasks that looked borderline.

## The identification problem

For fixed *k*, the marginal of X has k + 1 cell probabilities that depend on G only
through its first k moments. Different G with the same first k moments produce
*exactly the same distribution of observable counts* but can give very different
`Pr(theta <= tau | X = x)`. No amount of data on J (more tasks) fixes this; only
more runs per task do.

The project separates two kinds of uncertainty, which must not be conflated:

| | What it is | What it is not |
|---|---|---|
| **(A) Identified set** | `[inf, sup]` of lfdr(x0, k0; G) over all G (on a fine grid) whose marginal *equals* a given marginal: the true one (population calculation) or the fitted NPMLE marginal (plug-in) | **Not a confidence interval.** It treats the marginal as known. |
| **(B) Inferential interval** | Union of identified sets over a simultaneous 95% confidence box for the marginal (Bonferroni over Clopper-Pearson intervals of the cell frequencies) | Coverage holds if the box covers the true marginal (prob. >= 0.95 under A1-A4), up to grid discretisation. This is the F-localization idea of Ignatiadis & Wager (2022) applied to binomial counts; it is not new here. |

Both are linear-fractional programs over grid weights, solved as LPs after the
Charnes-Cooper transform (`R/bounds.R`).

## Methods compared

| Method | Estimate of Pr(theta_i <= tau \| data) | Decision rule | What the rule means / assumes |
|---|---|---|---|
| Oracle lfdr | true G (simulation only) | lfdr <= q; also step-up | Benchmark. Each call has posterior null prob <= q under the true model. |
| NPMLE EB plug-in | G-hat = Kiefer-Wolfowitz NPMLE on a grid (log-barrier interior point with certified KKT gap; EM/SQUAREM alternative) | lfdr-hat <= q; also step-up | A1-A4 plus "G-hat is close enough to G for this functional", which fails when G is not identified. No frequentist FDR guarantee. |
| Beta-binomial EB | G-hat = Beta(a, b), maximum marginal likelihood, box-constrained, boundary fits flagged | lfdr-hat <= q; also step-up | A1-A4 plus G is Beta. Misspecified for mixtures. |
| Unpooled Bayes | fixed Beta(1, 1) prior for every task; nothing estimated | posterior null prob <= q | A2 plus the prior. No borrowing across tasks. (A prior cannot be fitted from one task's single count.) |
| Exact test + BH | one-sided p_i = Pr(Bin(k_i, tau) >= x_i), least-favourable null theta_i = tau | BH at level q | Valid p-values under A2. BH controls FDR <= q under A3 (independence) or PRDS. |
| Exact test + BY | same p-values | BY at level q | FDR <= q under arbitrary dependence across tasks. Conservative. |
| Box-robust lfdr | U_i = max lfdr(x_i, k_i; G) over all G whose marginal lies in a (1 - q/2) Clopper-Pearson box | U_i <= q/2 (also step-up) | FDR <= q for **any** G under A1-A4 (box fails w.p. <= q/2; otherwise every call has lfdr <= q/2). Averaged over theta ~ G, not conditional on fixed theta. |

"Step-up" = reject the largest set of smallest lfdr values whose mean is <= q, which
targets posterior expected FDP <= q *if the lfdr values are correct*. Neither lfdr
rule controls the frequentist FDR when G-hat is wrong; that is the point of the
simulation.

## Reproducing

Requires R >= 4.3 (developed on R 4.5.2, macOS). From this directory:

```sh
Rscript scripts/install_deps.R   # lpSolve, testthat (+ ggplot2 if missing) into ./.Rlib
sh scripts/fetch_tau_bench.sh    # optional: public tau-bench and tau^2-bench data, pinned commits
Rscript scripts/run_all.R        # tests, examples, simulation, sensitivity, figures
```

`run_all.R` runs, in order: `tests/run_tests.R`, `scripts/01_examples.R`,
`02_simulation.R` (117 scenarios x 200 replicates; ~30 min on 9 cores; cached per
scenario in `results/raw/`), `03_grid_sensitivity.R`, `04_stability.R`,
`06_tau_bench.R` and `07_tau_bench_estimation.R` (if the data were fetched),
`08_estimation_sim.R` (~12 min; cached in `results/tables/estimation_*.csv`, set
`RERUN=1` to recompute), `05_figures_tables.R`. Three follow-up studies are run
separately because they take long: `09_followups_sim.R` (dependence at k = 30, the
q split and DKW band of the box-robust rule, ASH-style penalty, support line; ~65 min),
`10_coverage_margin.R` (interval coverage at every count, margin identification,
near-miss decomposition, figure 14; ~6 min) and `11_ash_penalty_sim.R` (ASH-style
conservative NPMLE on the full 105-cell design), `12_lr_dependence_sim.R`
(likelihood-ratio confidence set and the correlated-runs model; ~50 min),
`13_margin_rule_sim.R` (margin rule Pr(theta <= 0.85 | X) <= q on the 105-cell design;
~90 min) and `14_tau_bench_followups.R` (tau-bench calls at 0.9 and 0.85, held-out
check of margin calls, sensitivity to the run correlation rho). `run_all.R` runs them
when `FOLLOWUPS=1`, together with `15_adaptive_design_sim.R` (two-stage adaptive
allocation of runs; ~11 min), `16_tau_bench_adaptive.R` (adaptive allocation on Sonnet's
8 runs, with a task bootstrap), `17_calibrated_sim.R` (simulation whose true G is each of
three fits to each real dataset) and `18_verify_headline.R` (re-runs the headline and
flagged simulation cells with fresh seeds and 1000 replicates). `20_tau_scan.R`
(how low tau must go before the lfdr of a 4/4 task is identified at k = 4; seconds) and `19_slide_figures.R`
redraws figures 13 and 14 as larger, single-message slide figures from the saved tables. Set
`NREP=20` for a quick pass. Every replicate has its own seed
(`100000 * scenario_id + replicate`), so results do not depend on parallel scheduling.

**macOS note.** `run_all.R` sets `VECLIB_MAXIMUM_THREADS=1` (and the OpenMP/OpenBLAS
equivalents). With multithreaded vecLib, nine parallel workers oversubscribe the CPU
about tenfold. Scripts whose parent process has already used BLAS use socket clusters,
because forking after BLAS use can segfault on macOS.

**Data.** `R/tau_data.R` lists the datasets and reads both file formats. tau-bench:
GPT-4o (k = 4) and Claude 3.5 Sonnet (k = 8), 50 airline + 115 retail tasks, commit
`59a200c`. tau^2-bench (Barres et al. 2025): the paper's runs for Claude 3.7 Sonnet,
GPT-4.1, GPT-4.1-mini and o4-mini, k = 4, on 50 airline, 114 retail and 114 telecom
tasks, commit `989d328`. These are the June 2025 task sets; the upstream README notes
that airline and retail tasks were revised later (telecom unchanged).

## Layout

```
R/            mixing.R       Beta-mixture G, exact oracle lfdr and marginals
              simulate.R     data generation (+ dependence stress cases)
              fit_npmle.R    grid NPMLE: barrier interior point and EM/SQUAREM
              fit_betabinom.R  Beta-binomial EB, unpooled Beta(1,1)
              decisions.R    exact p-values, BH, BY, lfdr threshold and step-up
              bounds.R       identified sets (A), confidence-box / DKW / likelihood-ratio
                             intervals (B) via LP and cutting planes
              metrics.R      FDP, power, near-boundary calls, calibration, Jaccard
              scenarios.R    the factorial design
              replicate.R    one replicate; aggregation with Monte Carlo SEs
              estimation.R   posterior means / moments (task-level estimation of theta)
              tau_data.R     list and read the tau-bench / tau^2-bench run files
scripts/      01..18, run_all.R, install_deps.R, fetch_tau_bench.sh
tests/        testthat suite (formulas, normalisation, NPMLE, LP bounds, reproducibility)
results/      tables/*.csv, figures/*.png, summary.md (all generated)
report/       final_report.tex / .pdf (final course report; build with `tectonic`)
presentation/ slides.tex / .pdf (10-minute talk) and qa_prep.md
progress_report.md, references.bib
```

## Simulation design

Factorial, independent model: G (7 shapes) x k (3, 5, 10, 30, heterogeneous
{3,5,10,20}) x J (50, 200, 1000) = 105 scenarios, 200 replicates each, all tau/q
combinations computed on the same replicates. G shapes: single Beta(4,1); separated
and overlapping two-component Beta mixtures with 10% or 40% weight on the reliable
component; mass concentrated near tau; mass near 0 and 1. Pr(theta > 0.9) ranges
0.10-0.56. Stress cases (12 scenarios, reported separately): within-task run
correlation 0.3, and clusters of 10 tasks sharing theta.

k = 30 is included as a contrast: with tau = 0.9, an all-successes task has exact
p-value 0.9^k, which is above 0.10 for every k <= 21, so the exact test cannot make
any call at q = 0.10 in the small-k cells.

## Findings (summary; details and caveats in `report/final_report.pdf`)

* **Estimation works.** Judged on held-out runs (fit on half of each task's runs,
  score on the other half), Beta-binomial EB had 17-40% lower mean squared error than
  the raw success rate in all 16 model x domain datasets, each 95% task-bootstrap
  interval (refitting G in every resample) excluding zero. NPMLE EB did as well in 14;
  not on Claude 3.5 Sonnet. A fixed Beta(1,1) prior without borrowing was better in
  only 3. See `results/tables/tau_bench_heldout_mse.csv`.
  In simulation (J = 165), NPMLE was within 1-23% of the oracle posterior mean's MSE
  in all 28 cells; the raw rate was 1.1-9.2x the oracle.
* **Posterior means are identified; lfdr at a sharp threshold is not.** Over all G with
  the same count distribution, the posterior mean of an all-success task varies by
  < 1e-4 once k >= 8, while lfdr at tau = 0.9 varies by up to 0.95 (k = 8).
* **On held-out tau-bench runs, NPMLE reliability calls were overconfident:** for
  Sonnet retail it predicted 76% of called tasks would pass all 4 held-out runs; 67%
  did (task-clustered SE 5%).

* With tau = 0.9, all-successes needs k >= 22 runs before the exact test can reject at
  0.10. Exact test + BH made essentially no reliability calls in the k <= 20 design.
* lfdr is badly non-identified at small k. At k = 3, mixing distributions with
  identical count distributions give lfdr(3|3) anywhere in [0.13, 0.88].
* The NPMLE plug-in makes calls that the oracle would not. Its frequentist FDR
  exceeded q = 0.10 (by more than 2 MCSE) in 10 of 105 primary cells for the
  threshold rule and 31 for the step-up rule, up to 0.20, mostly where G has mass
  near tau. A misspecified Beta-binomial EB reached 0.30, and got worse as J grew.
  When G is well separated from tau, plug-in EB was close to the oracle.
* The plug-in identified set (A) is not a confidence interval: it contained the true
  lfdr in at most 12% of replicates when k >= 10. The confidence-box interval (B)
  covered it in >= 99.5% of replicates, but was nearly [0, 1] unless k = 30.
* A box-robust lfdr rule has provable FDR <= q for any G. Its worst simulated FDR was
  0.004 at q = 0.10, but at tau = 0.9 it made no calls at all unless k = 30.
* On public tau-bench data (k = 4 or 8), no reliability call at tau = 0.9 is
  supported once uncertainty in the marginal is accounted for.
* **Ask about a margin.** For an all-success task with G massed near tau and k = 8,
  the identified set for Pr(theta <= 0.90 | X) has width 0.95, for
  Pr(theta <= 0.85 | X) 0.20, for the expected shortfall E[(0.9 - theta)+ | X] 0.011.
* An ASH-style null penalty (Stephens 2017, lambda0 = 10) makes the NPMLE lfdr
  conservative; on tau-bench it fits as well as the NPMLE (LR p = 0.37 on Sonnet
  retail) and makes no calls. See `results/tables/ash_penalty_sim.csv`.
* A margin rule, Pr(theta <= 0.85 | X) <= 0.1, had serious-error FDR significantly
  above 0.1 in 5 of 105 settings (sharp rule: 10) and power 0.52 (sharp: 0.37). On
  tau-bench its held-out success rate was 0.886 (SE 0.017) for Sonnet retail.
* A likelihood-ratio confidence set is tighter than the Clopper-Pearson box (power 0.41
  vs 0.15 at k = 30, tau = 0.9) but still makes no calls at k <= 10.
* Within-task run correlation 0.3 at k = 30 broke every rule, including BH (FDR 0.27)
  and the box-robust rule (0.11-0.32): their guarantees assume binomial runs. The run
  correlation rho is not identified from counts; a beta-binomial NPMLE at the true rho
  keeps FDR <= 0.16, a wrong rho does not, and on tau-bench rho = 0.2 removes every
  NPMLE call at 0.9. See `results/tables/lr_dependence_sim.csv`,
  `margin_rule_sim.csv`, `tau_bench_rho_sensitivity.csv`.

* **Adaptive designs** (`15_adaptive_design_sim.R`, `16_tau_bench_adaptive.R`). Four
  runs per task, then extra runs for the tasks with the most uncertain status. The
  allocation is ignorable for the likelihood (NPMLE and posterior remain valid); A4
  fails, so the guaranteed rule builds its LR set from stage-1 counts only. In
  simulation (same budget as 8 runs per task) NPMLE power rose from 0.71 to 0.90 for
  separated G with FDR <= 0.024, but there was no help when G has mass near tau, and the
  MSE for theta rose 3-53%. On Sonnet retail the adaptive design made 23 calls at 0.9 per
  split (uniform: 0) with held-out success 0.903 (bootstrap 95% interval 0.861-0.930),
  and held-out MSE rose by 0.012.
* On tau^2-bench, NPMLE calls 18, 20 and 84 tasks at 0.9 in three datasets; no other
  method calls any. An assumed run correlation rho = 0.1 removes all 84 GPT-4.1 retail
  calls.

Every table, with Monte Carlo SEs, is in `results/summary.md`.

## Figures (`results/figures/`)

1. `fig1_nonidentification_k3.png`: three G with the same count distribution at k = 3 and different lfdr(3|3).
2. `fig2_identified_sets_by_k.png`: population identified sets for lfdr(k|k) by k and G.
3. `fig3_fdr_by_k.png` / 4. `fig4_power_by_k.png`: FDR and power by k and G (J = 200), +/- 2 MCSE.
5. `fig5_fdr_by_J.png`: FDR vs number of tasks J.
6. `fig6_calibration_k5.png`: reliability diagram of estimated lfdr.
7. `fig7_bounds_coverage.png`: coverage of (A) vs (B).
8. `fig8_selection_curves.png`: Pr(called reliable) as a function of a fixed task's theta.
9. `fig9_tau_bench_shrinkage.png`: EB estimates vs raw success rate on tau-bench.
10. `fig10_tau_bench_fitted_G.png`: fitted G (NPMLE atoms, Beta density) per dataset.
11. `fig11_tau_bench_heldout_mse.png`: held-out MSE relative to the raw rate, 16 datasets, bootstrap intervals.
12. `fig12_estimation_mse.png`: simulated MSE relative to the oracle posterior mean.
13. `fig13_identification_postmean_vs_lfdr.png`: identified-set width, posterior mean vs lfdr.
14. `fig14_margin_identification.png`: identified-set width for sharp, margin, shortfall and mean questions.

The cache in `results/raw/` is keyed by scenario id and NREP only, not by code
version. Delete it after changing any code in `R/`.

## Relation to prior work, and what is not new

Nothing here is a new statistical method. Local fdr and empirical-Bayes testing
(Efron et al. 2001; Efron 2010; Sun & Cai 2007), the binomial-mixture NPMLE
(Kiefer & Wolfowitz 1956; Laird 1978; Lindsay 1983, 1995; Wood 1999), the moment
non-identifiability of binomial mixtures (Teicher 1963; Karlin & Studden 1966),
LP bounds on empirical-Bayes functionals and F-localization confidence intervals
(Ignatiadis & Wager 2022), BH/BY (Benjamini & Hochberg 1995; Benjamini & Yekutieli
2001), and pass^k-style repeated-trial agent evaluation (Yao et al. 2024) are all
prior work. The project is an application and a careful simulation study of these
tools in the agent-evaluation setting.

This repository is separate from the author's earlier project `rl-dist-eval`, which
already includes per-task Beta-binomial posteriors with Pr(p > 0.9) reliability
summaries, method-of-moments Beta-binomial EB shrinkage, and BH p-value adjustment.
Those components are not presented as new here. No code was copied from it.

## License

MIT. The tau-bench and tau^2-bench data (downloaded, not redistributed here) are MIT-licensed by Sierra.
