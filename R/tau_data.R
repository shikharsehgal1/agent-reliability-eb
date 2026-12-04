# Public repeated-run agent data (downloaded by scripts/fetch_tau_bench.sh).
#
#  * tau-bench (Yao et al. 2024), historical trajectories: GPT-4o (k = 4) and Claude 3.5
#    Sonnet (k = 8) on airline and retail. A list of records with task_id, trial, reward.
#  * tau^2-bench (Barres et al. 2025), results of the original paper: Claude 3.7 Sonnet,
#    GPT-4.1, GPT-4.1-mini and o4-mini on airline, retail and telecom, k = 4. A list with
#    $simulations, each with task_id, trial and reward_info$reward.
# Both are MIT-licensed. Rewards are 0/1 in every file (checked on read).

tau_datasets <- function(root = "data/raw") {
  f1 <- list.files(file.path(root, "tau_bench"), pattern = "json$", full.names = TRUE)
  f2 <- list.files(file.path(root, "tau2_bench"), pattern = "json$", full.names = TRUE)
  b1 <- sub("\\.json$", "", basename(f1))
  b2 <- basename(f2)
  model1 <- c("gpt-4o" = "GPT-4o", "sonnet-35-new" = "Claude 3.5 Sonnet")
  model2 <- c("claude-3-7-sonnet-20250219" = "Claude 3.7 Sonnet", "gpt-4.1-2025-04-14" = "GPT-4.1",
              "gpt-4.1-mini-2025-04-14" = "GPT-4.1-mini", "o4-mini-2025-04-16" = "o4-mini")
  d1 <- data.frame(path = f1, name = b1, bench = rep("tau", length(f1)),
                   model = unname(model1[sub("-(airline|retail)$", "", b1)]),
                   domain = sub(".*-", "", b1), stringsAsFactors = FALSE)
  m2 <- sub("_(airline|retail|telecom)_.*", "", b2)
  dom2 <- sub("^[^_]*_([a-z]+)_.*", "\\1", b2)
  d2 <- data.frame(path = f2, name = paste0("tau2-", m2, "-", dom2), bench = rep("tau2", length(f2)),
                   model = unname(model2[m2]), domain = dom2, stringsAsFactors = FALSE)
  d <- rbind(d1, d2)
  d$label <- sprintf("%s%s, %s", ifelse(d$bench == "tau2", "τ² ", ""), d$model, d$domain)
  d
}

# J x k matrix of 0/1 outcomes (rows = tasks, columns = trials).
read_runs <- function(path) {
  d <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  recs <- if (!is.null(d$simulations)) d$simulations else d
  get_reward <- function(r) if (!is.null(r$reward_info)) r$reward_info$reward else r$reward
  runs <- data.frame(task = vapply(recs, function(r) as.character(r$task_id), ""),
                     trial = vapply(recs, function(r) as.numeric(r$trial), 0),
                     reward = vapply(recs, function(r) as.numeric(get_reward(r)), 0))
  stopifnot(all(runs$reward %in% c(0, 1)), !anyDuplicated(runs[, c("task", "trial")]))
  Y <- unclass(xtabs(reward ~ task + trial, runs))
  stopifnot(all(table(runs$task) == ncol(Y)))   # every task has every trial
  Y
}
