#!/usr/bin/env python3
# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-04: Created (RL-06). Paired comparison of RL policies by seed, using
#             the common random numbers of RL-11: with the same seed, two
#             policies receive the same stimulus whenever they choose the same
#             arm, so per-seed differences have less noise than unpaired ones.
#             Per run: hit tests out of B, and time to first hit restricted
#             to B (RMST; a run without a hit counts as B). Per pair of
#             policies: mean paired difference, bootstrap 95 % CI, two-sided
#             sign-flip permutation test, and seeds better / worse / tied.
#             A seed is dropped from a pair when either run is not "ok" in
#             runs.csv (protocol §13.5). Stops when a pair mixes git_commit,
#             simulator_version, method_version, reward_mode, dut_id, B or N,
#             or when the two runs of a seed do not share stim_seed (no CRN).
#             Standard library only; fixed RNG seeds, so the output is
#             reproducible.
# =============================================================================
"""Usage: python scripts/rl_paired.py <RL_DIR or "*.csv" pattern> [options]

Options:
  --target COL     0/1 column that marks a hit in a test   (default: rb01_hit)
  --pairs A:B,...  policy pairs to compare, A minus B       (default: every pair)
  --perm N         Monte Carlo permutations when seeds > 16 (default: 200000)
  --boot N         bootstrap resamples for the CI           (default: 10000)

Paired comparison of RL policies on a pseudo-target (RB-01 by default).
Loop check only: NOT a research result (protocol §13.5).
"""
import csv
import glob
import itertools
import os
import random
import statistics
import sys
from collections import defaultdict

PROV_COLS = ("git_commit", "simulator_version", "method_version", "reward_mode", "dut_id")
EXACT_MAX_SEEDS = 16


def expand(args):
    out = []
    for a in args:
        if os.path.isdir(a):
            out += sorted(glob.glob(os.path.join(a, "*.csv")))
        elif any(c in a for c in "*?["):
            out += sorted(glob.glob(a))
        else:
            out.append(a)
    return [p for p in out if os.path.basename(p) != "runs.csv"]


def read_runs(paths):
    """runs.csv of every folder that holds a CSV: run_id -> row."""
    runs = {}
    for d in sorted({os.path.dirname(p) or "." for p in paths}):
        rp = os.path.join(d, "runs.csv")
        if os.path.isfile(rp):
            with open(rp, newline="", encoding="utf-8") as f:
                for r in csv.DictReader(f):
                    runs[r["run_id"]] = r
    return runs


def load(paths, target):
    """policy -> seed -> run summary; plus excluded and unchecked runs."""
    runs_csv = read_runs(paths)
    data = defaultdict(dict)
    excluded, unchecked = [], []
    for p in paths:
        with open(p, newline="", encoding="utf-8") as f:
            rows = list(csv.DictReader(f))
        if not rows or target not in rows[0] or "stim_seed" not in rows[0]:
            print(f"Skipped {p}: empty, no '{target}' column or no stim_seed column")
            continue
        r0 = rows[0]
        policy, seed, run_id = r0["method"], int(r0["seed"]), r0["run_id"]
        meta = runs_csv.get(run_id)
        if meta is None:
            unchecked.append((policy, seed))
        elif meta.get("status") != "ok":
            excluded.append((policy, seed, meta.get("status")))
            continue
        if seed in data[policy]:
            sys.exit(f"ERROR: policy {policy} has seed {seed} twice ({p} and"
                     f" {data[policy][seed]['path']}). Use one folder per campaign.")
        hits = [i for i, r in enumerate(rows) if r[target] == "1"]
        b = len(rows)
        data[policy][seed] = {
            "path": p,
            "B": b,
            "N": meta.get("txn", "NA") if meta else "NA",
            "hits": len(hits),
            # tests until the first hit, 1-based; a run without a hit is censored at B
            "t_first": hits[0] + 1 if hits else b,
            "censored": not hits,
            "stim0": r0["stim_seed"],
            "prov": {c: r0.get(c, "NA") for c in PROV_COLS},
        }
    return data, excluded, unchecked


def check_pair(a, b, seeds, data):
    """Stop if the two policies cannot be paired."""
    problems = []
    for s in seeds:
        ra, rb = data[a][s], data[b][s]
        for c in PROV_COLS:
            if ra["prov"][c] != rb["prov"][c]:
                problems.append(f"seed {s}: {c} differs ({ra['prov'][c]} vs {rb['prov'][c]})")
        for c in ("B", "N"):
            if ra[c] != rb[c]:
                problems.append(f"seed {s}: {c} differs ({ra[c]} vs {rb[c]})")
        if ra["stim0"] != rb["stim0"]:
            problems.append(f"seed {s}: stim_seed of test 0 differs, the runs are not CRN-paired")
    for c in PROV_COLS:
        vals = {data[p][s]["prov"][c] for p in (a, b) for s in seeds}
        if len(vals) > 1:
            problems.append(f"the seeds mix different {c}: {sorted(vals)}")
    if problems:
        print(f"ERROR: {a} vs {b} cannot be compared:")
        for m in sorted(set(problems))[:10]:
            print(f"   {m}")
        sys.exit(1)


def sign_flip_p(d, n_perm, rng):
    """Two-sided p-value of mean(d) = 0 under random sign flips of the paired differences."""
    n = len(d)
    obs = abs(sum(d))
    if all(x == 0 for x in d):
        return 1.0, "exact"
    if n <= EXACT_MAX_SEEDS:
        count = sum(1 for signs in itertools.product((1, -1), repeat=n)
                    if abs(sum(s * x for s, x in zip(signs, d))) >= obs - 1e-12)
        return count / 2 ** n, "exact"
    count = sum(1 for _ in range(n_perm)
                if abs(sum(x if rng.random() < 0.5 else -x for x in d)) >= obs - 1e-12)
    return (count + 1) / (n_perm + 1), f"Monte Carlo, {n_perm} permutations"


def fmt_p(p):
    return f"= {p:.4f}" if p >= 1e-4 else "< 0.0001"


def boot_ci(d, n_boot, rng):
    n = len(d)
    means = sorted(statistics.fmean(rng.choices(d, k=n)) for _ in range(n_boot))
    return means[int(0.025 * n_boot)], means[int(0.975 * n_boot) - 1]


def compare(a, b, data, n_perm, n_boot):
    seeds = sorted(set(data[a]) & set(data[b]))
    only = sorted(set(data[a]) ^ set(data[b]))
    print(f"== {a} minus {b}: {len(seeds)} paired seeds"
          + (f" (seeds in one policy only, not used: {only})" if only else ""))
    if len(seeds) < 2:
        print("   fewer than 2 paired seeds: nothing to test")
        return
    check_pair(a, b, seeds, data)
    r0 = data[a][seeds[0]]
    print(f"   B={r0['B']} N={r0['N']} | " + ", ".join(f"{c}={r0['prov'][c]}" for c in PROV_COLS))
    for metric, label, better in (("hits", "hit tests out of B", "higher"),
                                  ("t_first", "tests to first hit, restricted to B (RMST)", "lower")):
        d = [data[a][s][metric] - data[b][s][metric] for s in seeds]
        # fixed RNG per comparison: the same input always gives the same output
        rng = random.Random(f"{a}|{b}|{metric}")
        p, how = sign_flip_p(d, n_perm, rng)
        lo, hi = boot_ci(d, n_boot, rng)
        a_better = sum(1 for x in d if (x > 0 if better == "higher" else x < 0))
        b_better = sum(1 for x in d if (x < 0 if better == "higher" else x > 0))
        ma = statistics.fmean(data[a][s][metric] for s in seeds)
        mb = statistics.fmean(data[b][s][metric] for s in seeds)
        print(f"   {label} ({better} is better):")
        print(f"      mean {a}={ma:.2f}  {b}={mb:.2f}  paired diff={statistics.fmean(d):+.2f}"
              f"  95% bootstrap CI [{lo:+.2f}, {hi:+.2f}]")
        print(f"      seeds where {a} is better / worse / tied: {a_better} / {b_better} /"
              f" {len(d) - a_better - b_better}   sign-flip p {fmt_p(p)} ({how})")
    cens_a = sum(data[a][s]["censored"] for s in seeds)
    cens_b = sum(data[b][s]["censored"] for s in seeds)
    print(f"   runs without any hit (censored at B): {a}={cens_a}, {b}={cens_b}")


def main(argv):
    target, pairs, n_perm, n_boot, paths = "rb01_hit", None, 200000, 10000, []
    it = iter(argv)
    for x in it:
        if x == "--target":
            target = next(it)
        elif x == "--pairs":
            pairs = [tuple(p.split(":")) for p in next(it).split(",")]
        elif x == "--perm":
            n_perm = int(next(it))
        elif x == "--boot":
            n_boot = int(next(it))
        else:
            paths.append(x)
    paths = expand(paths)
    if not paths:
        sys.exit("No CSV file found.")
    print("Paired loop check on a pseudo-target. NOT a research result (protocol §13.5).")
    data, excluded, unchecked = load(paths, target)
    for pol, seed, st in sorted(excluded):
        print(f"EXCLUDED: {pol} seed {seed} status={st} (infrastructure failure; rerun it)."
              f" The seed is dropped from every pair with {pol}.")
    if unchecked:
        print(f"WARNING: {len(unchecked)} runs are not in runs.csv, their status cannot be checked"
              f" (still used): {sorted(unchecked)[:10]}")
    policies = sorted(data)
    print(f"Target column: {target} | policies: {policies}")
    if pairs is None:
        pairs = list(itertools.combinations(policies, 2))
    for a, b in pairs:
        if a not in data or b not in data:
            print(f"== {a} minus {b}: policy missing in the input")
            continue
        compare(a, b, data, n_perm, n_boot)


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help"):
        sys.exit(__doc__)
    main(sys.argv[1:])
