#!/bin/sh
# Download the public tau-bench historical trajectories (MIT license) at a pinned
# commit. Read-only download from GitHub; nothing is uploaded.
set -eu
SHA=59a200c6d575d595120f1cb70fea53cef0632f6b
BASE="https://raw.githubusercontent.com/sierra-research/tau-bench/$SHA"
mkdir -p data/raw/tau_bench
for f in gpt-4o-airline.json gpt-4o-retail.json sonnet-35-new-airline.json sonnet-35-new-retail.json; do
  [ -f "data/raw/tau_bench/$f" ] || curl -sSfL -o "data/raw/tau_bench/$f" "$BASE/historical_trajectories/$f"
done
[ -f data/raw/tau_bench/LICENSE ] || curl -sSfL -o data/raw/tau_bench/LICENSE "$BASE/LICENSE"
echo "tau-bench files in data/raw/tau_bench (commit $SHA)"

# tau^2-bench (Barres et al. 2025; MIT license): per-trial results of the original paper
# (June 2025 task sets), 4 trials per task, for four models on airline, retail and
# telecom. Only the default-setting files are used. Pinned commit; large files (~330 MB).
SHA2=989d3285ae669e49503324bdb9981bf14fccedeb
BASE2="https://raw.githubusercontent.com/sierra-research/tau2-bench/$SHA2"
mkdir -p data/raw/tau2_bench
for m in claude-3-7-sonnet-20250219:default gpt-4.1-2025-04-14:default gpt-4.1-mini-2025-04-14:base o4-mini-2025-04-16:default; do
  model=${m%%:*}; setting=${m##*:}
  for dom in airline retail telecom; do
    f="${model}_${dom}_${setting}_gpt-4.1-2025-04-14_4trials.json"
    [ -f "data/raw/tau2_bench/$f" ] || curl -sSfL -o "data/raw/tau2_bench/$f" "$BASE2/data/tau2/results/final/$f"
  done
done
[ -f data/raw/tau2_bench/LICENSE ] || curl -sSfL -o data/raw/tau2_bench/LICENSE "$BASE2/LICENSE"
echo "tau2-bench files in data/raw/tau2_bench (commit $SHA2)"
