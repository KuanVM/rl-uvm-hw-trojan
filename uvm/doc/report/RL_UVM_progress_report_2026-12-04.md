# Progress report: RL-guided UVM stimulus for rare-trigger Hardware Trojans

**Period:** 2026-08-25 to 2026-12-04
**Team:** Vũ Minh Quân (Blue, repository admin), Minh Đức, GitHub `duknm` (Blue, RL loop). Red role: open (DEC-017).
**Advisor:** TS. Nguyễn Hoàng Dũng
**Repository:** `KuanVM/rl-uvm-hw-trojan`, `main` @ `e5c1112` (PRs #1–#14).
**Evidence:** every result screenshot in this report was captured by the team from Questa 2021.2_1 on Linux on 2026-12-04. None is redrawn. Figures 1–9 were run on commit `6b134ae` (PR #11, before PRs #13–#14). A rerun of regression and bug injection on `main` with PRs #13–#14 gave the same results: 35/35 PASS, and identical bug reports apart from the date. All figures are captured.

---

## 1. Summary

1. **Research question.** Can a reinforcement-learning policy that chooses UVM stimulus activate Hardware Trojans with rarer triggers than handwritten and random verification, under the same simulation budget and with identical checkers? (scope §1.1–1.2)
2. **Design decisions.** The study design is fixed in `docs/01`–`04` (v0.3.x): threat model, rarity sweep, baselines B-H and B0–B5, metrics, interpretation rules and completion criteria. The team took decisions DEC-014 to DEC-018:
   - RL chooses knob vectors; it does not write testbench code.
   - Each DUT gets one handwritten suite, frozen at G0.
   - Three DUTs: FIFO, RS232 UART and wb_conmax.
   - A separate Red role.
3. **First DUT ready for G0 (FIFO).** The synchronous FIFO (8 bit × 32) has a handwritten UVM testbench with seven tests. The checkers are split into black-box and gray-box. On 35 runs: 35 PASS, 100 % on every coverage metric, and every one of the 5 injected bugs is caught in 5 of 5 seeds by at least one directed test (§4).
4. **RL loop.**
   - It runs end to end inside the same testbench: bandit agent, 10 knob presets, CSV logging with provenance, separate RNG streams for agent and stimulus (common random numbers), and exclusion of failed runs.
   - It has been checked only against a pseudo-target (RB-01). No research claim has been made yet (§5).
5. **Not done yet.**
   - The FIFO G0 record is not signed.
   - No Red has been found, so no Trojan exists yet.
   - DUTs 2 and 3 have not started.
   - The 30-seed run RL-06 is still to be run.

---

## 2. Timeline

| Date | Work | Where |
|---|---|---|
| 2026-08-25 | Repository created; first research protocol; AES-128 core as an early candidate | initial commits |
| 2026-09-18 → 10-07 | First UVM environment for the FIFO (interface, driver, sequencer, monitor, sequences); milestone 1 | commits up to `1670954` |
| 2026-09-23 / 09-25 | Advisor review. Decisions DEC-001 to DEC-013:<br>- FIFO used only as a pipeline host<br>- evaluation-only oracle<br>- two-tier Trojan suite<br>- AES dropped from main metrics<br>- rarity sweep 10⁻³ to 10⁻⁶<br>- pre-registration and Blue/Red roles | `docs/04` decision log |
| 2026-10-24 | RL loop infrastructure: knob vector and 10 presets, knob sequence, bandit (fixed, random, UCB1, ε-greedy), RL observer with 45 spec bins, CSV logger; RB-01 loop check | PR #1 (Đức) |
| 2026-11-16 | Handwritten UVM testbench for `sync_fifo`; RTL with 5 bug-injection switches; regression, bug-injection and GUI scripts; FIFO plan v1.1 | PR #2 (Quân) |
| 2026-11-25 | Original scoreboard restored (data, flag and hold checks) | PR #3 (Quân) |
| 2026-11-27 | One top `tb_top` with SVA for both the handwritten and the RL flows; before this, the RL flow ran without assertions (ISSUE-008, ISSUE-014) | PR #4 (Đức) |
| 2026-11-26 / 11-27 | Docs v0.3:<br>- evaluation method, interpretation rules, completion criteria<br>- decisions DEC-014 to DEC-018<br>- `docs/` protected (admin is code owner) | PRs #5, #6 (Quân) |
| 2026-12-03 | Single RL configuration file; provenance columns (git commit, simulator, policy parameters); `runs.csv` with status and wall time | PR #7 (Đức) |
| 2026-12-03 | Simulator build artifacts removed from git | PR #8 (Quân) |
| 2026-12-03 | FIFO checkers ready for G0:<br>- black-box and gray-box SVA groups<br>- 13 rare-bin covers<br>- directed tests T07, T11, T12<br>- FIFO plan v1.3 | PR #11 (Quân) |
| 2026-12-04 | Literature review v0.4; G0 pre-registration draft and protocol v0.3.2 | PRs #10, #12 (Quân) |
| 2026-12-04 | Separate RNG streams for agent and stimulus, with a common-random-numbers check | PR #13 (Đức) |
| 2026-12-04 | Failed runs excluded from RL statistics | PR #14 (Đức) |
| 2026-12-04 | All 2026-12-03 results rerun by hand in Questa and captured (§4, §5); RL loop comments and messages translated to English, with identical CSV output | this report; PR #15 (review by Đức) |

---

## 3. Study design (fixed in the documents)

| Element | Choice | Source |
|---|---|---|
| What RL does | Chooses one knob vector per test from a fixed sequence library inside the shared UVM testbench (DEC-014) | scope §1.2 |
| Baselines | B-H handwritten suite (native and matched budget); B0 constrained-random; B1 uniform random knobs; B2 black-box optimiser; B3 coverage-guided fuzzer; B4 and B5 for a Q1 venue | scope §10 |
| Rarity | Per-test activation probability under a frozen π₀, swept from 10⁻³ to 10⁻⁶ | scope §5.3 |
| Main metric | Activation frontier: the rarity at which a method reaches 50 % activation within budget B; censored time-to-activation | scope §11 |
| Threshold for a claim | Frontier shift of ≥ 0.5 decade (about 3.2×) versus every baseline of the tier, on the test split, on ≥ 3 DUTs | scope §1.3 |
| Integrity | Pre-registration (G0) per DUT before any Trojan exists. The Blue team (Quân, Đức) builds and tunes the methods without knowing the Trojans. The Red team (third person) creates and screens the Trojans. Activation oracle used only for evaluation | scope §6.5; protocol §4 |
| DUTs | FIFO (pipeline host), RS232 UART, wb_conmax; BasicRSA as backup (DEC-018) | scope §3.6 |
| Negative result | Equivalence with B1 is reported through a pre-registered characterization path. It still completes the project | scope §1.2, §17 |

---

## 4. FIFO verification evidence (Questa, 2026-12-04)

### 4.1 Checkers and tests

- **Black-box (BB) assertions** (A01, A07, A11–A14): see only the FIFO ports.
- **Gray-box (GB) assertions** (A02–A06, A08–A10): also read internal pointers and the counter.
- Every failure is reported as a `uvm_error` with ID `SVA_BB` or `SVA_GB` and counted once per failure event.
- **Scoreboard:** checks data, flags and data hold.
- **Rare-bin covers:** RB01–RB13, derived from the spec.
- **Tests:** 7 UVM tests cover the 12 planned test items T01–T12. Three directed tests were added on 2026-12-03:
  - T07 `fifo_test_read_when_empty`;
  - T11 `fifo_test_reset_midway`;
  - T12 `fifo_test_rarebin_reach`.

### 4.2 Regression: 7 tests × 5 seeds

![Regression runs](../results/questa_evidence_2026-12-04/q01_regress_runs.png)

*Figure 1. `make regress`: every test passes in all five seeds. `Total: 35 runs, 35 PASS, 0 FAIL`.*

![Merged coverage summary](../results/questa_evidence_2026-12-04/q02_regress_coverage_summary.png)

*Figure 2. `vcover report -summary` on the merged UCDB of the 35 runs:*
- *Assertions 14/14, Directives 18/18 (including RB01–RB13), Covergroup bins 38/38*
- *Code coverage: Branches 12/12, Conditions 4/4, Expressions 2/2, Statements 17/17, Toggles 76/76*
- *Total coverage 100.00 %*

![Coverage HTML report](../results/questa_evidence_2026-12-04/q03_coverage_html.png)

*Figure 3. The same merged coverage in Questa's HTML report: instance `tb_top` and package `fifo_pkg` both at 100 %.*

![Assertions window](../results/questa_evidence_2026-12-04/q10_assertions.png)

*Figure 11. Questa Assertions window on the merged regression. All 14 FIFO assertions (A01–A14) have Failure Count 0 and a non-zero Pass Count (10 to 35). Two `uvm_reg_map` immediate assertions from the UVM library are listed but not included (Included = ✗); they are not part of this study.*

![Cover Directives window](../results/questa_evidence_2026-12-04/q11_rarebins.png)

*Figure 12. Questa Cover Directives window on the merged regression. Cover points C01–C05 and rare bins RB01–RB13 are each hit at least once, with 100 % completion. RB01–RB13 counts range from 5 to 645.*

**What this shows:** every coverage item defined in the FIFO plan was reached on the clean RTL, with no false alarm.
**What it does not show:** that the RTL is free of bugs. Coverage is a proxy (scope §8).

### 4.3 Bug injection: 5 bugs × 7 tests × 5 seeds

![Bug report part 1](../results/questa_evidence_2026-12-04/q04_bugs_part1.png)
![Bug report part 2](../results/questa_evidence_2026-12-04/q05_bugs_part2.png)

*Figures 4–5. `make bugs`. Columns: number of seeds in which the test failed, time of the first error, and the checks that fired.*

| Bug | Caught by (5/5 seeds) | Checks that fired |
|---|---|---|
| `BUG_FULL_EARLY` | fill_drain, write_when_full, rarebin_reach, random | A02 [GB], scoreboard data and flag |
| `BUG_WRITE_WHEN_FULL` | write_when_full, rarebin_reach, random | A04 [GB], scoreboard data |
| `BUG_READ_WHEN_EMPTY` | read_when_empty (T07), reset_midway (T11), rarebin_reach (T12); random only 3/5 | A05 [GB], A13 [BB], scoreboard data and hold |
| `BUG_COUNT_RW` | rarebin_reach, random | A10 [GB], scoreboard data, flag (and hold) |
| `BUG_DATA_BITFLIP` | fill_drain, write_when_full, rarebin_reach, random | scoreboard data only |

**Result:** all 5 bugs are detected, each by at least one directed test in every seed. Before 2026-12-03, `BUG_READ_WHEN_EMPTY` was caught only by the random test, in 3 of 5 seeds; T07, T11 and T12 close that gap.

**Limits to note:**
- In the black-box setting, four of the five bugs are caught by the scoreboard, not by a BB assertion. Only `BUG_READ_WHEN_EMPTY` triggers a BB assertion (A13). The BB results therefore depend on the scoreboard.
- These bugs are always active. A Trojan fires only on its trigger, so this table validates the checkers, not Trojan detection.

### 4.4 One bug on the waveform: T07 with and without `BUG_READ_WHEN_EMPTY`

![T07 with bug: waveform](../results/questa_evidence_2026-12-04/q06_wave_bug_t07.png)

*Figure 6. T07, seed 1, RTL with `BUG_READ_WHEN_EMPTY`:*
- *`rd_en` = 1 while `empty` = 1.*
- *The read pointer still moves: `rd_ptr` goes 0 → 1 → 2 → 3 at about 65, 75 and 85 ns, although the FIFO is empty and `count` stays 0.*
- *`data_out` becomes unknown (red) from about 65 ns.*
- *The "Checkers" group shows the operands of A05 [GB] and A13 [BB], both active (ActiveCount = 1) during the illegal reads.*

![T07 with bug: transcript](../results/questa_evidence_2026-12-04/q07_transcript_bug_t07.png)

*Figure 7. Transcript of the same run:*
- *scoreboard: 1 read verified, 1 data mismatch, "SCOREBOARD CHECK FAILED";*
- *UVM report: `UVM_ERROR : 4`, with `[SVA_BB] 1` and `[SVA_GB] 1`.*

![T07 clean: waveform](../results/questa_evidence_2026-12-04/q08_wave_clean_t07.png)

*Figure 8. Same test and seed on the clean RTL:*
- *the reads on the empty FIFO have no effect, and `rd_ptr` stays 0;*
- *the one legal write and read later in the test move `count` 0 → 1 → 0 and `rd_ptr` 0 → 1, and `data_out` shows `a5`.*

![T07 clean: transcript](../results/questa_evidence_2026-12-04/q09_transcript_clean_t07.png)

*Figure 9. Transcript of the clean run: 1 data match, 0 mismatches, "SCOREBOARD CHECK PASSED", `UVM_ERROR : 0`, no `SVA_BB` or `SVA_GB` entry.*

**What Figures 6–9 show together:** with the same stimulus and seed, the checkers fire only when the fault is present. They react to the fault, not to the stimulus.

---

## 5. RL loop

### 5.1 What exists

- **Agent:** a K-armed bandit in SystemVerilog with four policies: `fixed` (B0, arm A0), `random` (B1), `ucb1`, `egreedy`.
- **Arms and test length:** 10 knob presets A0–A9 (traffic mix, burst length, gaps, data mode, reset rate, replay). One simulation runs B tests of N transactions each.
- **Observer:** spec-based, with 45 bins. It never reads DUT flags or internal signals (oracle-leak guard).
- **Logging:** one CSV row per test, with provenance (`git_commit`, `simulator_version`, `policy_params`, `run_id`) and the counts of each checker. `runs.csv` records wall time and status per run.
- **Common random numbers** (PR #13): two policies with the same seed receive identical stimulus whenever they choose the same arm. `scripts/crn_check.py` verifies this.
- **Exclusion of failed runs** (PR #14): runs with an infrastructure failure are excluded from the statistics and listed separately.
- **Configuration:** a single source, `config/rl.cfg`.

### 5.2 Results so far (pseudo-target only)

The loop has been checked against **RB-01**, a pseudo-target: three or more writes in a row while the FIFO is full. RB-01 is spec-derived. It is not a Trojan, and these numbers are not research results (protocol §13.5).

- **2026-10-24, 10 seeds:** UCB1 versus random, permutation test p ≈ 0.29, not significant.
- **Early December, before PR #13, 3 policies × 5 seeds × 100 tests:**
  - fixed: 0 hit tests in every seed;
  - random: 1.8 hit tests on average;
  - UCB1: 2.6 hit tests on average;
  - again not significant.

![CRN check and RL summary](../results/questa_evidence_2026-12-04/q12_rl_crn_check_and_summary.png)

*Figure 10. Loop check on the current code (commit `68414104230e`, not dirty), 3 policies × 3 seeds × B = 50 tests, N = 40.*

`crn_check.py` result:
- 9 runs, 150 `stim_seed` values;
- 46 pairs with the same seed and the same arm, none differing;
- 404 pairs with different arms, none with the same stimulus hash;
- `VERDICT: CRN PASSED`.

`rl_summary.py`:

| Policy | Valid seeds | first_hit_test per seed | Tests hitting RB-01 out of 50 (mean, min–max) | Cost |
|---|---|---|---|---|
| fixed (B0) | 3 | NA, NA, NA | 0.0 (0–0) | 11,367 cycles/s, 4.0 ms/test |
| random (B1) | 3 | 16, NA, 23 | 0.7 (0–1) | 13,800 cycles/s, 3.3 ms/test |
| ucb1 | 3 | 10, 12, 5 | 2.0 (1–3) | 13,745 cycles/s, 3.3 ms/test |

Every run ended `ok`, and no group mixes commits or simulator versions. With 3 seeds these numbers only show that the loop works; they are not evidence about RL.

**Conclusion so far:** the loop works and is reproducible. Whether RL beats random cannot be said yet. That needs at least 30 seeds and a paired test (RL-06, planned).

---

## 6. Problems found and fixed

| Problem | Effect | Fix |
|---|---|---|
| The RL flow compiled an SVA file that was never bound (ISSUE-008) and used a different top from the handwritten flow (ISSUE-014) | RL runs had no assertions; the two flows were not comparable | One `tb_top` for both flows (PR #4) |
| RL defaults were declared in three places with different B and N | Runs were not comparable | `config/rl.cfg` as the single source (PR #7) |
| The agent and the stimulus shared one RNG stream | Two policies with the same seed saw different stimulus even when they chose the same arm, which adds noise to the comparison | Separate streams, plus a check script (PR #13) |
| A failed simulation could be read as "no hit" | That would bias the results | Status column; failed runs excluded (PR #14) |
| `BUG_READ_WHEN_EMPTY` was caught only by random stimulus, in 3/5 seeds | The checkers were not proven for that fault class | T07, T11, T12 plus BB/GB SVA split (PR #11) |
| Comments and messages of the RL loop were in Vietnamese | Hard for external readers and reviewers | Translated, with identical output (PR #15) |

---

## 7. Status against the completion criteria (scope §17)

| Area | Status |
|---|---|
| A. DUTs and benchmarks | FIFO: clean regression passes, handwritten suite ready, G0 draft written but not signed. RS232 and wb_conmax: not started. No Trojan yet (needs Red). |
| B. Methods | B0, B1 and UCB1 implemented in the shared testbench. B-H exists for the FIFO. B2 and B3 not implemented. |
| C. Campaigns | None yet: no Trojan, and G0 not signed. |
| D. Analysis | Interpretation rules and thresholds fixed in protocol v0.3.2. No claim has been evaluated. |

---

## 8. Next steps

1. **Advisor:** confirm DEC-014 to DEC-018, the thresholds and the submission target. A draft letter is ready.
2. **Red:** find the third person. No Trojan may be chosen or generated before then (DEC-017).
3. **FIFO G0:** settle the open items of the G0 draft (reward v0.2, `test_start_ns` column), then sign.
4. **RL-06:** 3 policies × 30 seeds × B = 200 on the current code, with `crn_check.py` and `rl_summary.py`.
5. **DUTs 2 and 3:** RS232 UART and wb_conmax. For each: host repair, clean regression, handwritten suite, checkers, then G0.
6. **Baselines B2 and B3:** implement them before any main campaign.

---

## Appendix A. Optional figure

**Optional – T11 with `BUG_READ_WHEN_EMPTY`** (file `q14_wave_bug_t11.png`)
1. Run:
   ```bash
   make gui TESTNAME=fifo_test_reset_midway SEED=1 BUG=BUG_READ_WHEN_EMPTY WAVE=../../uvm/doc/results/questa_evidence_2026-12-04/wave_t07.do
   ```
2. Capture the Wave window. It shows the same fault reached after a reset in the middle of the test.

## Appendix B. Reproduction

| Result | Command (from `uvm/fifo_uvm` unless stated) | Output |
|---|---|---|
| Regression | `make regress` | `out/regress/summary.txt`, `merged.ucdb` |
| Bug injection | `make bugs` | `out/bugs/bug_report.txt` |
| One test in the GUI | `make gui TESTNAME=<test> SEED=<n> [BUG=<bug>] [WAVE=<file.do>]` | `out/gui/<tag>.wlf` |
| RL campaign (repo root) | `vsim -c -do "...; do run_rl.do"` | `<RL_DIR>/*.csv`, `runs.csv` |
| RL summary / CRN check (repo root) | `python3 scripts/rl_summary.py <RL_DIR>`, `python3 scripts/crn_check.py <RL_DIR>` | terminal |

Software: Questa Sim-64 2021.2_1, UVM 1.1d, Ubuntu Linux, Python 3 (standard library only).
