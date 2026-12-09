// Builds the talk as native PowerPoint, matching slides_revised.tex slide for slide.
//   node presentation/build_pptx.js           -> slides_revised.pptx (no notes)
//   node presentation/build_pptx.js --notes   -> "presentation with speaker notes.pptx"
// Run from the repository root. Needs pptxgenjs (npm install pptxgenjs).
const pptxgen = require("pptxgenjs");
const path = require("path");

const withNotes = process.argv.includes("--notes");
const out = path.join(__dirname, withNotes ? "presentation with speaker notes.pptx" : "slides_revised.pptx");
const fig = (f) => path.join(__dirname, "..", "results", "figures", f);

// One palette, as in the PDF deck: navy for text and structure, red for risk, amber for the margin.
const NAVY = "1F2A44", RISK = "C0392B", AMBER = "EDA100", SOFT = "EEF1F6", GREY = "6B7280", WHITE = "FFFFFF";
const FONT = "Calibri";

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 13.33 x 7.5 in
pres.author = "Shikhar Sehgal";
pres.title = "What will an AI agent get right, with high probability?";
pres.theme = { headFontFace: FONT, bodyFontFace: FONT };

const W = 13.33, M = 0.6;
pres.defineSlideMaster({
  title: "CONTENT",
  background: { color: WHITE },
  objects: [{ placeholder: { options: { name: "title", type: "title", x: M, y: 0.35, w: W - 2 * M, h: 0.9,
    fontFace: FONT, fontSize: 32, bold: true, color: NAVY, valign: "middle", align: "left", margin: 0 }, text: "" } }],
  slideNumber: { x: W - 1.0, y: 7.0, w: 0.5, h: 0.3, fontFace: FONT, fontSize: 11, color: GREY, align: "right" },
});
pres.defineSlideMaster({
  title: "BACKUP",
  background: { color: WHITE },
  objects: [
    { placeholder: { options: { name: "title", type: "title", x: M, y: 0.35, w: W - 2 * M, h: 0.8,
      fontFace: FONT, fontSize: 26, bold: true, color: NAVY, valign: "middle", align: "left", margin: 0 }, text: "" } },
    { text: { text: "Backup", options: { x: M, y: 7.0, w: 2, h: 0.3, fontFace: FONT, fontSize: 11, color: GREY, margin: 0 } } },
  ],
  slideNumber: { x: W - 1.0, y: 7.0, w: 0.5, h: 0.3, fontFace: FONT, fontSize: 11, color: GREY, align: "right" },
});
pres.defineSlideMaster({ title: "DARK", background: { color: NAVY } });

const notes = (s, text) => { if (withNotes) s.addNotes(text); };
const text = (s, t, o) => s.addText(t, Object.assign({ isTextBox: true, fontFace: FONT, color: NAVY, margin: 0, valign: "top" }, o));
const bullets = (s, items, o) => text(s, items.map((t, i) => ({
  text: t, options: { bullet: { indent: 18 }, paraSpaceAfter: 10, breakLine: i < items.length - 1 } })),
  Object.assign({ fontSize: 18 }, o));
const big = (s, num, label, x, y, w, color) => {
  text(s, num, { x, y, w, h: 1.3, fontSize: 66, bold: true, color: color || NAVY, align: "center", valign: "bottom" });
  text(s, label, { x, y: y + 1.4, w, h: 1.0, fontSize: 18, align: "center" });
};
const content = (title, section) => {
  const s = pres.addSlide({ masterName: "CONTENT", sectionTitle: section });
  s.addText(title, { placeholder: "title" });
  return s;
};
const backup = (title) => {
  const s = pres.addSlide({ masterName: "BACKUP", sectionTitle: "Backup" });
  s.addText(title, { placeholder: "title" });
  return s;
};
const img = (s, f, x, y, w, ratio) => s.addImage({ path: fig(f), x, y, w, h: w / ratio });

// Speaker notes, slide by slide.
const N1 = "About 15 seconds.\n\nHi, I'm Shikhar. My project asks a practical question about AI agents: if an agent attempts a set of tasks a few times each, can we say which individual tasks it will get right with high probability? I use the empirical Bayes tools from this course to answer it.";
const N2 = "About 1 minute.\n\nAI agents are tested on benchmarks: lists of tasks such as \"make the right changes to an existing flight booking.\" The agent is random, so the same task can succeed on one run and fail on the next.\n\nBenchmarks report one number, the overall success rate. If I want to use the agent in production, that is not enough: an agent that succeeds 70% of the time overall might be nearly perfect on some tasks and useless on others, and I want to know which.\n\nThe difficulty is that each task is run only 4 or 8 times. With 8 runs, a single run moves the task's success rate by 12.5 percentage points, so the raw rate for any one task is very noisy.\n\nSo the question has two parts [point to the box]: estimate each task's success probability, and find the tasks whose success probability is above 0.9.";
const N3 = "About 1 minute.\n\nThe model: task i has a true success probability θᵢ. Running it kᵢ times gives Xᵢ successes, a binomial count. Across tasks, the θᵢ follow some distribution G: some tasks are easy, some hard. \"Reliable\" means θᵢ above τ = 0.9, so for each task I test the null hypothesis θᵢ ≤ 0.9.\n\nThis is the structure from Week 4: each unit has a true value, and a noisy measurement of it. The number of runs plays the role of precision, 1/sᵢ², because the noise in the raw rate shrinks like one over the square root of k.\n\nThe data, at the bottom, are public run-by-run results from two agent benchmarks, τ-bench and τ²-bench: 16 datasets, each one model on one domain (airline, retail or telecom customer service), 6 models and 1,442 tasks.\n\nThe assumptions: runs of a task are independent, tasks are independent, and the number of runs is unrelated to how good the task is. The first turns out to matter most, on slide 10.";
const N4 = "About 1 minute 15 seconds.\n\nThe method is empirical Bayes, in three steps [follow the arrows]. The idea is to borrow strength across tasks: if most tasks are around 60%, a task that went 4 for 4 is probably good, but probably not perfect.\n\nStep 1: estimate G from all the tasks' counts together. Either assume G is a Beta distribution and fit its two parameters, or let G take any shape and fit it by the nonparametric MLE, which is like ASH from Week 4 without requiring G to be unimodal.\n\nStep 2: plug the fitted Ĝ in as the prior, and estimate each task's θᵢ by its posterior mean. That shrinks the noisy raw rate.\n\nStep 3: compute the local false discovery rate, the posterior probability that the task is really at or below 0.9, and call the task reliable if it is at most 0.1. By the Week 2 cost argument, that cutoff means a false \"reliable\" call costs 9 times as much as missing a reliable task.\n\nWhy this suits the problem: many tasks, each measured noisily, with shared structure to borrow. The ideas come from Efron's lfdr, ASH, and Robbins' empirical Bayes. I compare against the raw rate, a Beta(1,1) prior that does not borrow, the binomial test with BH, and a rule with guaranteed error control.";
const N5 = "About 45 seconds.\n\nFirst, what shrinkage does on real data. The x-axis is a task's raw success rate; the y-axis is the estimate. Each point is one possible count, sized by how many tasks had it. The dark grey line is the raw rate, no shrinkage; the dashed line is 0.9. Green is the Beta(1,1) prior with no borrowing, orange is Beta-binomial EB, blue is NPMLE EB.\n\nThe takeaway: a task that went 4 for 4 is no longer estimated at 100%, and with fewer runs (GPT-4o, 4 runs) the estimates are pulled in more than with 8 (Sonnet), just as ASH shrinks noisier measurements more.\n\nIf asked about the lumpy blue line: the NPMLE's Ĝ has a few clusters and pulls each count toward the nearest one. For GPT-4o retail it even moves 3 out of 4 up to 0.87, because Ĝ has a cluster at 0.89.";
const N6 = "About 1 minute.\n\nDoes shrinkage actually make the estimates better? There is no ground truth, so I split each task's runs at random into two halves, fit everything on one half, and check against the other. The held-out half is itself noisy, so I subtract that noise, which gives an unbiased estimate of each method's mean squared error.\n\nThe plot has one row per dataset. Each dot is a method's error divided by the raw rate's error, so left of the vertical line at 1 is better. The bars are 95% intervals from a bootstrap that resamples tasks and refits G every time, because every estimate depends on the same fitted G.\n\nThe headline: with the Beta prior, error was 17 to 40% lower than the raw rate, in all 16 datasets, and every interval excludes 1, which would mean no improvement. The NPMLE did as well in 14 of 16. A Beta(1,1) prior that doesn't borrow across tasks helped in only 3, so the gain comes from learning G. This is for these two benchmark families; other benchmarks could differ.";
const N7 = "About 1 minute.\n\nNow the second question: is a task above 0.9? Here there is a basic problem. With k runs per task, the distribution of the counts depends on G only through its first k moments, even with unlimited tasks. So many different G's fit the data exactly equally well.\n\nFor a task that succeeded every time, I computed the answer under every G consistent with the data, and plotted the range: the largest answer minus the smallest. The x-axis is the number of runs.\n\nNavy is the posterior mean: its range is almost zero, because it needs just one moment beyond what the data reveal (Robbins' formula). Red is the lfdr at 0.9. On the left, when reliable tasks are well above 0.9, it settles down by 8 runs. On the right, when many tasks sit near 0.9, it can be anywhere from about 0 to 1 even with 16 runs: it depends on whether G's mass sits just above or just below 0.9, and the data cannot tell. All seven simulated G's are on backup slide 14.";
const N8 = "About 1 minute.\n\nWhat does that mean in practice? I ran simulations where I know the truth: 200 tasks drawn from a known G. FDR is the fraction of \"reliable\" calls that are wrong; power is the fraction of truly reliable tasks found; the oracle is the lfdr rule using the true G. The plug-in rule uses the fitted G as if it were the truth.\n\nFirst row: when reliable tasks are clearly above 0.9, the plug-in works well, FDR 0.018, close to the oracle. Next two rows: when many tasks sit near 0.9, the oracle sensibly makes no calls, but the plug-in still does, and 16 to 19% of them are wrong against a target of 10%. An independent re-run gave 13% for the first of those, still above 10%.\n\nThe safe alternatives go the other way: the binomial test with BH cannot make any call before 22 runs per task, because a perfect record's p-value is 0.9^k, and the test with guaranteed FDR makes no calls with 10 or fewer runs.\n\nOn real data the plug-in was also overconfident: fitted on 4 of Sonnet's 8 runs, it predicted 76% of its \"reliable\" tasks would pass all 4 held-out runs, and only 67% did.";
const N9 = "About 1 minute.\n\nSo I changed the question. Instead of \"is the task above 0.9?\", ask \"is it unlikely to be below 0.85?\" That is a margin.\n\nThe plot is the same kind of range as before, for the hard case where many tasks sit near 0.9. These are ranges, not probabilities. Red, the sharp question: at 8 runs the range is 0.95, so the answer could be near 0 or near 1 depending on which compatible G is true. Amber, the margin question: only 0.20 at 8 runs. Navy, the posterior mean: zero. This matches Week 5's reading of the lfdr as the probability that an effect is small, rather than exactly zero.\n\nThe margin rule calls a task reliable if the probability it is below 0.85 is at most 0.1. On real data its calls together succeeded 88.6% of the time on held-out runs, above 0.85; that's an average over the called tasks, not a guarantee for each one. In simulation it had fewer error failures than the sharp rule (5 settings vs 10) and found more reliable tasks. It answers a weaker question, and says so.";
const N10 = "About 45 seconds.\n\nThe biggest caveat: everything assumes the runs of a task are independent. To model correlation, I give each task a random per-run success probability around θᵢ; runs are then correlated with correlation ρ.\n\nThe big number: if I assume a correlation of just 0.2, which is a sensitivity value, not an estimate, the 173 tasks called reliable at 0.9 across all datasets fall to 38.\n\nAnd ρ can't be estimated from the counts: by de Finetti, for the counts with G unrestricted, a correlated model is just a binomial model with a different G, so the data fit equally well with ρ = 0. Like the empirical null in Week 5, it has to come from outside the data.";
const N11 = "About 45 seconds.\n\nLast finding: with a fixed budget of runs, could we give extra runs to the tasks whose status is most uncertain? Run every task a few times, then spend the rest on the borderline ones.\n\nOn real Sonnet data, with 3 runs per task on average: giving every task 3 runs made no calls at 0.9; the adaptive design made 23, averaged over 50 random splits, and those succeeded 90% of the time on the 4 held-out runs per task.\n\nThe caveat: in simulation it helps a lot when G is clearly separated from 0.9, but not when many tasks sit near 0.9, and estimating θ gets slightly worse because the extra runs go to borderline tasks. Who gets extra runs depends only on runs already seen, so the likelihood is unchanged; but the guaranteed test then has to use only the first-stage runs.";
const N12 = "About 30 seconds.\n\nThree takeaways. First, empirical Bayes improves each task's estimate: it beat raw rates in all 16 datasets across 6 models. Second, sharp \"above 0.9\" calls from 4 to 8 runs are fragile, because they depend on features of G the data can't see; ask the margin question instead. Third, everything rests on independent runs, which the data can't check.\n\nThank you. Code, tests and figures are on GitHub. Happy to take questions.";

// ---------------------------------------------------------------- 1 title
pres.addSection({ title: "Talk" });
let s = pres.addSlide({ masterName: "DARK", sectionTitle: "Talk" });
text(s, "What will an AI agent get right, with high probability?", { x: 1, y: 2.2, w: W - 2, h: 1.6, fontSize: 40, bold: true, color: WHITE, valign: "bottom" });
text(s, "Empirical Bayes from a few repeated runs per task", { x: 1, y: 3.95, w: W - 2, h: 0.6, fontSize: 24, color: "CADCFC" });
text(s, "Shikhar Sehgal  ·  STAT 27855 final presentation", { x: 1, y: 5.3, w: W - 2, h: 0.5, fontSize: 18, color: WHITE });
notes(s, N1);

// ---------------------------------------------------------------- 2 set-up
s = content("Set-up", "Talk");
bullets(s, [
  "Given a set of benchmark tasks for an AI agent to attempt. Outcome will vary from run to run.",
  "Current benchmarks just give an overall rate of success across all tasks. If I want to use the agent “in production”, I would like to know for which tasks it will be reliable.",
  "Typically there are just 4 or 8 runs of each task. A single run is therefore worth 12.5% if k = 8.",
], { x: M, y: 1.5, w: W - 2 * M, h: 3.0, fontSize: 22 });
s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: M, y: 4.8, w: W - 2 * M, h: 1.6, fill: { color: SOFT }, line: { color: SOFT }, rectRadius: 0.08, objectName: "question box" });
text(s, [
  { text: "Question. ", options: { bold: true } },
  { text: "Given k runs of each task, estimate P(success) for each task. Identify those with P(success) > 0.9." },
], { x: M + 0.35, y: 4.8, w: W - 2 * M - 0.7, h: 1.6, fontSize: 24, valign: "middle" });
notes(s, N2);

// ---------------------------------------------------------------- 3 model
s = content("Data, statistical model", "Talk");
text(s, "θᵢ ~ G (iid),     Xᵢ | θᵢ ~ Binomial(kᵢ, θᵢ)", { x: M, y: 1.6, w: W - 2 * M, h: 1.4, fontSize: 46, align: "center", valign: "middle", fontFace: "Cambria" });
text(s, "So θᵢ is P(task i successful), and G describes variation of this over all tasks. Interested in identifying tasks where θᵢ > τ, take τ = 0.9.",
  { x: M, y: 3.35, w: W - 2 * M, h: 1.0, fontSize: 22 });
bullets(s, ["Analogous to set-up in Week 4, with θᵢ playing role of µ and kᵢ analogous to 1/sᵢ²."], { x: M, y: 4.6, w: W - 2 * M, h: 0.8, fontSize: 22 });
text(s, "Data consists of results of individual runs, for various models over various domains (τ-bench and τ²-bench). In total 16 datasets and 1,442 (task, model) combinations.",
  { x: M, y: 6.0, w: W - 2 * M, h: 0.7, fontSize: 15, color: GREY });
notes(s, N3);

// ---------------------------------------------------------------- 4 general idea
s = content("General idea", "Talk");
const steps = [
  ["1. Estimate G", "from X₁, …, Xₙ: Beta(a, b) by MLE, or arbitrary G by NPMLE"],
  ["2. Estimate θᵢ", "by posterior mean: a shrinkage of Xᵢ/kᵢ"],
  ["3. Declare success", "if lfdrᵢ is less than c = 0.1"],
];
const bw = 3.6, gap = 0.75, bx0 = (W - (3 * bw + 2 * gap)) / 2, by = 1.6, bh = 2.4;
steps.forEach(([h, b], i) => {
  const x = bx0 + i * (bw + gap);
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y: by, w: bw, h: bh, fill: { color: SOFT }, line: { color: NAVY, width: 1.25 }, rectRadius: 0.08, objectName: "step " + (i + 1) });
  text(s, [{ text: h, options: { bold: true, fontSize: 24, breakLine: true } }, { text: b, options: { fontSize: 18 } }],
    { x: x + 0.2, y: by, w: bw - 0.4, h: bh, align: "center", valign: "middle" });
  if (i < 2) s.addShape(pres.shapes.LINE, { x: x + bw + 0.1, y: by + bh / 2, w: gap - 0.2, h: 0, line: { color: NAVY, width: 2, endArrowType: "triangle" }, objectName: "arrow " + (i + 1) });
});
bullets(s, [
  "As for ASH, except no requirement that G be unimodal. As in Week 2, c = 0.1 means a false declaration costs 9 times as much as a task I fail to declare.",
  "Also compare with: Xᵢ/kᵢ; Beta(1, 1) prior; exact Binomial test with BH or BY; test with guaranteed level.",
], { x: M, y: 4.5, w: W - 2 * M, h: 2.3, fontSize: 20 });
notes(s, N4);

// ---------------------------------------------------------------- 5 shrinkage
s = content("Raw rates pulled towards centre by EB estimator", "Talk");
img(s, "fig9_tau_bench_shrinkage.png", M, 1.7, W - 2 * M, 2.821);
notes(s, N5);

// ---------------------------------------------------------------- 6 validation
s = content("Validation on remaining runs", "Talk");
img(s, "fig11_tau_bench_heldout_mse.png", M, 1.35, 7.6, 1.429);
bullets(s, [
  "Since no known truth: divide runs for each task at random into 2 sets. Use one set to estimate G, assess accuracy using other set.",
  "Beta prior: substantially (17 to 40%) smaller error than Xᵢ/kᵢ, for all 16 datasets. All 95% CIs exclude 1.",
  "NPMLE: similar, for 14 out of 16.",
], { x: 8.5, y: 1.6, w: 4.25, h: 5.0, fontSize: 19 });
notes(s, N6);

// ---------------------------------------------------------------- 7 identification
s = content("Can’t decide if P(success) exceeds 0.9", "Talk");
img(s, "figS1_identification_focus.png", 1.4, 1.3, 10.5, 2.174);
bullets(s, ["With only k observations per task, can only learn first k moments of G. So there will generally be several G consistent with observed data. Posterior means are all very similar under these G."],
  { x: M, y: 6.2, w: W - 2 * M, h: 0.9, fontSize: 17 });
notes(s, N7);

// ---------------------------------------------------------------- 8 overconfident
s = content("Plug-in “reliable” calls are overconfident", "Talk");
text(s, "Simulation (200 tasks, τ = 0.9, target error 0.1):", { x: M, y: 1.4, w: W - 2 * M, h: 0.5, fontSize: 20 });
const hdr = (t) => ({ text: t, options: { bold: true, color: WHITE, fill: { color: NAVY } } });
s.addTable([
  [hdr("G"), hdr("k"), hdr("Oracle (knows G): FDR / power"), hdr("NPMLE plug-in: FDR / power")],
  ["Reliable tasks well separated", "10", ".008 / .79", ".018 / .84"],
  ["Mass near 0.9", "10", "0 / 0", { text: ".164 / .27", options: { bold: true, color: RISK } }],
  ["Mass near 0.9", "30", "0 / 0", { text: ".188 / .34", options: { bold: true, color: RISK } }],
], { x: M, y: 2.0, w: W - 2 * M, colW: [4.6, 0.9, 3.3, 3.33], fontFace: FONT, fontSize: 18, color: NAVY,
     border: { type: "solid", pt: 0.5, color: "C8CDD6" }, align: "left", valign: "middle", rowH: 0.5 });
bullets(s, [
  "Exact test + BH: zero calls until k ≥ 22. Test with guaranteed FDR: no calls at k ≤ 10.",
  "τ-bench (Sonnet retail, fit on 4 tries): NPMLE predicted 76% of its “reliable” tasks would pass all 4 held-out tries; 67% did (SE 5%).",
], { x: M, y: 4.4, w: W - 2 * M, h: 2.3, fontSize: 20 });
notes(s, N8);

// ---------------------------------------------------------------- 9 margin
s = content("Ask a question the data can answer", "Talk");
img(s, "figS2_margin_focus.png", M, 1.5, 7.9, 2.083);
text(s, [
  { text: "Margin rule: ", options: { bold: true } }, { text: "call if Pr(θ ≤ 0.85 | X) ≤ 0.1.", options: { breakLine: true } },
  { text: " ", options: { breakLine: true } },
  { text: "Like week 5: lfdr really means “effect is small”.", options: { breakLine: true } },
  { text: " ", options: { breakLine: true } },
  { text: "τ-bench held-out: called tasks succeed " }, { text: "0.886", options: { bold: true } }, { text: " (SE .017) of the time, > 0.85." },
], { x: 8.8, y: 1.7, w: 3.95, h: 4.0, fontSize: 20 });
notes(s, N9);

// ---------------------------------------------------------------- 10 correlation
s = content("Correlated tries are the binding assumption", "Talk");
text(s, "173 → 38", { x: M, y: 1.5, w: W - 2 * M, h: 1.8, fontSize: 96, bold: true, color: RISK, align: "center", valign: "bottom" });
text(s, "tasks declared successful at 0.9, assuming ρ = 0.2", { x: M, y: 3.45, w: W - 2 * M, h: 0.6, fontSize: 24, align: "center" });
bullets(s, [
  "Tries of a task correlated (ρ) ⇒ counts are beta-binomial, not binomial.",
  "ρ is not identified from counts: with G unrestricted, a beta-binomial mixture is a binomial mixture over a different G (de Finetti). Like the empirical null (week 5), it must come from outside.",
], { x: M, y: 4.6, w: W - 2 * M, h: 2.0, fontSize: 20 });
notes(s, N10);

// ---------------------------------------------------------------- 11 adaptive
s = content("Allowing some tasks to have more runs", "Talk");
text(s, "Simulations, n = 200: 4 runs each, then 8 more for the n/2 most uncertain tasks.", { x: M, y: 1.4, w: W - 2 * M, h: 0.5, fontSize: 20 });
bullets(s, [
  "If most mass well away from 0.9: power increases from .83 (oracle) to .95; NPMLE from .71 to .90; FDR always less than .03.",
  "If much mass near 0.9: NPMLE FDR about .15.",
], { x: M, y: 2.0, w: W - 2 * M, h: 1.6, fontSize: 20 });
big(s, "0 → 23", "tasks declared successful at 0.9 (τ-bench, Sonnet, same number of runs)", 0.9, 3.9, 5.4);
big(s, "0.90", "proportion successful on remaining runs (95% CI 0.86–0.93)", 7.0, 3.9, 5.4);
notes(s, N11);

// ---------------------------------------------------------------- 12 summary
s = content("Summary", "Talk");
bullets(s, [
  "EB very useful for estimating individual P(success)s. Beta prior worked well, much better than raw rates, in all 16 data sets covering 6 models.",
  "Not possible to be confident which tasks have P(success) above 0.9, with this small number of runs. Plug-in tests over-identify; conservative test identifies none.",
  "Can confidently answer whether P(success) is “substantially less” than 0.9.",
  "Most important assumption is probably i.i.d. runs. Degree of correlation ρ is completely unknown.",
], { x: M, y: 1.5, w: W - 2 * M, h: 4.6, fontSize: 22 });
text(s, "Code, tests, figures: github.com/shikharsehgal1/agent-reliability-eb", { x: M, y: 6.4, w: W - 2 * M, h: 0.4, fontSize: 14, color: GREY, align: "center" });
notes(s, N12);

// ================================================================ backup
pres.addSection({ title: "Backup" });
s = pres.addSlide({ masterName: "DARK", sectionTitle: "Backup" });
text(s, "Backup slides", { x: 1, y: 3.0, w: W - 2, h: 1.2, fontSize: 40, bold: true, color: WHITE, align: "center", valign: "middle" });
notes(s, "Divider. Don't present the backup slides; jump to one if a question needs it.");

s = backup("Identification for all seven G");
img(s, "fig13_identification_postmean_vs_lfdr.png", 1.55, 1.3, 10.2, 1.923);
notes(s, "Backup: \"does this hold for other shapes of G?\"\n\nThe identification plot for all seven simulated G's. The posterior mean (blue) is nearly determined in every case; the lfdr at 0.9 (red) is not, and is worst when mass sits near 0.9.");

s = backup("Five questions about the same task");
img(s, "fig14_margin_identification.png", 1.75, 1.25, 9.8, 1.852);
notes(s, "Backup: \"why 0.85? what about other questions?\"\n\nFive questions about the same task: the sharp lfdr at 0.9 (red), margins at 0.85 and 0.8 (orange, pink), the expected shortfall below 0.9 (purple), and the posterior mean (blue). The margin is much better identified in most cases; at 4 runs in one panel (\"Overlapping, 10%\") it is not. The 0.85 is a choice: the first margin the data answer well. Margin rule over 105 settings: FDR significantly above 0.1 in 5 settings vs 10 for the sharp rule; power .52 vs .37.");

s = backup("References");
bullets(s, [
  "Yao, Shinn, Razavi, Narasimhan (2024). τ-bench. arXiv:2406.12045. Commit 59a200c.",
  "Barres, Dong, Ray, Si, Narasimhan (2025). τ²-bench. arXiv:2506.07982. Commit 989d328.",
  "Efron (2010). Large-Scale Inference.",
  "Stephens (2017). False discovery rates: a new deal. Biostatistics.",
  "Robbins (1956). An empirical Bayes approach to statistics. 3rd Berkeley Symposium.",
  "Kiefer and Wolfowitz (1956); Koenker and Mizera (2014).",
  "Ignatiadis and Wager (2022). Confidence intervals for nonparametric empirical Bayes analysis. JASA.",
  "Benjamini and Hochberg (1995); Benjamini and Yekutieli (2001).",
], { x: M, y: 1.4, w: W - 2 * M, h: 5.4, fontSize: 16 });
notes(s, "Backup: \"where do the data and ideas come from?\"\n\nThe two benchmarks with the exact data versions used, and the methods papers behind each step.");

pres.writeFile({ fileName: out }).then((f) => console.log("Wrote " + f));
