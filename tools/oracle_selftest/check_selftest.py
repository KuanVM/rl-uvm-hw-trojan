#!/usr/bin/env python3
# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-23: Column renamed detector_event -> rb01_events (reward v0.2).
# 2026-12-10: Created (G0 draft §3, P-3). Checks the output of the oracle
#             plumbing self-test (selftest_oracle.sv + scripts/oracle_join.py).
# =============================================================================
"""Usage: python3 tools/oracle_selftest/check_selftest.py JOINED_DIR

For every joined CSV in JOINED_DIR, the self-test oracle fires on RB-01, so
for every test:
    trojan_activated_oracle == rb01_hit
    activation_count        == rb01_events   (= number of RB-01 events)
Prints the number of tests checked and of tests with an activation, and exits
with code 1 on any mismatch.
"""
import csv
import glob
import os
import sys


def main(argv):
    if not argv or "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0 if argv else 2
    files = sorted(f for f in glob.glob(os.path.join(argv[0], "rl_*.csv")))
    if not files:
        print("ERROR: no joined CSV found")
        return 1
    n = act = bad = 0
    for f in files:
        with open(f, newline="", encoding="utf-8") as fh:
            for r in csv.DictReader(fh):
                n += 1
                act += r["trojan_activated_oracle"] == "1"
                if (r["trojan_activated_oracle"] != r["rb01_hit"]
                        or r["activation_count"] != r["rb01_events"]):
                    bad += 1
                    if bad <= 10:
                        print(f"MISMATCH {os.path.basename(f)} test {r['test_id']}: "
                              f"oracle={r['trojan_activated_oracle']}/{r['activation_count']} "
                              f"csv={r['rb01_hit']}/{r['rb01_events']}")
    print(f"{len(files)} runs, {n} tests, {act} tests with an activation, {bad} mismatches")
    print("SELFTEST PASSED" if bad == 0 and act > 0 else "SELFTEST FAILED")
    return 0 if bad == 0 and act > 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
