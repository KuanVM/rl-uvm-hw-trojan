# RL-06: RB-01 loop check at 30 seeds, analysis fixed before the run

**Owner:** Minh Đức. **Run on:** Linux, Questa 2021.2_1 (the machine of the 2026-12-04 report).
**Status:** plan. This file and `scripts/rl_paired.py` are merged **before** the run, so the analysis is fixed before any result exists (protocol §13.5: no analysis change after seeing data).
**Sources:** progress report 2026-12-04 (`uvm/doc/report/RL_UVM_progress_report_2026-12-04.md`) §5.2 and §8 item 4; lab notebook ISSUE-013 and the RL-06 row of §1; scope §16.4 (E-1, E-2).

## 1. Purpose and limits

- Re-run the RB-01 matrix on one machine, one simulator version, one commit and one π₀ (ISSUE-013, P-4). The 2026-10-24 results mixed Questa 2024.1 and an older π₀, so they cannot be compared with the current code.
- Check that the loop works at the scale of a real campaign: every run `ok`, CRN check passes, no provenance mixing.
- Measure the per-seed spread of the results. This spread is needed to size the policy-selection runs (RL-04/05) and the G2 pilot (E-2).

RB-01 is a pseudo-target. Whatever the result, **it is not evidence about RL versus random** (protocol §13.5, "wrong evidence type"), and it is not reported as one.

## 2. Design

| Item | Value |
|---|---|
| Policies | `fixed` (B0, arm A0), `random` (B1), `ucb1` (c = 1.0) |
| Reward | `binary` (RB-01 hit in the test) |
| Seeds | 1–30; the same seed list for every policy (CRN, RL-11) |
| Budget | B = 200 tests per run, N = 40 transactions per test |
| DUT | `rtl/sync_fifo_clean.sv`, no defines |
| Runs | 3 × 30 = 90 |
| Code | `main` after this PR is merged, clean working tree (`git_commit` without `-dirty`) |

ε-greedy is left out on purpose: comparing policies is RL-04/05, with its own tuning budget (P-5).

## 3. Analysis (fixed now)

Per run, from the CSV:
- **hit tests:** number of tests out of B with `rb01_hit = 1`;
- **time to first hit:** the 1-based index of the first test with a hit; a run without a hit counts as B (restricted mean, RMST, protocol H1b).

Per pair of policies, paired by seed (`scripts/rl_paired.py`): mean paired difference, 95 % bootstrap CI, two-sided sign-flip permutation test, and the number of seeds where each policy is better.

- **Primary comparison:** `ucb1` minus `random`, hit tests.
- **Secondary (descriptive):** the same pair on time to first hit; `ucb1` minus `fixed`; `random` minus `fixed`.
- A seed whose run is not `ok` in `runs.csv` is rerun once, with the procedure of §4.1, so that `results/rl06` ends with one CSV and one `runs.csv` row per policy and seed. If the rerun fails too, that policy and seed are dropped from every pair that includes the policy (`rl_paired.py` excludes runs that are not `ok`), and the drop is reported.
- No result of this run changes the reward, the knobs or the policy parameters. Those are G0 items and are decided elsewhere.

## 4. Procedure (Linux, repository root)

```bash
git checkout main && git pull
git status --porcelain --untracked-files=no      # must print nothing
git rev-parse --short=12 HEAD                     # note the commit

vsim -c -do 'set RL_POLICIES {fixed random ucb1}; set RL_SEEDS {1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30}; set RL_TESTS 200; set RL_TXN 40; set RL_REWARD binary; set RL_DIR results/rl06; do run_rl.do'

grep -c ',ok,' results/rl06/runs.csv              # expect 90
python3 scripts/crn_check.py results/rl06          # expect VERDICT: CRN PASSED
python3 scripts/rl_summary.py results/rl06         # expect no "mix different" warning
python3 scripts/rl_paired.py results/rl06 --pairs ucb1:random,ucb1:fixed,random:fixed
```

`results/rl06` must be empty or absent before the run: `rl_paired.py` stops if a policy has the same seed twice.

Expected cost: about 3.3 ms per test (report, Figure 10), so well under a second of run phase per run, plus the design load. The whole matrix should take a few minutes.

### 4.1 Rerun of a failed run (fixed now)

If `grep -c ',ok,'` prints less than 90, then for each row of `results/rl06/runs.csv` whose `status` is not `ok` (policy P, seed S):

1. Move the failed run out of the campaign folder. It is kept for the report, but no tool reads it:
   ```bash
   mkdir -p results/rl06_failed
   mv results/rl06/rl_P_binary_sS.csv results/rl06/rl_P_binary_sS.log results/rl06_failed/
   ```
   A run that ended with `fatal` or `no_summary` may have no CSV; move the files that exist.
2. Move its row from `results/rl06/runs.csv` to `results/rl06_failed/runs_failed.csv` (with the header line), so that `runs.csv` keeps one row per policy and seed.
3. Rerun only that policy and seed, into the same folder, on the same commit with a clean tree:
   ```bash
   vsim -c -do 'set RL_POLICIES {P}; set RL_SEEDS {S}; set RL_TESTS 200; set RL_TXN 40; set RL_REWARD binary; set RL_DIR results/rl06; do run_rl.do'
   ```
   `run_rl.do` appends the new row to `runs.csv`.
4. Repeat the checks of §4 from `grep -c ',ok,'` on. `runs.csv` must have 90 rows.
5. If the rerun is not `ok` either, leave it in `results/rl06`: it stays in `runs.csv` as not `ok`, and `rl_paired.py` drops it from the pairs. There is no second rerun. Report both failures with their logs.

Without steps 1 and 2, the campaign folder would hold two rows, or two runs, for the same policy and seed, and the analysis tools would see a duplicate seed or a stale failed row.

## 5. Reporting

- A comment on the RL-06 PR or issue with the four outputs above, the commit and the simulator version.
- A lab-notebook entry (Quân, `docs/`), labelled "loop check on a pseudo-target, not a research result".
- `results/rl06` is not tracked by git (`/results/` in `.gitignore`); keep a zip of it alongside the notebook entry.
