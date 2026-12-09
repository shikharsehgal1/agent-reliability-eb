# Presentation: timing and Q&A prep

10 minutes: 12 main slides, one claim each; slides 13-21 are backup for questions (`slides_revised.tex`; full script in `presentation with speaker notes.pdf`). Rough timing: title 0.25, problem 1, model 1, approach 1.25, slides 5-6 1.75, slide 7 1, slide 8 1, slide 9 1, slide 10 0.75, slide 11 0.75, summary 0.5 minutes.

Rubric map (3 points each):
- Problem (slide 2): which tasks will the agent do reliably, from only 4 or 8 tries each? Plain version: an agent that is right 70% of the time overall may be near-perfect on some tasks and useless on others.
- Approach (slides 3-4): many noisy units with shared structure, so borrow strength (empirical Bayes). Sources on slide 4 and backup slide 21.
- Findings (slides 5-12): every plot symbol is explained below.
- Questions: the rest of this file, plus backup slides 14-21.

## Every symbol on the plots

**Shrinkage plot (fig 9)**
- x-axis: the raw success rate x/k.
- y-axis: the estimated success probability.
- One dot is one possible count x (out of k tries); its size is the number of tasks with that count.
- Dark grey line: raw rate (no shrinkage). Dashed line: tau = 0.9.
- Colours: dark grey raw rate, green unpooled Beta(1,1), orange Beta-binomial EB, blue NPMLE EB.
- Why the blue line is lumpy and sometimes goes *up* (GPT-4o retail, 3/4 -> 0.87): the NPMLE's G is a few clusters (atoms), and the posterior mean is pulled toward the nearest one. GPT-4o retail's G has 58% of its mass at 0.89.

**Held-out plot (fig 11)**
- Colours: green unpooled Beta(1,1) (no borrowing), orange Beta-binomial EB, blue NPMLE EB. The vertical line at 1 is the raw rate.
- Dots: held-out MSE for theta relative to the raw rate, when fitting on half the tries. Left of 1 is better. 16 rows = 16 model-by-domain datasets.
- Bars: 95% task-bootstrap intervals. Each resample redraws tasks and refits G, so the intervals include the uncertainty from the shared fitted G.
- "Fit on half": the methods see k/2 tries, and we score against the other k/2.

**Identification plot (fig 13, backup slide 17)**
- One panel per simulated true G.
- x-axis: the number of tries k (log scale).
- y-axis: the maximum minus the minimum of the answer over all G with exactly the same count distribution, for a task with k/k successes.
- Blue: posterior mean. Orange: lfdr at 0.9.

**Focused plots on slides 7 and 9 (figS1, figS2)**
- Same idea as figs 13 and 14, for fewer cases and in larger type. y-axis: range (largest minus smallest answer) over all G that fit the data equally well, for a task that succeeded every time; x-axis: runs per task.
- Slide 7: navy = posterior mean, red = lfdr at 0.9. Left panel: reliable tasks well above 0.9; right: many tasks near 0.9.
- Slide 9 (many tasks near 0.9 only): red = "above 0.9?", amber = "not below 0.85?" (margin), navy = posterior mean. Numbers on bars are the ranges.

**Margin plot (fig 14, backup slide 18)**
- Watch out: in the "Overlapping, 10%" panel at k = 4 the 0.85 bar is slightly taller than the 0.90 bar. The margin is not better in every case at k = 4; it is much better in most, and especially at k = 8 and with mass near 0.9.
- One panel per simulated true G; x-axis: number of tries k; y-axis: width (max minus min) of the identified set for a task with k/k successes.
- Colours are five questions about the same task: lfdr at 0.9 (red, the sharp threshold), lfdr at 0.85 and 0.8 (orange, pink: the margin), expected shortfall E[(0.9 − theta)+ | X] (purple), posterior mean (blue).
- Shortfall and posterior mean are on the theta scale, not the probability scale.

**Simulation table**
- FDR: the expected fraction of "reliable" calls that are wrong.
- Power: the fraction of truly reliable tasks that get called.
- Oracle: the lfdr rule using the true G.

## The five listed questions

**(i) What is the unit of data?**
- Index i is a task in one benchmark domain, for one model (e.g. retail task 17 for Claude 3.5 Sonnet).
- X_i is the number of successful tries out of k_i (4 for GPT-4o, 8 for Sonnet).
- J = 50 airline or 115 retail tasks, analysed separately per model and domain.

**(ii) What is the model, and what does the method assume?**
- theta_i iid ~ G, and X_i | theta_i ~ Binomial(k_i, theta_i).
- The method assumes:
  - tries are independent given theta_i;
  - tasks are independent;
  - the number of tries does not depend on theta_i.
- Exchangeability of tasks is not really needed. By Robbins' compound decision argument (weeks 5–6), with fixed theta_i, EB targets the best rule that judges each task by its own count.
- The weakest assumption is independent tries. Correlated tries make counts overdispersed, like a wrong theoretical null (week 5). In simulation, a correlation of 0.3 raised FDR to 0.26–0.42.

**(iii) What do the numbers in the table show?**
- Held-out plot: Beta-binomial EB's MSE is 17–40% lower than the raw rate in all 16 datasets; every 95% task-bootstrap interval (refitting G) excludes 0.
- So shrinkage gives better task-level estimates.
- FDR table: the NPMLE plug-in matches the oracle when reliable tasks are far from 0.9. When G has mass near 0.9, it makes calls the oracle would not, with FDR up to 0.19 against a 0.10 target.
- So plug-in reliability calls are not trustworthy at small k.

**(iv) Why not a simpler method from lecture?**
- The exact one-sided binomial test with BH is that method. It cannot call anything until k ≥ 22, because even a perfect record has p-value 0.9^k > 0.1.
- The raw rate is simpler but has higher error (held-out table).
- A fixed Beta(1,1) prior does not borrow across tasks, and on held-out tries it beat the raw rate in only 3 of 16 datasets, while Beta-binomial EB beat it in all 16.
- F-modeling (a Robbins / Tweedie-style formula) would need the count distribution with k+1 tries, which we never observe. So we have to model G.

**(v) What did the follow-ups show?** (all were run; none is left as future work)
- Margin rule, call if Pr(theta <= 0.85 | X) <= 0.1, on all 105 settings: serious-error FDR (theta <= 0.85) significantly above 0.1 in 5 settings (all overlapping G, max 0.13), versus 10 settings (max 0.20) for the sharp rule; average power for theta > 0.9 was 0.52 versus 0.37. On tau-bench held-out tries, its Sonnet retail calls succeeded 0.886 (SE 0.017) of the time: above 0.85, not above 0.9.
- Likelihood-ratio (Wilks) confidence set instead of the Clopper-Pearson box: covered the lfdr at every count in simulation (two misses of < 1e-5, grid precision), about 9% narrower; power at k = 30, tau = 0.9 rose from 0.15 to 0.41 with FDR <= 0.002. Still no calls at k <= 10 or on tau-bench.
- Correlated tries: beta-binomial within a task. rho is not identified from counts (de Finetti), so it is a sensitivity parameter, like the empirical null. With the true rho, NPMLE FDR <= 0.16; with a wrong rho, 0.25-0.37. On tau-bench, rho = 0.2 drops NPMLE's 41 calls at 0.9 to 0.
- Calibrated simulation (truths = Beta fit, NPMLE, ASH-penalised NPMLE of each real dataset; they fit equally well): Beta-binomial never worse than the raw rate; NPMLE sharp rule above q in 6 of 48 truths, margin rule in 4, oracle never.
- Re-run of 18 headline/flagged cells with fresh seeds and 1000 replicates: 3 of 59 comparisons differ by > 2 SE; all 15 flagged cells still above q.
- More models: tau^2-bench publishes per-try outcomes for Claude 3.7 Sonnet, GPT-4.1, GPT-4.1-mini and o4-mini on airline, retail and telecom (k = 4). With tau-bench that is 16 datasets from 6 models. Beta-binomial EB beat the raw rate on held-out tries in all 16 (17-40% lower MSE); NPMLE in 14.
- Shared fitted G: standard errors now come from a task bootstrap that refits G in every resample (500 resamples). The SE of an EB method's own MSE grew by up to 2.8x, but the SE of its difference from the raw rate barely changed, so no conclusion moved.
- Adaptive designs: 4 tries each, then extra tries for the tasks whose status is most uncertain. The allocation depends only on observed data, so it is ignorable for the likelihood: NPMLE and posterior stay valid. "Tries unrelated to theta" fails, so the guaranteed rule uses stage-1 counts only. Simulation: power up (separated G: NPMLE .71 -> .90) with no FDR cost, but no help near 0.9, and MSE for theta rises 3-53%. On Sonnet retail (3 tries per task budget): 23 calls per split instead of 0, held-out success 0.903 (95% bootstrap interval .861-.930); MSE +0.012.

## Other likely questions

**Why is lfdr ≤ 0.1 the cutoff?**
- By the week 2 cost–benefit argument, if a wrong "reliable" call costs 9 times a missed one, the Bayes rule is lfdr ≤ 1/(1+9) = 0.1.
- It also bounds the error rate of the least promising call (bFDR, week 7), unlike the step-up / FDR rule, which lets free riders in.

**Why can't more tasks fix the identification problem?**
- With k tries, the count distribution depends only on the first k moments of G.
- More tasks estimate those k moments better, but never reveal moment k+1.
- Only more tries per task help.

**Why did the NPMLE do worse than the Beta prior on Sonnet airline?**
- With 50 tasks and 4 tries, there are only 5 count frequencies to fit.
- The NPMLE puts a few atoms wherever they fit best, so its posterior mean can even be non-monotone in x.
- The 2-parameter Beta is more stable (week 3's bias–variance tradeoff for parametric families).

**What is the box-robust rule?**
- Build a 95% (1 − q/2) confidence box for the count distribution.
- Compute U_i, the largest lfdr any G inside the box allows, and call a task reliable only if U_i ≤ q/2.
- FDR ≤ q for every G, by the F-localization idea of Ignatiadis & Wager (2022).
- It is too conservative to make calls at small k.

**Is the held-out MSE estimate really unbiased?**
- E[(est − y)^2] = MSE + E[theta(1 − theta)]/m, and y(1 − y)/(m − 1) is unbiased for theta(1 − theta)/m.
- The SEs come from a task bootstrap that refits G in every resample, so they include the uncertainty from the shared fitted G.

**Isn't GPT-4o's NPMLE lfdr flip strange (0.9996 at tau = 0.9 vs 0.0008 at 0.8)?**
- Yes, and that is the point.
- The fitted G put 58% of its mass at 0.8925, just below 0.9, so the answer depends on which side of the threshold one atom sits.
- The data cannot tell 0.8925 from 0.91.

**Why tau = 0.9 and not 0.8?**
- The threshold is a deployment choice (how often must the agent succeed?), not a statistical one. I report 0.9 with the 0.85 margin rule.
- At 0.8 the plug-in rule gains power (simulation average 0.37 to 0.60) but still has FDR significantly above 0.1 in 9 of 105 settings (10 at 0.9, max 0.15).
- On the real data, NPMLE calls go from 173 to 397 and Beta-binomial from 0 to 215. Four datasets jump from 0 calls to 25-80 because a fitted atom changes sides. The box-robust rule still calls nothing. The 0.8 calls were not checked on held-out runs.

**Did you try ASH's conservative prior (week 4)?**
- Yes. ASH puts a Dirichlet penalty (lambda0 = 10) on the null weight so lfdr errs on the conservative side. Here the "null" is theta <= 0.9, so the penalty is 9 * log G([0, 0.9]).
- On tau-bench (Sonnet retail) the penalized fit is statistically indistinguishable from the NPMLE (log-likelihood 0.40 lower, LR p = 0.37), yet it moves G([0, 0.9]) from 0.55 to 0.85 and the lfdr of an 8/8 task from 0.05 to 0.55. So it makes no calls. That is the identification problem again: the data do not care where the mass near 0.9 sits.
- In simulation with independent runs it kept FDR low (max 0.008 in the follow-up design vs 0.17 for plain NPMLE), at some power cost. Full 105-setting design, tau = 0.9: worst FDR 0.018 with lambda0 = 10 (0.034 with lambda0 = 4) vs 0.20 for NPMLE; never significantly above 0.1. But average power fell from 0.37 to 0.12, below the oracle's 0.30. Correlated tries still break it (FDR 0.44 at k = 30).

**What is the support-line procedure?**
- Soloff, Xiang and Fithian (2024), week 7: reject the R smallest p-values where R maximizes R*q/m − p_(R). It controls bFDR-style error at the boundary and always rejects a subset of BH.
- Here it made no calls at k <= 20 (like BH), and at k = 30 slightly less power than BH (0.78 vs 0.82).

**Why not use a DKW band instead of the Clopper–Pearson box?**
- I tried it. It covered the true lfdr always, but its intervals were wider (0.57–0.69 vs 0.38–0.48) and the robust rule had less power (0.55 vs 0.77 at k = 30, tau = 0.8). With only k + 1 cells, a cell-wise box uses the binomial structure better.

**How should q be split between the box and the threshold?**
- Spending less on the box helps: alpha = q/4 raised power from 0.04 to 0.19 (k = 30, tau = 0.9, separated G), FDR still <= 0.002. alpha = 3q/4 gave no calls.

**What happens when tries are correlated?**
- Short answer: rho is not identified from the counts (Sonnet retail log-likelihood -223.9 at rho = 0 vs -224.2 at 0.3), so modelling it only helps if you know it. Details below.
- Within-task correlation 0.3 makes counts overdispersed. At k = 30 it broke every rule: NPMLE 0.47, BH 0.27, BY 0.11, box-robust 0.11–0.32, and even the oracle lfdr (which assumes binomial) 0.36.
- Guarantees are only as good as the binomial assumption, just as BH on z-values is only as good as the theoretical null (week 5).

**What question CAN the data answer?**
- For G massed near 0.9, k = 8, an 8/8 task: Pr(theta <= 0.90 | X) is identified only to width 0.95; Pr(theta <= 0.85 | X) to 0.20; expected shortfall E[(0.9 − theta)+ | X] to 0.011; posterior mean to 1e-5.
- About half (median 54%) of the NPMLE's false calls were near misses with theta in (0.85, 0.9].

**Why do adaptive designs not fix the problem?**
- Extra runs help only where a task's status is uncertain *and* G is separated from 0.9. When G has mass near 0.9, the identification problem is about G, not about any single task, so NPMLE FDR stays about .15.
- Estimation gets worse (MSE up to 53% higher in simulation, +0.012 on Sonnet retail) because the extra runs go to tasks near 0.9 rather than where estimation error is largest.
- The data-dependent allocation is ignorable for the likelihood, but it makes k_i informative about theta_i, so the guaranteed rule's confidence set must use stage-1 counts only, and it then makes no calls.

**Isn't the beta-binomial just one model of correlation?**
- Yes. It assumes runs of a task are exchangeable, with a Beta random effect around theta_i. Under any exchangeable model, though, counts alone cannot identify the correlation: de Finetti makes it a binomial mixture over some other G. Ordered or time-stamped runs could test it; the public data have only counts.

**Does "first k moments" hold in finite samples?**
- It is an identification statement: even with infinitely many tasks, the count distribution depends on G only through its first k moments. With finitely many tasks those moments are also estimated with noise, which only makes things worse.

