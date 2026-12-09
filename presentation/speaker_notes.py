# Speaker notes for slides_revised, written once and used twice:
#   python3 presentation/speaker_notes.py
# rewrites the notes section of presentation_with_speaker_notes.tex and the notes
# constants (N1..N16) in build_pptx.js. Each slide's notes say which rubric part it
# serves, what to say (in plain words), a key to every symbol or label on its plot,
# and short answers to likely questions.
import json
import re
from pathlib import Path

HERE = Path(__file__).parent

S = [
 dict(n=1, time="15 seconds", rubric="Problem (opening)",
  say=["Hi, I'm Shikhar. My project is about AI agents: programs that carry out tasks like changing a flight booking. They don't always succeed, so my question is: can we tell which individual tasks an agent will get right with high probability, from only a few attempts at each?"]),
 dict(n=2, time="1 minute", rubric="Problem, explained to a friend",
  say=["A company tests an AI agent on a list of tasks, say 100 customer-service requests. The agent is random: the same request can work one time and fail the next.",
       "Benchmarks report one number, like \"it succeeds 70% of the time\". But if I'm deploying it, I want to know which tasks I can hand it. It might be nearly perfect on some and useless on others.",
       "The catch is that each task is only tried 4 or 8 times. With 8 tries, one lucky or unlucky try moves that task's success rate by 12.5 points. So a task that went 8 for 8 might really be a 95% task, or an 80% task that got lucky.",
       "So the question [the box]: from those few tries, estimate each task's chance of success, and pick out the ones above 90%."],
  plain="It's like judging basketball players from 8 free throws each. Going 8 for 8 doesn't prove someone is a 90% shooter."),
 dict(n=3, time="1 minute", rubric="Approach: the model",
  say=["To make this precise: each task i has a true success probability, θᵢ. That's the number we can't see directly. We run the task kᵢ times and count Xᵢ successes, which, given θᵢ, is a binomial count.",
       "Across tasks, the θᵢ follow some distribution G. G is the shape of how hard the tasks are: how many easy ones, how many hard ones. A task is \"reliable\" if θᵢ is above τ = 0.9.",
       "This is the Week 4 set-up: many units, each with a true value and a noisy measurement of it. θᵢ plays the role of µ, and the number of runs plays the role of precision, 1/sᵢ².",
       "The data, at the bottom, are public run-by-run results from two agent benchmarks, τ-bench and τ²-bench: 16 datasets, each one model on one domain such as airline or retail customer service, 1,442 tasks in all."],
  key=["θᵢ: task i's true success probability. Xᵢ: number of successes. kᵢ: number of runs.",
       "G: the distribution of θ across tasks. \"iid\": each task's θ is drawn independently from G.",
       "The bar \"|\" means \"given\": Xᵢ given θᵢ is binomial.",
       "τ = 0.9: the reliability threshold."],
  asked=[("What are you assuming?", "Runs of a task are independent given θᵢ, tasks are independent, and the number of runs doesn't depend on how good the task is. The first one matters most (slide 10).")]),
 dict(n=4, time="1 minute 15 seconds", rubric="Approach: what I do, why it suits the problem, where the ideas come from",
  say=["The approach is empirical Bayes, in three steps.",
       "Step 1: use all the tasks together to estimate G, the spread of difficulty. Two ways: assume G is a Beta distribution, a smooth curve with two parameters, fitted by maximum likelihood; or let G be any shape, using the nonparametric MLE. That's like ASH from Week 4, but without forcing G to have one peak.",
       "Step 2: use the estimated G as the prior for each task, and estimate θᵢ by its posterior mean. That pulls each noisy rate toward what's typical.",
       "Step 3: for each task compute the local false discovery rate, lfdr: the posterior probability that the task is really at or below 0.9. Call it reliable if that is under 0.1.",
       "Why this suits the problem: we have many tasks, each measured badly, but they share structure. Borrowing strength across them is exactly what empirical Bayes is for, the same reason it works for the 6,000 genes in the prostate data.",
       "Where the ideas come from: the lfdr and the two-groups model are Efron's, Weeks 1 to 3; ASH and the structural model, Week 4; Robbins' empirical Bayes and the NPMLE, Week 5. The 0.1 cutoff is the Week 2 cost argument: it means a false \"reliable\" costs nine times as much as missing a good task.",
       "I compare against the raw rate, a flat Beta(1,1) prior that doesn't borrow, the exact binomial test with BH, and a rule with guaranteed error control."],
  plain="Instead of judging each player only from their own 8 shots, you also use what you know about players in general.",
  key=["MLE: maximum likelihood estimate. NPMLE: nonparametric MLE, where G can be any shape.",
       "lfdr = P(θᵢ ≤ 0.9 | Xᵢ). c = 0.1: the cutoff for declaring success.",
       "BH / BY: Benjamini-Hochberg and Benjamini-Yekutieli FDR procedures."]),
 dict(n=5, time="45 seconds", rubric="Findings (plot)",
  say=["Here is step 2 on real data. Each panel is one model on one domain. Every method pulls extreme rates inward: a task that went 4 for 4 is no longer estimated at 100%.",
       "It's pulled in more for GPT-4o, with 4 tries, than for Sonnet, with 8. Fewer tries means less trust in the raw number, just like ASH shrinks noisier estimates more."],
  key=["Panels: GPT-4o airline and retail (4 runs per task); Claude 3.5 Sonnet airline and retail (8 runs).",
       "x-axis: the raw success rate x/k. y-axis: the estimated success probability.",
       "Each point is one possible count (for example 3 out of 4). Point size = how many tasks had that count (\"tasks with this count\").",
       "Dark grey line: the raw rate x/k (MLE), i.e. no shrinkage.",
       "Green: unpooled Beta(1,1), a flat prior with no borrowing. Orange: Beta-binomial EB. Blue: NPMLE EB.",
       "Dashed horizontal line: the 0.9 threshold."],
  asked=[("Why does the blue line jump around, and even go up?", "The NPMLE's G is a few clumps, and it pulls each count toward the nearest clump. For GPT-4o retail there's a clump at 0.89, so 3 out of 4 is pulled up to 0.87.")]),
 dict(n=6, time="1 minute", rubric="Findings (justified with held-out data)",
  say=["Does the shrinking actually help? There's no answer key: we never see a task's true rate. So I split each task's runs in half, fit on one half, and check against the other.",
       "The held-out half is noisy itself, so I subtract that noise, which gives a fair estimate of each method's average squared error.",
       "Result: with the Beta prior, error was 17 to 40% lower than the raw rate, in all 16 datasets, and every interval excludes 1, which would mean no improvement. The nonparametric version did as well in 14 of 16. The flat prior that doesn't borrow helped in only 3, so the gain really comes from learning from the other tasks."],
  key=["One row per dataset (model, domain). \"τ²\" marks τ²-bench.",
       "x-axis: held-out MSE relative to the raw rate, i.e. the method's error divided by the raw rate's error. Below 1 = better.",
       "Vertical grey line at 1: same error as the raw rate.",
       "Dots: estimates. Horizontal bars: 95% intervals from a bootstrap over tasks that refits G every time, because all tasks share one fitted G.",
       "Green: unpooled Beta(1,1). Orange: Beta-binomial EB. Blue: NPMLE EB."],
  asked=[("How is the error estimate unbiased?", "The held-out rate y has extra noise θ(1−θ)/m. y(1−y)/(m−1) estimates that without bias, so subtracting it leaves the MSE.")]),
 dict(n=7, time="1 minute", rubric="Findings (plot): why \"above 0.9?\" can't be answered",
  say=["Now the second question: is a task above 0.9? Here there's a basic limit. With only k tries per task, the data only reveal a rough summary of G, its first k moments, like its average and spread. Many different G's fit the data exactly equally well.",
       "So I took a task that succeeded every time, computed the answer under every G that fits, and plotted how much it can change.",
       "The posterior mean, in navy, barely changes: it's nearly pinned down, because it needs only one moment beyond what the data give (Robbins' formula). But \"is it above 0.9?\", in red, can swing from near 0 to near 1, especially when many tasks sit near 0.9. It depends on whether G's mass is just above or just below 0.9, and the data can't see that."],
  plain="8 for 8 fits a world where many tasks are 0.92 and a world where many are 0.88. The averages look identical; the yes/no answer flips.",
  key=["Left panel: a G where reliable tasks are well above 0.9. Right panel: a G with many tasks near 0.9.",
       "x-axis: runs per task (2, 4, 8, 16), for a task that succeeded every time.",
       "y-axis: range of possible answers = largest minus smallest answer across all G that give exactly the same data distribution.",
       "Navy: posterior mean. Red: lfdr, i.e. \"is it above 0.9?\"."]),
 dict(n=8, time="1 minute", rubric="Findings (justified by simulation and real data)",
  say=["What does that do in practice? I ran simulations where I know the truth: 200 tasks from a known G.",
       "First row of the table: when reliable tasks are clearly above 0.9, the plug-in rule, which uses the estimated G as if it were true, works fine: 1.8% wrong calls, close to the oracle that knows G.",
       "Rows two and three: when many tasks are near 0.9, the oracle sensibly makes no calls, but the plug-in still does, and 16 to 19% of them are wrong, against a 10% target.",
       "The safe alternatives go the other way: the binomial test with BH can't call anything until 22 tries, and the guaranteed rule calls nothing with 10 or fewer.",
       "And on real data: fitted on 4 of Sonnet's 8 tries, the rule predicted 76% of its \"reliable\" tasks would pass all 4 held-out tries. Only 67% did."],
  key=["G column: the true distribution used in the simulation. k: runs per task.",
       "FDR: share of \"reliable\" calls that were wrong. Power: share of truly reliable tasks that were found.",
       "Oracle: the lfdr rule using the true G. NPMLE plug-in: the same rule using the estimated G.",
       "Red numbers: above the 0.1 target."],
  asked=[("The plug-in's power (.27) beats the oracle's (0). Isn't that good?", "No: it gets that power only by making too many wrong calls."),
         ("Why 22?", "A task that succeeds every time has p-value 0.9^k, which only drops below 0.1 once k ≥ 22."),
         ("Is .164 solid?", "An independent re-run with 1,000 replicates gave .134, still above 0.1.")]),
 dict(n=9, time="1 minute", rubric="Findings (plot) and a link to Week 5",
  say=["So I changed the question. Instead of \"is it above 0.9?\", ask \"is it unlikely to be below 0.85?\", i.e. not well below the bar. That's a margin.",
       "The bars show how much each answer can change, for the hard case with many tasks near 0.9. Red, the sharp question: at 8 tries the answer could vary by 0.95. Amber, the margin question: only 0.20. Navy, the posterior mean: zero.",
       "This is the Week 5 idea that an lfdr really answers \"is the effect small?\", not \"is it exactly zero?\".",
       "The margin rule calls a task if the chance it's below 0.85 is at most 10%. On real held-out runs, its calls succeeded 88.6% of the time on average, above 0.85."],
  key=["x-axis: runs per task (4, 8, 16), for a task that succeeded every time, with many tasks near 0.9.",
       "y-axis: range of possible answers, as on slide 7. The number on each bar is that range.",
       "Red: \"Above 0.9?\" = Pr(θ ≤ 0.90 | X). Amber: the margin, Pr(θ ≤ 0.85 | X). Navy: the posterior mean.",
       "These are ranges, not probabilities."],
  asked=[("Why 0.85?", "It's a choice: the first margin the data answer well. The trade-off is that it answers a weaker question."),
         ("Is 0.886 a guarantee for each task?", "No, it's the average over the called tasks.")]),
 dict(n=10, time="45 seconds", rubric="Findings: the main limitation",
  say=["The biggest caveat. Everything assumes the tries of a task are independent, like separate coin flips. But if an agent tends to fail the same way again and again, tries are correlated. Call that correlation ρ.",
       "The big number: if I assume ρ = 0.2, which is an assumption, not an estimate, the tasks called reliable at 0.9 drop from 173 to 38.",
       "And the data can't tell us ρ: for the counts, with G unrestricted, a correlated model gives exactly the same data as an independent model with a different G (de Finetti). So, like the empirical null in Week 5, it has to come from outside the data."],
  plain="If a player's shots come in streaks, 8 for 8 tells you less.",
  key=["ρ: correlation between two tries of the same task.",
       "Beta-binomial: a binomial count with extra spread from that correlation."]),
 dict(n=11, time="45 seconds", rubric="Findings",
  say=["Last: with a fixed budget of tries, should we give extra tries to borderline tasks? Run everything a few times, then spend the rest where the answer is uncertain.",
       "In simulation, when tasks are clearly separated from 0.9, power jumps, from .71 to .90 for the NPMLE, with no extra errors. But when many tasks sit near 0.9, it doesn't fix the problem: about 15% of calls are still wrong.",
       "On real Sonnet data with the same total tries, spreading them evenly made no calls at 0.9; the adaptive version made 23, and those succeeded 90% of the time on held-out tries."],
  key=["n: number of tasks. Power and FDR as on slide 8.",
       "95% CI: bootstrap interval over tasks."],
  asked=[("Doesn't choosing which tasks get more tries bias things?", "Who gets extra tries depends only on data already seen, so the likelihood is unchanged. But the guaranteed test then has to use only the first-stage tries.")]),
 dict(n=12, time="30 seconds", rubric="Findings (conclusions), then Questions",
  say=["To sum up. Empirical Bayes really helps estimate each task's success rate: better than raw rates in all 16 datasets.",
       "But with 4 to 8 tries, you can't be confident which tasks are above 90%: plug-in rules over-claim and safe rules claim nothing. What you can answer is whether a task is well below 0.9.",
       "And everything rests on tries being independent, which the data can't check. Thank you, happy to take questions."]),
 dict(n=13, time="backup", rubric="Questions",
  say=["Divider. Don't present the backup slides; jump to one if a question needs it."]),
 dict(n=14, time="backup", rubric="Questions: \"does this hold for other shapes of G?\"",
  say=["The same plot as slide 7, for all seven simulated G's. The posterior mean is nearly determined in every case; the lfdr at 0.9 is not, and is worst when mass sits near 0.9."],
  key=["Each panel: one simulated G (named in its title). x-axis: runs per task. y-axis: width of the identified set (largest minus smallest answer).",
       "Blue: posterior mean. Orange-red: lfdr at 0.9."]),
 dict(n=15, time="backup", rubric="Questions: \"why 0.85? what about other questions?\"",
  say=["The same idea as slide 9, for all seven G's and five questions about the same task. The margin is much better identified in most cases; at 4 runs in one panel (\"Overlapping, 10%\") it is not. Over 105 simulation settings the margin rule went over the error target in 5 settings versus 10 for the sharp rule, with power .52 versus .37."],
  key=["Red: Pr(θ ≤ 0.90 | X). Orange: Pr(θ ≤ 0.85 | X). Pink: Pr(θ ≤ 0.80 | X).",
       "Purple: expected shortfall E[(0.9 − θ)+ | X], how far below 0.9 the task is expected to fall. Blue: posterior mean E[θ | X]."]),
 dict(n=16, time="backup", rubric="Approach: where the ideas and data come from",
  say=["The two benchmarks with the exact data versions used, and the methods papers behind each step."]),
]


def plain_text(s):
    out = [f"[{s['time']}]  RUBRIC: {s['rubric']}", "", "SAY:"] + s["say"]
    if s.get("plain"):
        out += ["", "PLAIN VERSION: " + s["plain"]]
    if s.get("key"):
        out += ["", "PLOT / SYMBOL KEY:"] + ["- " + k for k in s["key"]]
    if s.get("asked"):
        out += ["", "IF ASKED:"] + [f"- {q} {a}" for q, a in s["asked"]]
    return "\n".join(out)


MATH = [("θᵢ", r"$\theta_i$"), ("Xᵢ", r"$X_i$"), ("kᵢ", r"$k_i$"), ("sᵢ²", r"$s_i^2$"), ("τ²", r"$\tau^2$"),
        ("θ", r"$\theta$"), ("τ", r"$\tau$"), ("ρ", r"$\rho$"), ("µ", r"$\mu$"), ("≤", r"$\le$"), ("≥", r"$\ge$"),
        ("−", r"$-$"), ("0.9^k", r"$0.9^k$"), ("E[(0.9 $-$ $\theta$)+ | X]", r"$E[(0.9-\theta)_+ \mid X]$")]


def tex(t):
    t = t.replace("%", r"\%").replace("&", r"\&")
    t = re.sub(r'"([^"]*)"', r"``\1''", t)
    for a, b in MATH:
        t = t.replace(a, b)
    return t.replace("[the box]", r"\emph{[the box]}")


def tex_block(s):
    parts = [r"\textbf{Rubric:} " + tex(s["rubric"]) + r"\par"]
    parts += [tex(p) + r"\par" for p in s["say"]]
    if s.get("plain"):
        parts.append(r"\textbf{Plain version:} " + tex(s["plain"]) + r"\par")
    if s.get("key"):
        parts.append(r"\textbf{Plot and symbol key:}\begin{itemize}\setlength{\itemsep}{0pt}" +
                     "".join(r"\item " + tex(k) for k in s["key"]) + r"\end{itemize}")
    if s.get("asked"):
        parts.append(r"\textbf{If asked:}\begin{itemize}\setlength{\itemsep}{0pt}" +
                     "".join(r"\item \emph{" + tex(q) + "} " + tex(a) for q, a in s["asked"]) + r"\end{itemize}")
    return f"\\slide{{{s['n']}}}{{{s['time']}}}{{%\n" + "\n\n".join(parts) + "}\n"


# 1. LaTeX notes document.
p = HERE / "presentation_with_speaker_notes.tex"
doc = p.read_text()
start = doc.index(r"\begin{center}")
intro = r"""\begin{center}
{\Large\bfseries Presentation with speaker notes}\\[4pt]
STAT 27855 final presentation, Shikhar Sehgal\\[2pt]
\small 10 minutes: 12 main slides, then backup slides 13--16 for questions. Times are a guide; speak from the notes, don't read them.
\end{center}

\textbf{The whole talk in one sentence:} empirical Bayes reliably improves estimates of how good an agent is at each task, but with only a few runs per task it cannot reliably say which tasks are above 90\%, so ask about a margin instead.

\textbf{Rubric map (3 points each).}
\begin{itemize}
\item \textbf{Problem} (slides 1--2): explained for a friend outside the class, with the free-throw analogy.
\item \textbf{Approach} (slides 3--4): what I do, why empirical Bayes suits many noisy tasks, and where each idea comes from (Weeks 1--5; references on slide 16).
\item \textbf{Findings} (slides 5--12): each claim with its evidence. Every figure slide has a key to every axis, colour and symbol.
\item \textbf{Questions}: ``If asked'' answers on each page, plus backup slides 14--16 and \texttt{qa\_prep.md}.
\end{itemize}

"""
doc = doc[:start] + intro + "".join(tex_block(s) + "\n" for s in S) + "\\end{document}\n"
p.write_text(doc)

# 2. PowerPoint notes constants.
j = HERE / "build_pptx.js"
js = j.read_text()
js = re.sub(r"// Speaker notes, slide by slide\.\n(const N\d+ = .*\n)+", "", js)
consts = "// Speaker notes, slide by slide (generated by speaker_notes.py).\n" + \
         "".join(f"const N{s['n']} = {json.dumps(plain_text(s), ensure_ascii=False)};\n" for s in S)
marker = "// ---------------------------------------------------------------- 1 title"
js = js.replace(marker, consts + "\n" + marker, 1)
j.write_text(js)
print("Wrote notes for", len(S), "slides")
