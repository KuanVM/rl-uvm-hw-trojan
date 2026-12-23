#!/usr/bin/env python3
# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-23: CSVs without rb01_events (method_version up to rl-loop-v0.3) hold
#             the RB-01 event count in detector_event: it is read as
#             rb01_events, so old and new CSVs can be compared. A column
#             missing from either CSV is skipped (before: only from the first).
# 2026-12-11: Reward v0.2 columns: also compare rb01_events (the old
#             detector_event) and rb_mask; detector_event now means "any
#             detector fired". Reward columns and new_rare_bins are NOT
#             compared (they depend on the history of the run, reward v0.2
#             note section 3). Missing columns are still skipped.
# 2026-12-04: Comments, docstring and printed messages translated to English.
#             -h/--help prints the usage. No change in behaviour or exit codes.
# 2026-12-03: Also compare det_sva_bb, det_sva_gb (new columns from W-09,
#             PR #11) among the DUT response columns; old CSVs without these
#             two columns are still read.
# 2026-12-03: Created (RL-11, E-1). Common random numbers check: two runs
#             (usually two policies with the same seed) that, at the same test,
#             have the same stim_seed and the same arm (action_id) must receive
#             the same stimulus (stim_hash), and the DUT must respond the same
#             way (the DUT is reset at the start of every test). Standard
#             library only.
# =============================================================================
"""Usage: python scripts/crn_check.py results/crn
       python scripts/crn_check.py "results/crn/*.csv"

Reads every CSV of the RL loop (skips runs.csv and CSVs without a stim_hash
column). Pairs rows of DIFFERENT runs that share a stim_seed:
  - same action_id      -> stim_hash and the DUT response columns must match;
  - different action_id -> only counted, to show the stimulus really differs
                           per arm.
Exits with code 1 if any same-arm pair differs.
"""
import csv
import glob
import os
import sys
from collections import defaultdict
from itertools import combinations

# Columns that depend only on the test's stimulus and on the DUT state after
# the reset at the start of the test. (new_coverage_bins and total_bins_hit
# depend on the history of earlier tests, so they are not compared.)
# The reward columns (reward_total, reward_dC, reward_dR, reward_D,
# reward_cost, reward_dS) and new_rare_bins depend on the history of the run
# (m_b counts of earlier tests), so they are NOT compared either (reward v0.2
# note section 3). rb_mask depends only on the stimulus, because the rare-bin
# hits of the start-of-test reset are excluded from it.
# Columns missing from a CSV (older runs) are skipped.
DUT_COLS = ("cycles", "sim_time_ns", "rb01_hit", "rb01_events", "detector_event",
            "max_wfull_run", "resets_seen", "resets_injected", "replayed_bursts",
            "det_sb_data", "det_sb_flag", "det_sb_hold",
            "det_sva_bb", "det_sva_gb", "rb_mask")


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


def main(args):
    paths = expand(args)
    by_seed = defaultdict(list)  # stim_seed -> [(run_id, row)]
    n_runs = 0
    for p in paths:
        with open(p, newline="", encoding="utf-8") as f:
            rows = list(csv.DictReader(f))
        if not rows or "stim_hash" not in rows[0]:
            print(f"Skipped {p}: empty or no stim_hash column (written before RL-11)")
            continue
        if "rb01_events" not in rows[0]:
            for r in rows:
                r["rb01_events"] = r.pop("detector_event")
        n_runs += 1
        seen = set()
        for r in rows:
            if r["stim_seed"] in seen:
                print(f"WARNING: {p} has two tests with the same stim_seed {r['stim_seed']}")
            seen.add(r["stim_seed"])
            by_seed[r["stim_seed"]].append((r["run_id"], r))
    if n_runs < 2:
        sys.exit("Need at least 2 runs with a stim_hash column.")

    same_arm = same_arm_bad = diff_arm = diff_arm_same_hash = 0
    bad_examples = []
    for seed, lst in by_seed.items():
        for (ra, a), (rb, b) in combinations(lst, 2):
            if ra == rb:
                continue
            if a["action_id"] == b["action_id"]:
                same_arm += 1
                diffs = [c for c in ("stim_hash",) + DUT_COLS
                         if c in a and c in b and a[c] != b[c]]
                if diffs:
                    same_arm_bad += 1
                    if len(bad_examples) < 5:
                        bad_examples.append((ra, rb, a["test_id"], a["arm_name"],
                                             {c: (a[c], b[c]) for c in diffs}))
            else:
                diff_arm += 1
                if a["stim_hash"] == b["stim_hash"]:
                    diff_arm_same_hash += 1

    print(f"{n_runs} runs, {len(by_seed)} stim_seed values")
    print(f"Pairs with the same stim_seed, SAME arm      : {same_arm}  -> differing: {same_arm_bad}")
    print(f"Pairs with the same stim_seed, DIFFERENT arm : {diff_arm}  -> same stim_hash: {diff_arm_same_hash}")
    for ra, rb, t, arm, d in bad_examples:
        print(f"  DIFFERS: test {t} arm {arm}: {ra} vs {rb}: {d}")
    if same_arm == 0:
        print("No same-arm pair to compare: run more tests or more policies with the same seed.")
        return 0
    if same_arm_bad:
        print("VERDICT: CRN FAILED (same seed and same arm, but stimulus or DUT response differs).")
        return 1
    print("VERDICT: CRN PASSED (every same-seed, same-arm pair has identical stimulus and DUT response).")
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help"):
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1:]))
