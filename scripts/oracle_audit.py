#!/usr/bin/env python3
# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-10: Created (G0 draft §3, protocol §15, scope §16.1 P-3). Replaces
#             the grep of G0 draft §3, which fails on comments (fifo_rl_test.sv
#             documents the oracle join in comments) and did not cover every
#             file compiled into the simulation. Standard library only.
# =============================================================================
"""Usage: python3 scripts/oracle_audit.py [DIR ...]

Static oracle-isolation audit. The bandit runs inside the simulator (scope
§16.5 X-1), so isolation is enforced by code: no file of the Blue testbench
(agent, sequences, observer, coverage, scoreboard, reward, top) may refer to
the evaluation oracle or to Trojan instrumentation.

Scans every *.sv / *.svh / *.v file in the given directories (default:
uvm/fifo_uvm), with comments removed (// ... and /* ... */; string literals
are kept, so $fopen("...oracle...") is still caught), for these words, case
insensitive: oracle, trojan, trojan_activated.

Prints every hit as file:line and exits with code 1 if there is any hit;
prints "ORACLE AUDIT PASS" and exits with 0 otherwise. Run in CI on every push
(.github/workflows/oracle_audit.yml) and by Red before every campaign.
"""
import glob
import os
import re
import sys

PATTERN = re.compile(r"oracle|trojan", re.IGNORECASE)
EXTS = (".sv", ".svh", ".v")


def strip_comments(text):
    """Remove // and /* */ comments, keep string literals and line numbers."""
    out = []
    i, n = 0, len(text)
    in_str = False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
            i += 1
        elif c == '"':
            in_str = True
            out.append(c)
            i += 1
        elif text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            block = text[i:(n if j < 0 else j + 2)]
            out.append("\n" * block.count("\n"))
            i = n if j < 0 else j + 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    dirs = argv or ["uvm/fifo_uvm"]
    files = []
    for d in dirs:
        if not os.path.isdir(d):
            print(f"ERROR: not a directory: {d}", file=sys.stderr)
            return 2
        for ext in EXTS:
            files += glob.glob(os.path.join(d, "**", "*" + ext), recursive=True)
    files = sorted(set(files))
    if not files:
        print("ERROR: no source file found", file=sys.stderr)
        return 2
    hits = 0
    for p in files:
        with open(p, encoding="utf-8", errors="replace") as f:
            code = strip_comments(f.read())
        for ln, line in enumerate(code.splitlines(), 1):
            if PATTERN.search(line):
                hits += 1
                print(f"{p}:{ln}: {line.strip()}")
    print(f"{len(files)} files scanned in {', '.join(dirs)}")
    if hits:
        print(f"ORACLE AUDIT FAIL: {hits} reference(s) outside comments")
        return 1
    print("ORACLE AUDIT PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
