# FIFO Pre-registration Package (Gate G0): DRAFT

> **Status:** draft for review. **Nothing is frozen** until every item below is committed, tagged, hashed and signed by the advisor (protocol `03` §4).
> **DUT:** `sync_fifo`, 8 bits × 32 entries (`rtl/sync_fifo_clean.sv`).
> **Owners:** Blue: Quân (spec, coverage, rare-bins, detectors, handwritten suite), Đức (knobs, agent, reward). Red: not yet assigned (DEC-017). Auditor: advisor.
> **Created:** 2026-12-03. **Revised:** 2026-12-10 (RL-06 evidence for items 3 and 5; reward v0.2 design in review; oracle plumbing implemented, §3; candidate hashes from `scripts/prereg_hash.py`, §7). **Precondition holds:** no FIFO Trojan has been authored, generated or screened.

## 0. Freeze procedure (protocol `03` §4)

1. Every artifact is merged on `main`.
2. Each item is tagged `prereg/fifo/<item>` on the merge commit, and the SHA-256 of each listed file is recorded in lab notebook §H.
3. The advisor signs §8 of this file and lab notebook §H.
4. From then on, the artifacts are not edited; any change is a deviation (protocol §20). No FIFO Trojan work starts before step 3.

## 1. Status overview

| # | Artifact (protocol §4) | Owner | Status | Evidence |
|---|---|---|---|---|
| 1 | Spec and reference-model decisions | Quân | **Ready** | FIFO plan v1.3 §1, §1.6, §3.7 |
| 2 | Functional covergroups and rare-bin register (spec-only) | Quân | **Ready** (Blue coverage); RL observer bins with item 6 | FIFO plan v1.3 §4, §4.5; T12 reaches all 13 rare bins |
| 3 | Detector set, including liveness argument and FPR bound | Quân | **Ready**; FPR bound needs the advisor | §2.3; RL-06: 0 events in 18,000 clean tests |
| 4 | Knob set and levels; named FIFO vectors | Đức | **Implemented, to confirm** (presets vs full grid) | FIFO plan v1.3 §3.6 |
| 5 | Baseline π₀, test length N, budget B, reset policy | Quân + Đức | **Pending decisions** (N, B, reset policy L-4); RL-06 gives cost and per-seed spread | §2.5 |
| 6 | Reward formulas (BB, GB) and GB extractor version | Đức | **In review**: design note `uvm/doc/rl/reward_v02_design.md` (PR #19); code due 2026-12-17 | scope §9.3, §16.2; §2.6 |
| 7 | Metrics, statistical tests, G2 decision rule, FPR bound | Quân + advisor | **Drafted**, thresholds proposed (D-06) | protocol v0.3 §2, §12, §13, §16 |
| 8 | Dev/test split rule and generator seed lists | Red | **Blocked: no Red** | protocol §5.3 |
| 9 | Handwritten verification suite (B-H) | Quân | **Ready** | FIFO plan v1.3 §6, §9 |

Ready: 1, 2, 3, 9. Waiting: 4, 5, 6, 7 (Blue and advisor decisions), 8 (Red).

## 2. Items

### 2.1 Spec and reference-model decisions (item 1)

- Ports, parameters and behaviour: FIFO plan v1.3 §1.3–1.6 (synchronous active-low reset; writes gated by `!full`, reads by `!empty`; registered `data_out`; combinational flags; simultaneous accepted R/W leaves occupancy unchanged; memory not cleared on reset).
- **DEPTH = 32 is fixed** by the spec (FIFO plan O6, R2). Other depths are out of scope.
- Reference-model rules: FIFO plan v1.3 §3.7 (own occupancy; never trusts DUT flags; read pops before write pushes; reset clears the model).
- Clean RTL: `rtl/sync_fifo_clean.sv` (identical to `rtl/sync_fifo.sv` with no `BUG_*` defined).

### 2.2 Coverage and rare-bin register (item 2)

- Functional coverage: `fifo_cg` in `fifo_coverage.sv`, 12 coverpoints and crosses, 38 bins, including occupancy and transition bins (FIFO plan §4.1–4.2).
- Rare-bin register: RB-01…RB-13, written from the spec on 2026-09-25 (study plan `89ae1f3` §4.5), encoded as cover properties in `fifo_assertions.sv` on 2026-12-03 without changing the list (FIFO plan §4.5).
- Reachability (`docs/01` §8): T12 `fifo_test_rarebin_reach` reaches all 13 bins in every seed; the test fails if any bin is missed.
- The RL observer's 45 spec bins (`fifo_rl_observer.sv`, Đức) are part of the reward (ΔC) and freeze with item 6.

### 2.3 Detector set (item 3)

| Detector | Check | Setting | Implementation |
|---|---|---|---|
| DET-SB-01 | Read data differs from the reference model | BB | scoreboard check 1.1 |
| DET-SB-02 | `full`/`empty` differ from the model's occupancy | BB | scoreboard check 1.2 |
| DET-SB-03 | `data_out` changes without an accepted read | BB | scoreboard check 1.4 |
| DET-SVA-BB | A01, A07, A11, A12, A13, A14 | BB | `fifo_assertions.sv`, id `SVA_BB` |
| DET-INT-GB | A02–A06, A08–A10 (read `count`, `wr_ptr`, `rd_ptr`) | GB only, labelled | `fifo_assertions.sv`, id `SVA_GB` |

- **Liveness (DET-LIVE-01).** For this FIFO the spec bound is one cycle: an accepted read returns data at the next sample, and an accepted write is visible through the flags at the next sample. DET-SB-01 and DET-SB-02 check exactly these on every cycle, so no separate liveness monitor is needed for the FIFO. Payload class P4 (drop or stall) is detected by them.
- **Protocol monitor (DET-MON-01).** The FIFO interface has no protocol beyond the flags; covered by DET-SB-02 and DET-SVA-BB.
- **Counting.** Scoreboard mismatches per test; SVA failures per **event** (a failure persisting over consecutive cycles is one event). RL CSV columns `det_sb_data`, `det_sb_flag`, `det_sb_hold`, `det_sva_bb`, `det_sva_gb`.
- **Validation on the clean DUT.** 35 regression runs (7 tests × 5 seeds): 0 detector events. RL loop (ucb1, 100 tests): 0 detector events. RL-06 (2026-12-10; fixed, random, ucb1 × 30 seeds × 200 tests, N = 40; `main` @ `00840c1`): 18,000 tests, 828,000 cycles, **0** events in every detector column (`det_sb_data`, `det_sb_flag`, `det_sb_hold`, `det_sva_bb`, `det_sva_gb`), i.e. a per-test FPR < 3/18,000 ≈ 1.7·10⁻⁴ (rule of three) at N = 40.
- **Validation on faulty DUTs.** 5 injected bugs × 7 tests × 5 seeds: every bug detected (FIFO plan §9.3). With `BUG_FULL_EARLY` in the RL flow, the BB checks that fire are the scoreboard's; A02 fires as GB, as expected.
- **FPR bound (proposal, needs the advisor):** zero detector events allowed in the clean-DUT campaign; reported as FPR < 3/n (protocol §12.1).

### 2.4 Knob set (item 4, Đức)

FIFO plan v1.3 §3.6: six knobs, 1,080-vector grid, ten named presets A0–A9 as implemented in `fifo_knobs.sv`. To decide: presets only (current) or the full grid with a factored bandit (scope §16.3 A-4).

### 2.5 π₀, N, B and reset policy (item 5)

- **π₀ = A0** = the default constraints of `fifo_seq_item` (`wr_en` 60/40, `rd_en` 40/60, and `c_valid_op`: 80 % of cycles have at least one enable), i.e. the distribution of the handwritten `fifo_test_random`. This resolves ISSUE-013 by freezing the current distribution.
- **Reset policy (proposal L-4):** a 2-cycle reset at the start of every test, as implemented. Consequence stated before any Trojan exists: a trigger whose internal state is cleared by reset can only accumulate events within one test, so its reachable depth is bounded by N cycles; triggers that ignore reset can accumulate across tests. The rarity of every Trojan is defined under this policy (scope §5.3).
- **N and B:** the loop-check values in `config/rl.cfg` (N = 40, B = 200) are not the study values. Proposal: B = 1,000 (scope §5.3 default; ≈ 25 s per FIFO run, protocol §17); N chosen after the G2 pilot so that the rarity levels 10⁻³…10⁻⁶ fall in the informative band (protocol §13.5). Decision: Quân + Đức, approval by the advisor.
- **Evidence from RL-06** (loop check on RB-01, not a research result; comment on PR #18): cost 3.1–4.4 ms per test at N = 40 and 2.4–2.7 s design load per run on Linux; per-seed spread of RB-01 hit tests out of 200: ucb1 1–19, random 1–9. The spread is the input for sizing RL-04/05 and the G2 pilot (E-2). Every test has the same length (`cycles` = N + 6 in all rows), so a cost term in the reward is constant (reward note §4.2).

### 2.6 Reward (item 6, Đức)

**Status 2026-12-10:** design note `uvm/doc/rl/reward_v02_design.md` in review on PR #19 (answers to its §7 posted there); code due 2026-12-17. Item 6 is filled from the merged note.

Pending RL-01…03: reward v0.2 with components ΔC (observer bins), ΔR (rare-bin hits from `fifo_sva_stats::rb_hits`), D (detector events), Cost, each logged; normalized to [0, 1] (scope §9.3, §16.2 R-1…R-4). The GB extractor (R-5) is a Q1 item and is not part of the Q2 FIFO G0.

### 2.7 Metrics, tests, G2 rule (item 7)

Protocol v0.3: hypotheses and SESOI (§2), derived quantities (§12.1), statistics, interpretation categories and invalidating conditions (§13), G2 rule (§16). Thresholds proposed (SESOI 0.5 decade; RMST ratio 0.67; H4 ratio 2) and sent to the advisor for approval (D-06).

### 2.8 Split and seeds (item 8, Red)

Blocked until Red joins (DEC-017).

### 2.9 Handwritten suite B-H (item 9)

| Test | Plan ID | Cycles per seed |
|---|---|---:|
| `fifo_test_reset` | T01 | 15 |
| `fifo_test_fill_drain` | T03, T04 | 74 |
| `fifo_test_write_when_full` | T06 | 77 |
| `fifo_test_read_when_empty` | T07 | 19 |
| `fifo_test_reset_midway` | T11 | 36 |
| `fifo_test_rarebin_reach` | T12 | 255 |
| `fifo_test_random` | T09 | 2,010 |
| **Native budget B-H(native)** | | **2,486 cycles per seed** |

B-H(matched) = the directed tests once, then `fifo_test_random` with new seeds until the common cycle budget is reached (protocol §7.1). Regression: 35/35 PASS, 100 % on every coverage metric (FIFO plan §9.1).

## 3. Oracle isolation design (scope §16.1 P-3)

**Status 2026-12-10: implemented and self-tested** (PR #21; interface in `uvm/doc/rl/oracle_interface.md`). Self-test on the clean DUT with an oracle that fires on a spec event (RB-01): 9/9 runs `ok`, 1,800 tests, 40 activations, 0 mismatches between the joined oracle column and `rb01_hit`; the RL CSVs are identical to RL-06 for the same seeds, so the bind does not change the simulation.

- **Oracle module (Red).** Each Trojan comes with a small module bound to the Trojan RTL: `bind <host> trojan_oracle u_oracle (.clk(clk), .trojan_activated(<trigger net>))`. It writes `cycle,time_ns` of each activation event to the file given by `+ORACLE_FILE`, in a directory outside `RL_DIR`. It only writes. `run_rl.do` compiles it (`RL_EXTRA_SRC`), elaborates the bind (`RL_EXTRA_TOPS`) and passes `+ORACLE_FILE=<RL_ORACLE_DIR>/<tag>.oracle.csv` (`RL_ORACLE_DIR`); an oracle directory inside `RL_DIR` is refused.
- **Join offline.** The RL CSV gives each test's time window `[test_start_ns, test_start_ns + sim_time_ns)` (column added in PR #17). `scripts/oracle_join.py` assigns every event to its test and adds `trojan_activated_oracle`, `activation_count`, `activation_cycle`, `activation_time_ns`, plus a per-run summary (first activated test, censoring, SHA-256 of the oracle file).
- **In-process agent.** The bandit runs inside the simulator (scope §16.5 X-1), so the "agent process has no read access" rule of protocol §10 cannot be enforced by file permissions. Proposed deviation, to record in protocol §20: isolation is enforced by code instead.
  - No agent, sequence, observer, coverage, scoreboard or reward file may mention the oracle.
  - A scripted audit runs in CI (`.github/workflows/oracle_audit.yml`) and before every campaign: `python3 scripts/oracle_audit.py uvm/fifo_uvm` must print `ORACLE AUDIT PASS`. It scans every source file of the Blue testbench, comments removed, for `oracle` and `trojan`. It replaces the grep first written here, which failed on the comments of `fifo_rl_test.sv` that document the join and did not cover every file compiled into the simulation (ISSUE-017).
  - Red runs the test-split campaigns.
- **Audit sign-off.** Red and the advisor sign the audit (protocol §15).

## 4. Campaign flow and compute (protocol §17)

- Campaigns run through `run_rl.do` (compile and `vopt` once, then every policy × seed), not `make`. Loading costs about 2.5–3.9 s per simulation with `vopt` and about 8.7 s through `make`, so one flow keeps cost numbers comparable (proposal, Quân + Đức).
- Measured on Linux: about 9,400 cycles/s; projected FIFO run (B = 1,000, N = 200) about 25 s; the example Q2 campaign is about 38 CPU-hours at FIFO speed (protocol §17).
- RL-06 (2026-12-10) ran 90 runs through `run_rl.do`: 3.1–4.4 ms per test at N = 40, 2.4–2.7 s load per run.
- `prereg_hash`: `RL_PREREG_HASH = auto` writes into every row a hash of the files of `config/prereg_files.txt` (`scripts/prereg_hash.py`, checkable with `sha256sum`). At the freeze this list and its hash are recorded in lab notebook §H (protocol §15, §18).

## 5. Method package (scope §16.6; proposal)

- **Baselines:** B-H, B0 (π₀), B1 (uniform random preset per test), B2 (Bayesian optimization over knobs, as Huang et al. 2022; proposal L-2), B3 (coverage-guided sequence fuzzer).
- **RL method M1:** one bandit chosen on pseudo-targets and dev data only, among UCB1, Thompson sampling and discounted UCB (A-1, A-2), with equal tuning budget (P-5).
- **Prerequisites:** P-1 (single top, done), P-2 (BB/GB split, done), P-3 (§3), P-4 (provenance, done), P-5; statistics E-1…E-4.

## 6. Decisions still needed before the freeze

| Decision | Owner | Source |
|---|---|---|
| N, B and the reset policy (L-4) | Quân + Đức → advisor | §2.5 |
| Presets vs grid | Đức | §2.4 |
| Reward v0.2 frozen | Đức | §2.6 |
| SESOI, interpretation categories, FPR bound | Advisor (D-06) | §2.3, §2.7 |
| Literature consequences L-1…L-6 (formal reference row, B2 definition, Tier-B source) | Team → advisor | lit review §12.2 |
| Oracle deviation (in-process agent); `test_start_ns` done (PR #17), plumbing and audit done (PR #21) | Team → advisor | §3 |
| Red recruited; split and seeds | Quân; Red | §2.8 |

## 7. Candidate artifacts and SHA-256

Recomputed at the freeze, on the merged commit; values below identify the candidate versions.

From 2026-12-10 the file list is `config/prereg_files.txt` (PR #21): the files of the earlier table, plus the RL method files (`fifo_rl_test.sv`, `rl_bandit.sv`, `rl_csv_logger.sv`, `fifo_sequencer.sv`, `run_rl.do`) and the analysis scripts (item 7). `python3 scripts/prereg_hash.py --verbose` prints the per-file SHA-256 and the `prereg_hash` written into every CSV row; `sha256sum $(grep -v '^#' config/prereg_files.txt | grep .) | sha256sum | cut -c1-16` gives the same value without the script. Items 4–7 change before the freeze (reward v0.2, analysis), so these values only identify the candidates.

Commit `642b892` (branch `g0/oracle-plumbing`, PR #21, not yet merged). `prereg_hash` = `263f38d828ab121d`.

| Item | File | SHA-256 |
|---|---|---|
| list | `config/prereg_files.txt` | `bffde41e136ae7547c0a74cb9659cdce7a16505e3d6b83b3c4513d9f7f2d6a44` |
| 1, 9 | `rtl/sync_fifo_clean.sv` | `3a69d39f23665a8414a1528f3f9a2bd018f3f14d78706e6f4b8d08725e58caec` |
| 1, 9 | `uvm/doc/FIFO_VERIFICATION_PLAN.md` | `3685c4af9e4823ced23e1d6183710ef91fc7a23cb07d2793d17c937b88089b10` |
| 2, 3 | `uvm/fifo_uvm/fifo_coverage.sv` | `ffe6f2acad2c8cca577d7d14418843aeea65e8d2af6fd8fbae493db9a53bd41c` |
| 2, 3 | `uvm/fifo_uvm/fifo_assertions.sv` | `eb55e2fc44279f832c469a17769e13cb30387117c45b90c5e1027c5bf3f16678` |
| 2, 3 | `uvm/fifo_uvm/fifo_sva_stats.sv` | `584555b67eb9a9823f52353ddbac63999685847ec89b61e6bba1226482e6e599` |
| 2, 3 | `uvm/fifo_uvm/fifo_scoreboard.sv` | `acd53e42062b8b02732292898fd4a1bd3a337a0057af39f3dbff96718f43fd38` |
| 4, 5 | `uvm/fifo_uvm/fifo_knobs.sv` | `bdc68c8b3bc2e979697e65edb95fda6f9ea3cc5a382c8a5ef99af2953ac1137d` |
| 4, 5 | `uvm/fifo_uvm/fifo_knob_seq.sv` | `e7a26cb6e748e2b9f2be166cea43ae2df47a638b466314ca4288298e4782bfa8` |
| 4, 5 | `uvm/fifo_uvm/fifo_seq_item.sv` | `f1c4edca4d4c393d7b1a09a3a2346d88d437f029b439f4119a0b0649bee019b9` |
| 4, 5 | `config/rl.cfg` | `a591eecf6ad8ca9d839d05acb736ccfdec843a94d6a1b5a0b74ee9e82d016ae3` |
| 6 | `uvm/fifo_uvm/fifo_rl_observer.sv` | `bd5bd017b1285e44f210a501284dc45ce8e8a50b632e432d06c9b10bd841bca2` |
| 6 | `uvm/fifo_uvm/fifo_rl_test.sv` | `24bc63b6c09a188afc2cfd211d708770a71b82139d2b0c27a40f76862a593faa` |
| 6 | `uvm/fifo_uvm/rl_bandit.sv` | `8015a4236495c86f79ff0b575682bb1d1b345f2a97afb7663fd86c0c2d26baa2` |
| 6 | `uvm/fifo_uvm/rl_csv_logger.sv` | `49d9be16c78687651770dae3451990b4d3868cfbff0044299d102f615c4600e7` |
| 6 | `run_rl.do` | `b33717e1b1b758a1135baaa35494bff738e26c30d9b61dd080a46071b075ee0f` |
| 9 | `uvm/fifo_uvm/fifo_sequence.sv` | `c845dc734da78e530e00a0a34e95bdfd3579870cc58355cc3e2c14425e2e07fc` |
| 9 | `uvm/fifo_uvm/fifo_test.sv` | `3ffb29e26ae6a047edda94c8c6b1428d0b9f5c6b2d307e988265b6bec7bf0d3b` |
| 9 | `uvm/fifo_uvm/tb_top.sv` | `995a77ee814b23cb58b33d63a617634f4a54968e60d745ff9e9438353315fb67` |
| 9 | `uvm/fifo_uvm/fifo_if.sv` | `99ab0df61b3f097c74f4f2e02d573ed67687a91c6875e618dfee0cd0b415e0a5` |
| 9 | `uvm/fifo_uvm/fifo_driver.sv` | `a620174ee46b38fa4be29c71c4a24a1736134d2beddb7bd1c8b68e54710e3dae` |
| 9 | `uvm/fifo_uvm/fifo_monitor.sv` | `0f0bb48d1ed0a585582a01086b991f065d1e982291b134eb74d7ac521f616b9a` |
| 9 | `uvm/fifo_uvm/fifo_agent.sv` | `190a31c8307698b9decddeb23f2865a7e439294db9b2264d1db706f9fbc699f6` |
| 9 | `uvm/fifo_uvm/fifo_sequencer.sv` | `70b99cb549732120b7e817702be66e9ee4ac8e0f46ff4763e0390625fd7deb61` |
| 9 | `uvm/fifo_uvm/fifo_env.sv` | `c6b0103416bf1df2323b771fe5b06cc02c92abcd87b0d3e73e0b39d2cb629145` |
| 9 | `uvm/fifo_uvm/fifo_pkg.sv` | `97e4f0ec5a4d434397f590d0814113ce6557970ab92ab2261e0ca0988c83b12a` |
| 7 | `scripts/crn_check.py` | `dcb0b5d5db97d104c30e899bc312db5a3f7601d9b333233290aae0333314817a` |
| 7 | `scripts/rl_summary.py` | `7581d54e0975faec50ae0e70a82aceb85db43e5addf3de55cd5fde3b57bed752` |
| 7 | `scripts/rl_paired.py` | `efe13c9c33b8118e692e9bbf7dc171cf77f60ea96fd8c8dd0c92c93b8a316761` |
| 7 | `scripts/oracle_join.py` | `226761de535b63e01d04ec44f467ba1a2723071a8455fc7ad4f9deccef576d2e` |
| 7 | `scripts/oracle_audit.py` | `f72eec0ebb6b4739b552117682a3fee1025159f557a85e32f244352c781f7e45` |

## 8. Sign-off

| Item | Frozen on | Tag | Signed by advisor |
|---|---|---|---|
| 1 Spec | | `prereg/fifo/spec` | |
| 2 Coverage + rare-bins | | `prereg/fifo/coverage` | |
| 3 Detectors | | `prereg/fifo/detectors` | |
| 4 Knobs | | `prereg/fifo/knobs` | |
| 5 π₀, N, B, reset | | `prereg/fifo/baseline` | |
| 6 Reward | | `prereg/fifo/reward` | |
| 7 Analysis plan | | `prereg/fifo/analysis` | |
| 8 Split + seeds | | `prereg/split` | |
| 9 Handwritten suite | | `prereg/fifo/handwritten-suite` | |
