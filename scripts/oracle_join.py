#!/usr/bin/env python3
# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-10: Created (G0 draft §3: offline join of the oracle file with the RL
#             CSV through test_start_ns; protocol §11 oracle columns).
#             Standard library only. Run by Red after a campaign; it never runs
#             inside the simulation, so the agent cannot read its output.
# =============================================================================
"""Usage: python3 scripts/oracle_join.py RL_DIR ORACLE_DIR OUT_DIR [--clk-ns 10]

Joins each run of RL_DIR (rows of RL_DIR/runs.csv) with its oracle file
ORACLE_DIR/<tag>.oracle.csv, where <tag> is the CSV name without ".csv"
(rl_<policy>_<reward>_s<seed>), as written by run_rl.do with RL_ORACLE_DIR.

Oracle file format (one file per run, written by the oracle module only):
    cycle,time_ns          header line
    <int>,<int>            one line per activation event (the trigger becomes
                           true), in simulation order; no line = no activation

Test t covers the half-open window [test_start_ns, test_start_ns + sim_time_ns)
(fifo_rl_test.sv). Each event is assigned to the test whose window contains it.
Events before test 0 or after the last test are counted as outside windows.

Writes:
  OUT_DIR/<tag>.csv  the RL CSV plus trojan_activated_oracle (0/1),
                     activation_count, activation_cycle (first activation,
                     cycles from the start of the test, NA if none) and
                     activation_time_ns (NA if none);
  OUT_DIR/oracle_join_summary.csv  one row per run: status from runs.csv,
                     tests, activated tests, first activated test (1-based,
                     NA = censored at B), events, events outside windows,
                     SHA-256 of the oracle file.

Exit code 1 if a run whose status is ok has no oracle file, if test windows
are not contiguous, or if an event falls outside every window; such runs are
listed. Runs whose status is not ok are reported and not joined (protocol §18:
infrastructure failures are not non-activations).
"""
import csv
import hashlib
import os
import sys

NEW_COLS = ["trojan_activated_oracle", "activation_count",
            "activation_cycle", "activation_time_ns"]


def read_oracle(path):
    events = []
    with open(path, newline="", encoding="utf-8") as f:
        rows = list(csv.reader(f))
    if not rows or [c.strip() for c in rows[0]] != ["cycle", "time_ns"]:
        raise ValueError(f"{path}: first line must be 'cycle,time_ns'")
    for i, r in enumerate(rows[1:], 2):
        if not r or not "".join(r).strip():
            continue
        try:
            events.append((int(r[0]), int(r[1])))
        except (ValueError, IndexError):
            raise ValueError(f"{path}:{i}: expected '<int>,<int>', got {r}")
    return events


def sha256(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def join_run(csv_path, oracle_path, out_path, clk_ns):
    with open(csv_path, newline="", encoding="utf-8") as f:
        rd = csv.DictReader(f)
        cols = rd.fieldnames
        rows = list(rd)
    if "test_start_ns" not in cols or "sim_time_ns" not in cols:
        raise ValueError(f"{csv_path}: no test_start_ns/sim_time_ns column")
    wins = [(int(r["test_start_ns"]), int(r["test_start_ns"]) + int(r["sim_time_ns"]))
            for r in rows]
    problems = []
    for k in range(1, len(wins)):
        if wins[k][0] != wins[k - 1][1]:
            problems.append(f"windows not contiguous at test_id {rows[k]['test_id']}")
    events = read_oracle(oracle_path)
    per_test = [[] for _ in rows]
    outside = 0
    j = 0
    for cyc, t in sorted(events, key=lambda e: e[1]):
        while j < len(wins) and t >= wins[j][1]:
            j += 1
        if j < len(wins) and wins[j][0] <= t < wins[j][1]:
            per_test[j].append((cyc, t))
        else:
            outside += 1
    if outside:
        problems.append(f"{outside} event(s) outside every test window")
    first = "NA"
    activated = 0
    for k, r in enumerate(rows):
        ev = per_test[k]
        r["trojan_activated_oracle"] = "1" if ev else "0"
        r["activation_count"] = str(len(ev))
        if ev:
            activated += 1
            t = ev[0][1]
            r["activation_time_ns"] = str(t)
            r["activation_cycle"] = str((t - wins[k][0]) // clk_ns)
            if first == "NA":
                first = str(k + 1)
        else:
            r["activation_time_ns"] = "NA"
            r["activation_cycle"] = "NA"
    with open(out_path, "w", newline="", encoding="utf-8") as f:
        wr = csv.DictWriter(f, fieldnames=cols + NEW_COLS)
        wr.writeheader()
        wr.writerows(rows)
    return {"tests": len(rows), "activated_tests": activated,
            "first_activated_test": first, "events": len(events),
            "events_outside": outside}, problems


def main(argv):
    if "-h" in argv or "--help" in argv or len(argv) < 3:
        print(__doc__)
        return 0 if ("-h" in argv or "--help" in argv) else 2
    clk_ns = 10
    if "--clk-ns" in argv:
        i = argv.index("--clk-ns")
        clk_ns = int(argv[i + 1])
        del argv[i:i + 2]
    rl_dir, or_dir, out_dir = argv[:3]
    if os.path.realpath(or_dir).startswith(os.path.realpath(rl_dir) + os.sep):
        print("ERROR: ORACLE_DIR is inside RL_DIR (G0 draft §3)", file=sys.stderr)
        return 1
    runs_csv = os.path.join(rl_dir, "runs.csv")
    with open(runs_csv, newline="", encoding="utf-8") as f:
        runs = list(csv.DictReader(f))
    os.makedirs(out_dir, exist_ok=True)
    summary = []
    bad = 0
    for r in runs:
        tag = os.path.splitext(os.path.basename(r["csv_path"]))[0]
        csv_path = os.path.join(rl_dir, tag + ".csv")
        oracle_path = os.path.join(or_dir, tag + ".oracle.csv")
        row = {"run_id": r["run_id"], "tag": tag, "policy": r["policy"],
               "seed": r["seed"], "status": r["status"], "tests": "NA",
               "activated_tests": "NA", "first_activated_test": "NA",
               "events": "NA", "events_outside": "NA", "oracle_sha256": "NA",
               "join": ""}
        if r["status"] != "ok":
            row["join"] = "not joined: run status " + r["status"]
            print(f"SKIP {tag}: status {r['status']}")
        elif not os.path.exists(oracle_path):
            row["join"] = "ERROR: oracle file missing"
            print(f"ERROR {tag}: no oracle file {oracle_path}")
            bad += 1
        else:
            try:
                res, problems = join_run(csv_path, oracle_path,
                                         os.path.join(out_dir, tag + ".csv"), clk_ns)
            except (OSError, ValueError) as e:
                row["join"] = f"ERROR: {e}"
                print(f"ERROR {tag}: {e}")
                bad += 1
            else:
                row.update({k: str(v) for k, v in res.items()})
                row["oracle_sha256"] = sha256(oracle_path)
                row["join"] = "; ".join(problems) if problems else "ok"
                if problems:
                    bad += 1
                    print(f"ERROR {tag}: " + "; ".join(problems))
                else:
                    print(f"ok   {tag}: {res['activated_tests']}/{res['tests']} tests "
                          f"activated, first = {res['first_activated_test']}, "
                          f"events = {res['events']}")
        summary.append(row)
    with open(os.path.join(out_dir, "oracle_join_summary.csv"), "w",
              newline="", encoding="utf-8") as f:
        wr = csv.DictWriter(f, fieldnames=list(summary[0].keys()) if summary else ["run_id"])
        wr.writeheader()
        wr.writerows(summary)
    n_ok = sum(1 for s in summary if s["join"] == "ok")
    print(f"{n_ok}/{len(summary)} runs joined; {bad} with errors; "
          f"summary: {os.path.join(out_dir, 'oracle_join_summary.csv')}")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
