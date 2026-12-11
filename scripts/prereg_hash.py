#!/usr/bin/env python3
# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-11: CRLF is read as LF before hashing (review #21: a Windows
#             checkout with core.autocrlf = true gave a different hash for the
#             same commit). The listed files are stored with LF in git, so the
#             value on an LF checkout does not change.
# 2026-12-10: Created (G0; protocol §15 "pre-registration hashes match the
#             artifacts used in each run", §18 "prereg_hash present").
#             Standard library only.
# =============================================================================
"""Usage: python3 scripts/prereg_hash.py [--list config/prereg_files.txt] [--verbose]

Prints a 16-hex-digit hash of the pre-registration artifacts listed in
config/prereg_files.txt (run from the repository root). The value is the first
16 hex digits of the SHA-256 of the text that `sha256sum <files>` prints, so it
can be checked without this script on an LF checkout (Linux, or Windows with
core.autocrlf = false):

    sha256sum $(grep -v '^#' config/prereg_files.txt | grep .) | sha256sum | cut -c1-16

Each file is hashed with CRLF read as LF, so a Windows checkout with
core.autocrlf = true gives the same value as Linux (the one-liner above does
not normalise and is only valid on an LF checkout).

run_rl.do and the Makefile call this script when RL_PREREG_HASH = auto, and
write the value into the prereg_hash column of every CSV row and of runs.csv.
--verbose also prints the per-file SHA-256 lines (for lab notebook §H).
Exit code 1 if a listed file is missing.
"""
import hashlib
import sys


def read_list(path):
    files = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#"):
                files.append(line)
    return files


def main(argv):
    if "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0
    lst = "config/prereg_files.txt"
    if "--list" in argv:
        lst = argv[argv.index("--list") + 1]
    files = read_list(lst)
    lines = []
    missing = []
    for p in files:
        try:
            with open(p, "rb") as f:
                # CRLF -> LF: same value on Windows (autocrlf) and Linux
                h = hashlib.sha256(f.read().replace(b"\r\n", b"\n")).hexdigest()
        except OSError:
            missing.append(p)
            continue
        lines.append(f"{h}  {p}\n")
    if missing:
        for p in missing:
            print(f"ERROR: listed file not found: {p}", file=sys.stderr)
        return 1
    digest = hashlib.sha256("".join(lines).encode("utf-8")).hexdigest()[:16]
    if "--verbose" in argv:
        sys.stdout.write("".join(lines))
    print(digest)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
