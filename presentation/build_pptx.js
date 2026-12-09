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

// ---------------------------------------------------------------- 1 title
pres.addSection({ title: "Talk" });
let s = pres.addSlide({ masterName: "DARK", sectionTitle: "Talk" });
text(s, "What will an AI agent get right, with high probability?", { x: 1, y: 2.2, w: W - 2, h: 1.6, fontSize: 40, bold: true, color: WHITE, valign: "bottom" });
text(s, "Empirical Bayes from a few repeated runs per task", { x: 1, y: 3.95, w: W - 2, h: 0.6, fontSize: 24, color: "CADCFC" });
text(s, "Shikhar Sehgal  ·  STAT 27855 final presentation", { x: 1, y: 5.3, w: W - 2, h: 0.5, fontSize: 18, color: WHITE });
notes(s, "About 15 seconds.\n\nHi, I'm Shikhar. My project asks a practical question about AI agents: if an agent attempts a set of tasks a few times each, can we say which individual tasks it will get right with high probability? I use the empirical Bayes tools from this course to answer it.");

// ---------------------------------------------------------------- 2 problem
s = content("Which tasks can we trust an AI agent with?", "Talk");
bullets(s, [
  "Benchmarks report one average success rate; deploying an agent needs to know which tasks it does reliably.",
  "Each task is run only 4 or 8 times: with 8 runs, one run moves a task's success rate by 12.5 points.",
], { x: M, y: 1.75, w: W - 2 * M, h: 2.4, fontSize: 26 });
s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x: M, y: 4.5, w: W - 2 * M, h: 1.9, fill: { color: SOFT }, line: { color: SOFT }, rectRadius: 0.08, objectName: "question box" });
text(s, [
  { text: "Question. ", options: { bold: true } },
  { text: "From a few runs per task, (1) estimate each task's success probability θᵢ, and (2) find the tasks with θᵢ > 0.9." },
], { x: M + 0.35, y: 4.5, w: W - 2 * M - 0.7, h: 1.9, fontSize: 26, valign: "middle" });
notes(s, "About 1 minute.\n\nAI agents are tested on benchmarks: lists of tasks such as \"make the right changes to an existing flight booking.\" The agent is random, so the same task can succeed on one run and fail on the next.\n\nBenchmarks report one number, the overall success rate. If I want to use the agent in production, that is not enough: an agent that succeeds 70% of the time overall might be nearly perfect on some tasks and useless on others, and I want to know which.\n\nThe difficulty is that each task is run only 4 or 8 times. With 8 runs, a single run moves the task's success rate by 12.5 percentage points, so the raw rate for any one task is very noisy.\n\nSo the question has two parts [point to the box]: estimate each task's success probability, and find the tasks whose success probability is above 0.9.");

// ---------------------------------------------------------------- 3 model
s = content("Model: every task has its own success probability", "Talk");
text(s, "θᵢ ~ G (iid),     Xᵢ | θᵢ ~ Binomial(kᵢ, θᵢ)", { x: M, y: 1.9, w: W - 2 * M, h: 1.5, fontSize: 46, align: "center", valign: "middle", fontFace: "Cambria" });
bullets(s, [
  "Xᵢ = successes in kᵢ runs of task i.  G = how success probabilities vary across tasks.",
  "\"Reliable\" means θᵢ > τ = 0.9. Same structure as Week 4: true value θᵢ, noisy measurement Xᵢ.",
], { x: M, y: 3.95, w: W - 2 * M, h: 2.0, fontSize: 24 });
text(s, "Data: public run-by-run results from τ-bench and τ²-bench. 16 model-by-domain datasets, 6 models, 1,442 tasks, 4 or 8 runs each.",
  { x: M, y: 6.25, w: W - 2 * M, h: 0.6, fontSize: 15, color: GREY });
notes(s, "About 1 minute.\n\nThe model: task i has a true success probability θᵢ. Running it kᵢ times gives Xᵢ successes, a binomial count. Across tasks, the θᵢ follow some distribution G: some tasks are easy, some hard. \"Reliable\" means θᵢ above τ = 0.9, so for each task I test the null hypothesis θᵢ ≤ 0.9.\n\nThis is the structure from Week 4: each unit has a true value, and a noisy measurement of it. The number of runs plays the role of precision, 1/sᵢ², because the noise in the raw rate shrinks like one over the square root of k.\n\nThe data, at the bottom, are public run-by-run results from two agent benchmarks, τ-bench and τ²-bench: 16 datasets, each one model on one domain (airline, retail or telecom customer service), 6 models and 1,442 tasks.\n\nThe assumptions: runs of a task are independent, tasks are independent, and the number of runs is unrelated to how good the task is. The first turns out to matter most, on slide 10.");

// ---------------------------------------------------------------- 4 approach
s = content("Empirical Bayes: learn G from all tasks, then judge each one", "Talk");
const steps = [
  ["1. Fit Ĝ", "from all tasks' counts (Beta prior or NPMLE)"],
  ["2. Estimate θᵢ", "posterior mean under Ĝ: shrinks the raw rate"],
  ["3. Call reliable", "if lfdrᵢ = P(θᵢ ≤ 0.9 | Xᵢ) ≤ 0.1"],
];
const bw = 3.6, gap = 0.75, bx0 = (W - (3 * bw + 2 * gap)) / 2, by = 1.65, bh = 2.5;
steps.forEach(([h, b], i) => {
  const x = bx0 + i * (bw + gap);
  s.addShape(pres.shapes.ROUNDED_RECTANGLE, { x, y: by, w: bw, h: bh, fill: { color: SOFT }, line: { color: NAVY, width: 1.25 }, rectRadius: 0.08, objectName: "step " + (i + 1) });
  text(s, [{ text: h, options: { bold: true, fontSize: 26, breakLine: true } }, { text: b, options: { fontSize: 19 } }],
    { x: x + 0.2, y: by, w: bw - 0.4, h: bh, align: "center", valign: "middle" });
  if (i < 2) s.addShape(pres.shapes.LINE, { x: x + bw + 0.1, y: by + bh / 2, w: gap - 0.2, h: 0, line: { color: NAVY, width: 2, endArrowType: "triangle" }, objectName: "arrow " + (i + 1) });
});
bullets(s, [
  "Suits the problem: many tasks, each measured noisily, with shared structure to borrow.",
  "Ideas: Efron's lfdr (Weeks 1–3), ASH (Week 4), Robbins and the NPMLE (Week 5). Cutoff 0.1: a false call costs 9× a miss (Week 2).",
], { x: M, y: 4.65, w: W - 2 * M, h: 2.2, fontSize: 21 });
notes(s, "About 1 minute 15 seconds.\n\nThe method is empirical Bayes, in three steps [follow the arrows]. The idea is to borrow strength across tasks: if most tasks are around 60%, a task that went 4 for 4 is probably good, but probably not perfect.\n\nStep 1: estimate G from all the tasks' counts together. Either assume G is a Beta distribution and fit its two parameters, or let G take any shape and fit it by the nonparametric MLE, which is like ASH from Week 4 without requiring G to be unimodal.\n\nStep 2: plug the fitted Ĝ in as the prior, and estimate each task's θᵢ by its posterior mean. That shrinks the noisy raw rate.\n\nStep 3: compute the local false discovery rate, the posterior probability that the task is really at or below 0.9, and call the task reliable if it is at most 0.1. By the Week 2 cost argument, that cutoff means a false \"reliable\" call costs 9 times as much as missing a reliable task.\n\nWhy this suits the problem: many tasks, each measured noisily, with shared structure to borrow. The ideas come from Efron's lfdr, ASH, and Robbins' empirical Bayes. I compare against the raw rate, a Beta(1,1) prior that does not borrow, the binomial test with BH, and a rule with guaranteed error control; those are in backup slide 15.");

// ---------------------------------------------------------------- 5 shrinkage
s = content("EB pulls noisy rates in, towards where most tasks are", "Talk");
img(s, "fig9_tau_bench_shrinkage.png", M, 1.45, W - 2 * M, 2.821);
bullets(s, ["A task that went 4 for 4 is no longer estimated at 100%. Fewer runs (GPT-4o, k = 4) means more shrinkage."],
  { x: M, y: 5.95, w: W - 2 * M, h: 0.8, fontSize: 21 });
notes(s, "About 45 seconds.\n\nFirst, what shrinkage does on real data. The x-axis is a task's raw success rate; the y-axis is the estimate. Each point is one possible count, sized by how many tasks had it. The dark grey line is the raw rate, no shrinkage; the dashed line is 0.9. Green is the Beta(1,1) prior with no borrowing, orange is Beta-binomial EB, blue is NPMLE EB.\n\nThe takeaway [point to the bullet]: a task that went 4 for 4 is no longer estimated at 100%, and with fewer runs (GPT-4o, 4 runs) the estimates are pulled in more than with 8 (Sonnet), just as ASH shrinks noisier measurements more.\n\nIf asked about the lumpy blue line: the NPMLE's Ĝ has a few clusters and pulls each count toward the nearest one. For GPT-4o retail it even moves 3 out of 4 up to 0.87, because Ĝ has a cluster at 0.89.");

// ---------------------------------------------------------------- 6 held-out
s = content("Shrinkage cut held-out error in all 16 datasets", "Talk");
img(s, "fig11_tau_bench_heldout_mse.png", M, 1.35, 7.9, 1.429);
big(s, "17–40%", "lower error than the raw rate (Beta prior)", 8.9, 1.45, 3.8);
big(s, "16 / 16", "datasets; every 95% CI excludes 1", 8.9, 3.65, 3.8);
text(s, "Fit on half of each task's runs, scored on the other half. Two benchmark families only.",
  { x: 8.9, y: 5.95, w: 3.8, h: 0.8, fontSize: 13, color: GREY });
notes(s, "About 1 minute.\n\nDoes shrinkage actually make the estimates better? There is no ground truth, so I split each task's runs at random into two halves, fit everything on one half, and check against the other. The held-out half is itself noisy, so I subtract that noise, which gives an unbiased estimate of each method's mean squared error.\n\nThe plot has one row per dataset. Each dot is a method's error divided by the raw rate's error, so left of the vertical line at 1 is better. The bars are 95% intervals from a bootstrap that resamples tasks and refits G every time, because every estimate depends on the same fitted G.\n\nThe headline [point to the big numbers]: with the Beta prior, error was 17 to 40% lower than the raw rate, in all 16 datasets, and every interval excludes 1, which would mean no improvement. The NPMLE did as well in 14 of 16. A Beta(1,1) prior that doesn't borrow across tasks helped in only 3, so the gain comes from learning G. This is for these two benchmark families; other benchmarks could differ.");

// ---------------------------------------------------------------- 7 identification
s = content("The data pin down the mean, but not which side of 0.9", "Talk");
img(s, "figS1_identification_focus.png", 1.15, 1.3, 11.0, 2.174);
bullets(s, ["k runs reveal only k moments of G, so many G fit equally well. They agree on the mean, not on how much mass sits just above vs. below 0.9."],
  { x: M, y: 6.42, w: W - 2 * M, h: 0.55, fontSize: 17 });
notes(s, "About 1 minute.\n\nNow the second question: is a task above 0.9? Here there is a basic problem. With k runs per task, the distribution of the counts depends on G only through its first k moments, even with unlimited tasks. So many different G's fit the data exactly equally well.\n\nFor a task that succeeded every time, I computed the answer under every G consistent with the data, and plotted the range: the largest answer minus the smallest. The x-axis is the number of runs.\n\nNavy is the posterior mean: its range is almost zero, because it needs just one moment beyond what the data reveal (Robbins' formula). Red is the lfdr at 0.9. On the left, when reliable tasks are well above 0.9, it settles down by 8 runs. On the right, when many tasks sit near 0.9, it can be anywhere from about 0 to 1 even with 16 runs: it depends on whether G's mass sits just above or just below 0.9, and the data cannot tell. All seven simulated G's are on backup slide 17.");

// ---------------------------------------------------------------- 8 overconfident
s = content("So plug-in \"reliable\" calls at 0.9 are overconfident", "Talk");
big(s, ".16–.19", "false-call rate vs. target .10 (simulation, many tasks near 0.9)", 0.9, 2.0, 5.4, RISK);
big(s, "76% → 67%", "predicted vs. observed: called tasks passing all 4 held-out runs (Sonnet retail)", 7.0, 2.0, 5.4, RISK);
bullets(s, ["Rules with guaranteed error control are honest, but make no calls with 10 or fewer runs per task."],
  { x: M, y: 5.6, w: W - 2 * M, h: 0.9, fontSize: 22 });
notes(s, "About 1 minute.\n\nWhat does that mean in practice? Two numbers.\n\nLeft: in simulations where I know the truth, 200 tasks drawn from a known G, the plug-in rule (lfdr under the fitted G) works well when reliable tasks are clearly above 0.9. But when many tasks sit near 0.9, 16 to 19% of its \"reliable\" calls are wrong, against a target of 10%. Even the rule that knows the true G makes no calls there; the plug-in makes them anyway. An independent re-run gave 13% for one of these settings, still above 10%.\n\nRight: on real data, fitted on 4 of Sonnet's 8 runs per task, the rule predicted that 76% of its \"reliable\" tasks would pass all 4 held-out runs. Only 67% did.\n\nThe safe alternatives go the other way [bullet]: rules with guaranteed error control, the binomial test with BH, and ASH's cautious prior make no calls at all with 10 or fewer runs. The full table is on backup slide 16.");

// ---------------------------------------------------------------- 9 margin
s = content("Ask a margin question instead: \"not below 0.85?\"", "Talk");
img(s, "figS2_margin_focus.png", M, 1.5, 8.2, 2.083);
text(s, [{ text: "Margin rule: ", options: { bold: true } }, { text: "call if P(θᵢ ≤ 0.85 | Xᵢ) ≤ 0.1." }],
  { x: 9.1, y: 1.6, w: 3.6, h: 1.0, fontSize: 18 });
big(s, "0.886", "held-out success of its calls (average over called tasks)", 9.1, 2.6, 3.6);
text(s, "Many tasks near 0.9. It answers a weaker question: \"not well below 0.9\".",
  { x: 9.1, y: 5.2, w: 3.6, h: 0.9, fontSize: 13, color: GREY });
notes(s, "About 1 minute.\n\nSo I changed the question. Instead of \"is the task above 0.9?\", ask \"is it unlikely to be below 0.85?\" That is a margin.\n\nThe plot is the same kind of range as before, for the hard case where many tasks sit near 0.9. These are ranges, not probabilities. Red, the sharp question: at 8 runs the range is 0.95, so the answer could be near 0 or near 1 depending on which compatible G is true. Amber, the margin question: only 0.20 at 8 runs. Navy, the posterior mean: zero. This matches Week 5's reading of the lfdr as the probability that an effect is small, rather than exactly zero.\n\nThe margin rule calls a task reliable if the probability it is below 0.85 is at most 0.1. On real data its calls together succeeded 88.6% of the time on held-out runs, above 0.85; that's an average over the called tasks, not a guarantee for each one. In simulation it had fewer error failures than the sharp rule (5 settings vs 10) and found more reliable tasks. It answers a weaker question, and says so.");

// ---------------------------------------------------------------- 10 correlation
s = content("Everything rests on runs being independent", "Talk");
text(s, "173 → 38", { x: M, y: 1.6, w: W - 2 * M, h: 1.8, fontSize: 96, bold: true, color: RISK, align: "center", valign: "bottom" });
text(s, [{ text: "calls at 0.9 across all datasets, if runs of a task have correlation ρ = 0.2", options: { fontSize: 24, breakLine: true } },
         { text: "(an assumed value for sensitivity, not an estimate)", options: { fontSize: 18, color: GREY } }],
  { x: M, y: 3.55, w: W - 2 * M, h: 1.1, align: "center" });
bullets(s, ["ρ cannot be estimated from the counts: a correlated model is just a binomial model with a different G (de Finetti). Like Week 5's empirical null, it must come from outside."],
  { x: M, y: 5.2, w: W - 2 * M, h: 1.3, fontSize: 21 });
notes(s, "About 45 seconds.\n\nThe biggest caveat: everything assumes the runs of a task are independent. To model correlation, I give each task a random per-run success probability around θᵢ; runs are then correlated with correlation ρ.\n\nThe big number: if I assume a correlation of just 0.2, which is a sensitivity value, not an estimate, the 173 tasks called reliable at 0.9 across all datasets fall to 38.\n\nAnd ρ can't be estimated from the counts: by de Finetti, a correlated model is just a binomial model with a different G, so the data fit equally well with ρ = 0. Like the empirical null in Week 5, it has to come from outside the data. Details are on backup slide 19.");

// ---------------------------------------------------------------- 11 adaptive
s = content("Extra runs for borderline tasks help only when G is clear", "Talk");
big(s, "0 → 23", "calls at 0.9, same budget of runs (Sonnet shop, 3 runs per task on average)", 0.9, 2.0, 5.4);
big(s, "0.90", "held-out success of those calls (95% CI 0.86–0.93)", 7.0, 2.0, 5.4);
bullets(s, ["No help when many tasks sit near 0.9, and estimating θᵢ gets slightly worse."],
  { x: M, y: 5.6, w: W - 2 * M, h: 0.9, fontSize: 22 });
notes(s, "About 45 seconds.\n\nLast finding: with a fixed budget of runs, could we give extra runs to the tasks whose status is most uncertain? Run every task a few times, then spend the rest on the borderline ones.\n\nOn real Sonnet data, with 3 runs per task on average: giving every task 3 runs made no calls at 0.9; the adaptive design made 23, averaged over 50 random splits, and those succeeded 90% of the time on the 4 held-out runs per task.\n\nThe caveat [bullet]: in simulation it helps a lot when G is clearly separated from 0.9, but not when many tasks sit near 0.9, and estimating θ gets slightly worse because the extra runs go to borderline tasks. Who gets extra runs depends only on runs already seen, so the likelihood is unchanged; but the guaranteed test then has to use only the first-stage runs. Details are on backup slide 20.");

// ---------------------------------------------------------------- 12 takeaways
s = content("Three takeaways", "Talk");
const tk = [
  ["EB improves each task's estimate.", " Better than raw rates in all 16 datasets, 6 models."],
  ["Sharp \"above 0.9\" calls from 4–8 runs are fragile.", " Ask the margin question instead."],
  ["Everything rests on independent runs,", " which the data cannot check."],
];
tk.forEach(([b, r], i) => {
  const y = 1.6 + i * 1.45;
  s.addShape(pres.shapes.OVAL, { x: M, y: y + 0.1, w: 0.75, h: 0.75, fill: { color: NAVY }, line: { color: NAVY }, objectName: "number " + (i + 1) });
  text(s, String(i + 1), { x: M, y: y + 0.1, w: 0.75, h: 0.75, fontSize: 24, bold: true, color: WHITE, align: "center", valign: "middle" });
  text(s, [{ text: b, options: { bold: true } }, { text: r }], { x: M + 1.1, y, w: W - 2 * M - 1.1, h: 0.95, fontSize: 24, valign: "middle" });
});
text(s, "Code, tests, figures: github.com/shikharsehgal1/agent-reliability-eb", { x: M, y: 6.3, w: W - 2 * M, h: 0.4, fontSize: 14, color: GREY, align: "center" });
notes(s, "About 30 seconds.\n\nThree takeaways. First, empirical Bayes improves each task's estimate: it beat raw rates in all 16 datasets across 6 models. Second, sharp \"above 0.9\" calls from 4 to 8 runs are fragile, because they depend on features of G the data can't see; ask the margin question instead. Third, everything rests on independent runs, which the data can't check.\n\nThank you. Code, tests and figures are on GitHub. Happy to take questions.");

// ================================================================ backup
pres.addSection({ title: "Backup" });
s = pres.addSlide({ masterName: "DARK", sectionTitle: "Backup" });
text(s, "Backup slides", { x: 1, y: 3.0, w: W - 2, h: 1.2, fontSize: 40, bold: true, color: WHITE, align: "center", valign: "middle" });
notes(s, "Divider. Don't present the backup slides; jump to one if a question needs it.");

s = backup("Data and assumptions");
bullets(s, [
  "τ-bench: GPT-4o (k = 4) and Claude 3.5 Sonnet (k = 8); 50 airline and 115 retail tasks.",
  "τ²-bench: Claude 3.7 Sonnet, GPT-4.1, GPT-4.1-mini, o4-mini (k = 4); airline, retail, telecom.",
  "16 model-by-domain datasets, 1,442 task–model pairs.",
  "The number of runs plays the role of precision in ASH, kᵢ ↔ 1/sᵢ²: the raw rate's standard error shrinks like 1/√kᵢ.",
  "Assumptions: runs of a task independent given θᵢ; tasks independent; kᵢ unrelated to θᵢ.",
  "Notation: τ = 0.9 (threshold); lfdrᵢ = P(θᵢ ≤ 0.9 | Xᵢ); q = 0.1 (cutoff); ρ = correlation between runs of a task.",
], { x: M, y: 1.4, w: W - 2 * M, h: 5.4, fontSize: 17 });
notes(s, "Backup: \"what exactly is the data / what are the assumptions?\"\n\nThe data in detail, the ASH analogy (kᵢ plays the role of 1/sᵢ²), the three assumptions, and the notation.");

s = backup("Estimating G and the comparison methods");
bullets(s, [
  "Beta prior: G = Beta(a, b), fitted by maximum likelihood. Shrinks towards the overall average.",
  "NPMLE: any G on a fine grid (Kiefer–Wolfowitz; like ASH without unimodality). Its Ĝ has a few clusters and shrinks each count towards the nearest one (GPT-4o retail: 3/4 → 0.87, as Ĝ has a cluster at 0.89).",
  "Compared with: raw rate Xᵢ/kᵢ; a Beta(1,1) prior with no borrowing; exact binomial test + BH or BY; a rule with guaranteed FDR (worst-case lfdr over a confidence set for G, Ignatiadis and Wager).",
  "Held-out error: the held-out rate y has noise θ(1−θ)/m; subtracting y(1−y)/(m−1) gives an unbiased estimate of MSE. Intervals: task bootstrap that refits G every time.",
  "NPMLE matched the Beta prior in 14 of 16 datasets; the no-borrowing Beta(1,1) prior beat the raw rate in only 3.",
], { x: M, y: 1.4, w: W - 2 * M, h: 5.4, fontSize: 16 });
notes(s, "Backup: \"how is G fitted / what did you compare against?\"\n\nThe Beta prior and the NPMLE; why the NPMLE's line is lumpy; the comparison methods, including the guaranteed rule (worst-case lfdr over a confidence set for G, Ignatiadis and Wager); how the held-out error is made unbiased; and the NPMLE and Beta(1,1) results.");

s = backup("Simulation: FDR and power");
text(s, "200 tasks, τ = 0.9, target error 0.1. Plug-in = lfdr under the fitted Ĝ.", { x: M, y: 1.3, w: W - 2 * M, h: 0.4, fontSize: 16 });
const hdr = (t) => ({ text: t, options: { bold: true, color: WHITE, fill: { color: NAVY } } });
s.addTable([
  [hdr("G"), hdr("k"), hdr("Oracle (knows G): FDR / power"), hdr("NPMLE plug-in: FDR / power")],
  ["Reliable tasks well separated", "10", ".008 / .79", ".018 / .84"],
  ["Mass near 0.9", "10", "0 / 0", { text: ".164* / .27", options: { bold: true, color: RISK } }],
  ["Mass near 0.9", "30", "0 / 0", { text: ".188 / .34", options: { bold: true, color: RISK } }],
], { x: M, y: 1.8, w: W - 2 * M, colW: [4.6, 0.9, 3.3, 3.33], fontFace: FONT, fontSize: 15, color: NAVY,
     border: { type: "solid", pt: 0.5, color: "C8CDD6" }, align: "left", valign: "middle", rowH: 0.42 });
text(s, "* .134 in an independent re-run with 1,000 replicates; still above 0.1.", { x: M, y: 3.6, w: W - 2 * M, h: 0.3, fontSize: 12, color: GREY });
bullets(s, [
  "Exact test + BH: no calls possible before k = 22 (a k/k task's p-value is 0.9^k); BH's cutoff is usually smaller still.",
  "Guaranteed rule: worst FDR 0.004, no calls at k ≤ 10. A likelihood-ratio confidence set helps only at k = 30 (power .41 vs .15).",
  "ASH's conservative prior (Week 4) fixes FDR under independence, but makes no τ-bench calls.",
  "Across 105 settings the plug-in rule's FDR was significantly above 0.1 in 10.",
], { x: M, y: 4.05, w: W - 2 * M, h: 2.8, fontSize: 15 });
notes(s, "Backup: \"show me the simulation numbers\"\n\nFDR is the fraction of \"reliable\" calls that are wrong; power is the fraction of truly reliable tasks found; the oracle is the lfdr rule using the true G. BH cannot make any call before 22 runs, because a perfect record's p-value is 0.9^k and BH's cutoff is usually smaller still. The plug-in's power beats the oracle's only because it makes too many wrong calls.");

s = backup("Identification across all seven simulated G");
img(s, "fig13_identification_postmean_vs_lfdr.png", 1.55, 1.25, 10.2, 1.923);
text(s, "Width = largest minus smallest answer over all G that reproduce the count distribution exactly. The posterior mean needs one moment beyond the data (Robbins), so it is nearly determined.",
  { x: M, y: 6.6, w: W - 2 * M, h: 0.5, fontSize: 13, color: GREY });
notes(s, "Backup: \"does this hold for other shapes of G?\"\n\nThe identification plot for all seven simulated G's. The posterior mean (blue) is nearly determined in every case; the lfdr at 0.9 (red) is not, and is worst when mass sits near 0.9.");

s = backup("Five questions about the same task");
img(s, "fig14_margin_identification.png", 1.75, 1.2, 9.8, 1.852);
text(s, "Margin rule over 105 settings: FDR (counting θ ≤ 0.85 as errors) significantly above 0.1 in 5 vs 10 for the sharp rule; power .52 vs .37. Like Week 5: lfdr really means \"effect is small\".",
  { x: M, y: 6.6, w: W - 2 * M, h: 0.5, fontSize: 13, color: GREY });
notes(s, "Backup: \"why 0.85? what about other questions?\"\n\nFive questions about the same task: the sharp lfdr at 0.9 (red), margins at 0.85 and 0.8 (orange, pink), the expected shortfall below 0.9 (purple), and the posterior mean (blue). The margin is much better identified in most cases; at 4 runs in one panel (\"Overlapping, 10%\") it is not. The 0.85 is a choice: the first margin the data answer well.");

s = backup("Correlated runs");
bullets(s, [
  "Model: each task has a random per-run success probability drawn from a Beta with mean θᵢ; runs are exchangeable with correlation ρ, and counts are beta-binomial.",
  "From counts alone, with G unrestricted, ρ = 0 always fits at least as well (de Finetti).",
  "Simulation (ρ = 0.3, k = 30): binomial NPMLE FDR 0.41–0.47; every rule fails, even guaranteed ones. NPMLE with the true ρ: FDR ≤ 0.16; with a wrong ρ: 0.25–0.37.",
  "Sonnet retail, assumed ρ: log-likelihood −223.9 → −224.2 from ρ = 0 to 0.3; posterior mean of an 8/8 task 0.95 → 0.81; NPMLE calls 41 → 0 at ρ = 0.2; margin calls stable until ρ = 0.3.",
], { x: M, y: 1.4, w: W - 2 * M, h: 5.4, fontSize: 17 });
notes(s, "Backup: \"tell me more about correlated runs\"\n\nThe beta-binomial model; why ρ = 0 always fits at least as well; the simulation, where every rule fails at ρ = 0.3; and Sonnet retail, where moving ρ from 0 to 0.3 barely changes the fit but changes the answers.");

s = backup("Adaptive allocation of runs");
bullets(s, [
  "Same total runs as giving every task the same k. Stage 1: a few runs each. Stage 2: extra runs for the tasks with the largest p(1−p), p = P(θ > 0.9 | X).",
  "Who gets more runs depends only on runs already seen, so the likelihood is unchanged: NPMLE and posteriors use all runs. The guaranteed test's confidence set treats tasks with the same k as a random sample, which selection breaks, so it uses stage-1 runs only.",
  "Simulation (n = 200; 4 runs each, then 8 more for the uncertain half): separated G: power .83 → .95 (oracle), .71 → .90 (NPMLE), FDR < .03. Mass near 0.9: NPMLE FDR still about .15; MSE for θ up to 53% higher. Guaranteed test: no calls.",
  "Sonnet shop: uniform 3 runs vs 2 runs + 2 more for the uncertain half; scored on 4 held-out runs, 50 random splits. MSE +0.012.",
], { x: M, y: 1.4, w: W - 2 * M, h: 5.4, fontSize: 16 });
notes(s, "Backup: \"how does the adaptive design work?\"\n\nEqual total budget; extra runs go to the tasks with the largest p(1−p). The likelihood is unaffected by the data-dependent choice, but the guaranteed test's confidence set is not, so it uses stage-1 runs only. Simulation and real-data details.");

s = backup("References");
text(s, [
  { text: "Data", options: { bold: true, breakLine: true } },
  { text: "Yao, Shinn, Razavi, Narasimhan (2024). τ-bench. arXiv:2406.12045. Results at commit 59a200c.", options: { bullet: { indent: 18 }, breakLine: true } },
  { text: "Barres, Dong, Ray, Si, Narasimhan (2025). τ²-bench. arXiv:2506.07982. Results at commit 989d328.", options: { bullet: { indent: 18 }, paraSpaceAfter: 10, breakLine: true } },
  { text: "Methods", options: { bold: true, breakLine: true } },
  { text: "Efron (2010). Large-Scale Inference. Two-groups model and lfdr.", options: { bullet: { indent: 18 }, breakLine: true } },
  { text: "Stephens (2017). False discovery rates: a new deal. Biostatistics. ASH.", options: { bullet: { indent: 18 }, breakLine: true } },
  { text: "Robbins (1956). An empirical Bayes approach to statistics. 3rd Berkeley Symposium.", options: { bullet: { indent: 18 }, breakLine: true } },
  { text: "Kiefer and Wolfowitz (1956); Koenker and Mizera (2014). The NPMLE of G.", options: { bullet: { indent: 18 }, breakLine: true } },
  { text: "Ignatiadis and Wager (2022). Confidence intervals for nonparametric empirical Bayes analysis. JASA.", options: { bullet: { indent: 18 }, breakLine: true } },
  { text: "Benjamini and Hochberg (1995); Benjamini and Yekutieli (2001). BH and BY.", options: { bullet: { indent: 18 } } },
], { x: M, y: 1.4, w: W - 2 * M, h: 5.4, fontSize: 16 });
notes(s, "Backup: \"where do the data and ideas come from?\"\n\nThe two benchmarks with the exact data versions used, and the methods papers behind each step.");

pres.writeFile({ fileName: out }).then((f) => console.log("Wrote " + f));
