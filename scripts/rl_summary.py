#!/usr/bin/env python3
# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-11: Reward v0.2 columns, per group and only when the columns exist:
#             mean of each reward component over all tests (total, dC, dR, D,
#             cost) and the number of tests hitting each rare bin RB01..RB13
#             (from rb_mask). Older CSVs give the same output as before.
# 2026-12-04: Comments, docstring and printed messages translated to English.
#             -h/--help prints the usage. No change in behaviour or output values.
# 2026-12-03: RL-06 preparation (protocol §13.5: an infrastructure failure must
#             not count as "no hit"). Runs whose status in runs.csv is not "ok"
#             are EXCLUDED from every RB-01 statistic (first_hit, number of hit
#             tests, arm selection counts) and listed separately with their
#             status. Runs missing from runs.csv are still counted, with a
#             warning (their status cannot be checked). Warns when two CSVs in
#             the same group share a seed (before, the later file silently
#             replaced the earlier one). The header line prints the number of
#             valid / excluded seeds.
# 2026-12-03: RL-08/RL-09 (P-4, E-4). Group by (method, reward, dut_id).
#             Warn when a group mixes runs with different git_commit,
#             simulator_version, method_version, policy_params or B (for
#             example a results/rl folder holding old and new results). Read
#             runs.csv (if present) to print simulation speed (cycles/second),
#             time per test, and the number of runs that did not end "ok"
#             (infrastructure failures, counted separately).
# 2026-10-24: Accept a folder or a *.csv pattern and expand it (PowerShell on
#             Windows does not glob like bash). Skip empty/broken CSV files
#             instead of stopping.
# 2026-10-13: Created. Summarises the RL loop CSVs: per policy, the number of
#             tests until the first RB-01 hit (censored = NA if never hit) and
#             the number of tests that hit RB-01 within the budget, across
#             seeds. Standard library only.
# =============================================================================
"""Usage: python scripts/rl_summary.py results/rl
       python scripts/rl_summary.py "results/rl/*.csv"

Loop check against the pseudo-target RB-01 only. NOT a research result.
Runs whose status in runs.csv is not "ok" are excluded from the statistics
(protocol §13.5).
"""
import csv
import glob
import os
import statistics
import sys
from collections import defaultdict


PROV_COLS = ("git_commit", "simulator_version", "method_version", "policy_params")
# reward v0.2 components (column, printed name)
COMP_COLS = (("reward_total", "total"), ("reward_dC", "dC"), ("reward_dR", "dR"),
             ("reward_D", "D"), ("reward_cost", "cost"))
NUM_RB = 13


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
        if not os.path.isfile(rp):
            continue
        with open(rp, newline="", encoding="utf-8") as f:
            for r in csv.DictReader(f):
                runs[r["run_id"]] = r
    return runs


def to_float(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


def main(paths):
    paths = expand(paths)
    if not paths:
        sys.exit("No CSV file found.")
    runs = defaultdict(dict)  # (method, reward_mode, dut_id) -> seed -> (first_hit, n_hit, n_tests, arm_counts)
    prov = defaultdict(lambda: defaultdict(set))  # key -> provenance column -> {values}
    cyc = defaultdict(dict)  # key -> seed -> (run_id, total cycles)
    excluded = defaultdict(list)  # key -> [(seed, run_id, status)]: infrastructure failure, not counted
    no_status = defaultdict(list)  # key -> [seed]: missing from runs.csv
    src = defaultdict(dict)  # key -> seed -> CSV path (detects duplicate seeds)
    comp = defaultdict(dict)  # key -> seed -> ([sum per component], n tests)  (reward v0.2 columns)
    rbc = defaultdict(dict)  # key -> seed -> ([tests hitting RB01..RB13], n tests)  (rb_mask)
    run_rows = read_runs(paths)
    for p in paths:
        try:
            with open(p, newline="", encoding="utf-8") as f:
                rows = list(csv.DictReader(f))
        except OSError as e:
            print(f"Skipped {p}: {e}")
            continue
        if not rows or "rb01_hit" not in rows[0]:
            print(f"Skipped {p}: empty or wrong format")
            continue
        key = (rows[0]["method"], rows[0]["reward_mode"], rows[0].get("dut_id", "NA"))
        seed = rows[0]["seed"]
        run_id = rows[0].get("run_id", "NA")
        status = run_rows.get(run_id, {}).get("status")
        if status is not None and status != "ok":
            excluded[key].append((seed, run_id, status))
            continue
        if seed in src[key]:
            print(f"WARNING: {p} has the same seed {seed} as {src[key][seed]} in the same group;"
                  f" only the later file is kept")
        src[key][seed] = p
        if status is None:
            no_status[key].append(seed)
        for c in PROV_COLS:
            prov[key][c].add(rows[0].get(c, "(no column)"))
        cyc[key][seed] = (rows[0]["run_id"],
                          sum(int(r["cycles"]) for r in rows if r.get("cycles", "").isdigit()))
        first = next((int(r["test_id"]) for r in rows if r["rb01_hit"] == "1"), None)
        n_hit = sum(r["rb01_hit"] == "1" for r in rows)
        arms = defaultdict(int)
        for r in rows:
            arms[r["arm_name"]] += 1
        runs[key][seed] = (first, n_hit, len(rows), arms)
        if all(c in rows[0] for c, _ in COMP_COLS):
            comp[key][seed] = ([sum(float(r[c]) for r in rows) for c, _ in COMP_COLS], len(rows))
        else:
            comp[key].pop(seed, None)
        if "rb_mask" in rows[0]:
            cnt = [0] * NUM_RB
            for r in rows:
                m = r["rb_mask"]
                for k in range(NUM_RB):
                    if m[1 + k] == "1":
                        cnt[k] += 1
            rbc[key][seed] = (cnt, len(rows))
        else:
            rbc[key].pop(seed, None)

    for key in sorted(set(runs) | set(excluded)):
        method, reward, dut = key
        seeds = runs.get(key, {})
        exc = excluded.get(key, [])
        if not seeds:
            print(f"== {method} / reward={reward} / dut={dut}: 0 valid seeds")
            print(f"   EXCLUDED {len(exc)} runs not ok (infrastructure failure, protocol §13.5):"
                  f" {[(s, st) for s, _, st in exc]}")
            continue
        firsts = [v[0] for v in seeds.values()]
        hit_firsts = [x for x in firsts if x is not None]
        n_hits = [v[1] for v in seeds.values()]
        budget = max(v[2] for v in seeds.values())
        print(f"== {method} / reward={reward} / dut={dut}: {len(seeds)} valid seeds, B={budget}"
              + (f", {len(exc)} runs excluded" if exc else ""))
        if exc:
            print(f"   EXCLUDED from statistics (status not ok, infrastructure failure, protocol §13.5):"
                  f" {[(s, st) for s, _, st in sorted(exc)]} -> rerun these seeds")
        if no_status.get(key):
            print(f"   WARNING: seeds {sorted(no_status[key])} are not in runs.csv,"
                  f" their status cannot be checked (still counted)")
        mixed = {c: sorted(v) for c, v in prov[key].items() if len(v) > 1}
        if len({v[2] for v in seeds.values()}) > 1:
            mixed["B (number of tests)"] = sorted({str(v[2]) for v in seeds.values()})
        for c, vals in mixed.items():
            print(f"   WARNING: the seeds mix different {c}: {vals} -> cannot be pooled")
        if not mixed:
            print("   provenance: " + ", ".join(f"{c}={next(iter(prov[key][c]))}" for c in PROV_COLS))
        print(f"   first_hit_test per seed: {[('NA' if x is None else x) for x in firsts]}")
        if hit_firsts:
            print(f"   median first_hit (seeds with a hit only): {statistics.median(hit_firsts)}"
                  f"  | seeds without a hit (censored): {firsts.count(None)}")
        print(f"   tests hitting RB-01 out of B: mean={statistics.mean(n_hits):.1f}"
              f"  min={min(n_hits)}  max={max(n_hits)}")
        tot = defaultdict(int)
        for v in seeds.values():
            for a, c in v[3].items():
                tot[a] += c
        share = ", ".join(f"{a}:{c}" for a, c in sorted(tot.items()))
        print(f"   times each arm was chosen (all seeds): {share}")
        # reward v0.2 columns (only when every seed of the group has them)
        if comp.get(key) and set(comp[key]) == set(seeds):
            n_t = sum(v[1] for v in comp[key].values())
            means = [sum(v[0][i] for v in comp[key].values()) / n_t for i in range(len(COMP_COLS))]
            print("   reward components (mean over all tests): "
                  + " ".join(f"{name}={m:.4f}" for (_, name), m in zip(COMP_COLS, means)))
        if rbc.get(key) and set(rbc[key]) == set(seeds):
            n_t = sum(v[1] for v in rbc[key].values())
            tot_rb = [sum(v[0][k] for v in rbc[key].values()) for k in range(NUM_RB)]
            print(f"   tests hitting each rare bin (all seeds, {n_t} tests): "
                  + " ".join(f"RB{k + 1:02d}:{tot_rb[k]}" for k in range(NUM_RB)))
        # E-4: measured cost (needs runs.csv)
        matched = [(run_rows.get(rid), n_cyc, seeds[s][2]) for s, (rid, n_cyc) in cyc[key].items()]
        matched = [m for m in matched if m[0] is not None]
        if matched:
            good = [(to_float(m[0]["run_wall_s"]), to_float(m[0]["load_wall_s"]), m[1], m[2])
                    for m in matched if m[0].get("status") == "ok"]
            good = [g for g in good if g[0]]
            if good:
                tot_wall = sum(g[0] for g in good)
                tot_cyc = sum(g[2] for g in good)
                tot_tests = sum(g[3] for g in good)
                loads = [g[1] for g in good if g[1] is not None]
                line = (f"   cost ({len(good)} ok runs): {tot_cyc / tot_wall:,.0f} cycles/s,"
                        f" {tot_wall / tot_tests * 1000:.1f} ms/test (run phase only)")
                if loads:
                    line += f", mean design load {statistics.mean(loads):.1f} s"
                print(line)
        elif run_rows:
            print("   cost: could not match run_id with runs.csv")


if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help"):
        sys.exit(__doc__)
    main(sys.argv[1:])
