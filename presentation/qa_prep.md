# Presentation: timing and Q&A prep

10 minutes, 9 slides. Timing is in the slide notes: about 0.5 + 1.5 + 1 + 1.5 + 1 + 1.5 + 1.5 + 1.5 + 1 minutes.

## Every symbol on the plots

**Shrinkage plot (fig 9)**
- x-axis: the raw success rate x/k.
- y-axis: the estimated success probability.
- One dot is one possible count x (out of k tries); its size is the number of tasks with that count.
- Grey diagonal: no shrinkage. Dashed line: tau = 0.9.
- Colours: raw rate, unpooled Beta(1,1), Beta-binomial EB, NPMLE EB.

**Held-out plot (fig 11)**
- Dots: estimated mean squared error (MSE) for theta, when fitting on half the tries.
- Bars: plus or minus 2 SE across tasks. Lower is better.
- "Fit on half": the methods see k/2 tries, and we score against the other k/2.

**Identification plot (fig 13)**
- One panel per simulated true G.
- x-axis: the number of tries k (log scale).
- y-axis: the maximum minus the minimum of the answer over all G with exactly the same count distribution, for a task with k/k successes.
- Blue: posterior mean. Orange: lfdr at 0.9.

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
- Held-out table: Beta-binomial EB's MSE is 20–36% lower than the raw rate in every dataset. Each difference is more than 2 SE.
- So shrinkage gives better task-level estimates.
- FDR table: the NPMLE plug-in matches the oracle when reliable tasks are far from 0.9. When G has mass near 0.9, it makes calls the oracle would not, with FDR up to 0.19 against a 0.10 target.
- So plug-in reliability calls are not trustworthy at small k.

**(iv) Why not a simpler method from lecture?**
- The exact one-sided binomial test with BH is that method. It cannot call anything until k ≥ 22, because even a perfect record has p-value 0.9^k > 0.1.
- The raw rate is simpler but has higher error (held-out table).
- A fixed Beta(1,1) prior does not borrow across tasks, and it was worse than Beta-binomial EB on 3 of 4 datasets.
- F-modeling (a Robbins / Tweedie-style formula) would need the count distribution with k+1 tries, which we never observe. So we have to model G.

**(v) What would you do next?**
- A margin hypothesis theta > 0.9 + delta, to soften the sharp threshold.
- Spend extra tries adaptively on borderline tasks, modelling the stopping rule.
- Tighter confidence sets for G than the Bonferroni box.
- More models and benchmarks with more tries per task.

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
- The SEs treat tasks as independent and ignore the shared fitted G, so they are approximate.

**Isn't GPT-4o's NPMLE lfdr flip strange (0.9996 at tau = 0.9 vs 0.0008 at 0.8)?**
- Yes, and that is the point.
- The fitted G put 58% of its mass at 0.8925, just below 0.9, so the answer depends on which side of the threshold one atom sits.
- The data cannot tell 0.8925 from 0.91.
