# Reward v0.2 for the FIFO RL loop: design note (RL-01…RL-03)

**Status:** reviewed by Quân and Minh Đức; goes to the advisor with G0. Code on PR #24. Revised 2026-12-09, 2026-12-10 and 2026-12-23 after the reviews on PR #19 and #24 (§8).
**Owner:** Minh Đức (Blue: knobs, agent, rewards; DEC-017).
**Written from:** scope `docs/01` §6.1, §6.3, §8, §9.3, §16.2 (R-1…R-4); protocol `docs/03` §11, §13.5, §14; FIFO plan v1.3 §4.5; the current code on `main` @ `f72416a` (the code facts of round 3 rechecked on `main` @ `00840c1`). No Trojan exists and none was read (knowledge-exposure log: nothing to add).
**Target:** frozen as G0 item 6 (`docs/prereg/fifo_g0_draft.md` §2.6). Code due 2026-12-17.

---

## 1. What reward v0.2 has to do

The current reward (`binary` / `graded`) is computed from RB-01 only. It exists to check the loop and must not be used in the study, because RB-01 is a pseudo-target (protocol §13.5). Reward v0.2 replaces it with the BB formula of scope §9.3:

```
r_t = α·ΔC_t + β·ΔR_t + γ·D_t − λ·Cost_t
```

Requirements, from the scope:

1. Every component is computed from information admissible in the BB setting (scope §6.1) and from artifacts frozen at G0. Nothing from the oracle, Trojan RTL or Trojan metadata (§6.3).
2. `r_t ∈ [0, 1]` per test (R-4): UCB1 and Thompson sampling assume bounded rewards.
3. Each component is logged in its own CSV column (R-4, protocol §11), so the ablations of protocol §14 can be computed.
4. Weights are tuned on the dev split only (§9.3). The dev split is G0 item 8 and does not exist before a Red (protocol §5.3); §5 says what is used until then.

For the FIFO study, two of the four weights are fixed (γ = 0, λ = 0), and only one ratio is left: see §2.5.

## 2. Components

Notation: one simulation run = one seed = B tests. `H_t(S)` = set of bins in bin set `S` hit at least once in test `t`. `m_b(t)` = number of earlier tests **in the same run** in which bin `b` was hit. Counting tests instead of cycles makes the measure independent of how often a bin repeats inside one test. A test's bins are counted after its start-of-test reset (§4.1).

### 2.1 ΔC: novelty on the spec bins of the RL observer (R-1)

Bin set `S_C` = the spec bins of `fifo_rl_observer.sv` (occupancy × operation, write-when-full runs, read-when-empty runs, reset in occupancy bucket), **minus every bin whose hit implies a hit of a rare bin in `S_R(N)`** (§4.6). The code derives `S_C` from `S_R(N)` through a fixed map; it is never set by hand. At N = 40, 14 bins are removed and `|S_C| = 31` of 45.

```
ΔC_t = (1 / |S_C|) · Σ_{b ∈ H_t(S_C)} 1 / √(1 + m_b(t))        ∈ [0, 1]
```

A bin seen for the first time in the run gives 1; a bin seen in every earlier test fades as 1/√t. This is the count-based form of R-1. It is dense: it is non-zero in every test, unlike the current `new_coverage_bins`, which was non-zero in only 11–17 of 200 tests in the 2026-10-24 loop check (scope §16.2).

### 2.2 ΔR: novelty on the spec rare-bin register (R-2)

`S_R(N)` = the rare bins of FIFO plan v1.3 §4.5 that are reachable within one test at the frozen N (rule in §4.3). The rewarded set is `S_R(N)` in the study and `S_R(N) \ {RB-k}` in a leave-one-out run (§5). Hits come from `fifo_sva_stats::rb_hits` (cover properties RB01–RB13 in `fifo_assertions.sv`), read as a per-test difference from a snapshot taken after the start-of-test reset (§4.1).

```
ΔR_t = (1 / |S_rew|) · Σ_{b ∈ H_t(S_rew)} 1 / √(1 + m_b(t))      ∈ [0, 1],   S_rew = rewarded set
```

The rare-bin register was written from the spec on 2026-09-25 and is frozen at G0 (FIFO plan §4.5), so this term carries no Trojan knowledge as long as G0 is signed before any Trojan exists. Ablation A-noR (β = 0) remains mandatory (protocol §14).

### 2.3 D: detector events (R-3)

```
D_t = 1  if det_sb_data + det_sb_flag + det_sb_hold + det_sva_bb > 0 in test t, else 0
```

BB setting: scoreboard checks and **BB assertions only**. `det_sva_gb` reads DUT internals (`count`, `wr_ptr`, `rd_ptr`) and enters D only in the GB setting, which is labelled separately (scope §6.2, §7). In the G0 configuration γ = 0 (§2.5), so D is logged but does not enter the reward.

The CSV column `detector_event` uses the same black-box detectors, so in the BB setting it equals `reward_D`: `detector_event` is the protocol metric, `reward_D` the reward component. `det_sva_gb` keeps its own column. Reason: with `BUG_COUNT_RW`, 79 of 200 random tests fire only `det_sva_gb` (seed 1, 2026-12-23); counting them would credit a black-box run with a gray-box detection.

### 2.4 Cost

```
Cost_t = min(1, cycles_t / L)
```

`L` = the nominal test length in monitored cycles: N transactions + 2 start-of-test reset cycles + 2 tail idle cycles + 2 cycles for the monitor = N + 6. Logged for completeness. In the current loop it is constant (§4.2), so λ = 0.

### 2.5 Combination

General form, as implemented (needed for the ablations of §4.4):

```
r_t = clip_[0,1]( (α·ΔC_t + β·ΔR_t + γ·D_t) / Z − λ·Cost_t )
```

with α, β, γ, λ ≥ 0, `Z > 0` and `Z ≥ α + β + γ`. By default `Z = α + β + γ`; an ablation keeps the `Z` of the full configuration (§4.4). With λ = 0 the clip never acts.

Only ratios of α, β, γ matter: multiplying them and `Z` by the same factor gives the same reward.

- **γ = 0.** A detection can only follow an activation, so D carries no information before the first activation, which is the primary metric (scope §11). Scope §9.3 and R-3 include γ·D, so this is a deviation from the scope: decided by the team, Quân records it as DEC-019 for the advisor.
- **λ = 0** (§4.2).

The G0 configuration (item 6) is therefore α = 1, β = ρ, γ = 0, λ = 0, Z = 1 + ρ:

```
r_t = (ΔC_t + ρ·ΔR_t) / (1 + ρ)                                  ∈ [0, 1]
```

ρ = β/α is the only reward weight left. §5 says how it is chosen.

## 3. Logging (protocol §11 names)

New columns per test, after `reward_total`:

| Column | Content |
|---|---|
| `reward_dC` | ΔC_t |
| `reward_dR` | ΔR_t |
| `reward_D` | D_t |
| `reward_cost` | Cost_t (kept although constant, protocol §11) |
| `reward_dS` | `NA` (GB structural term, Q1 only) |
| `new_rare_bins` | number of rare bins hit for the first time in the run |
| `rb_mask` | rare bins hit in this test, after the start-of-test reset: `m` followed by 13 characters, RB01 first (`m0100…`). The prefix stops pandas and Excel from reading it as a number. |

Other column changes: `observability_setting` = `BB`; the old `detector_event` (number of RB-01 events) is renamed `rb01_events`, and `detector_event` now means "a black-box detector fired" (§2.3). `method_version` is `rl-loop-v0.4`.

`reward_mode` gets a new value `v02`; `binary` and `graded` stay for the RB-01 loop check. The weights go into `policy_params` (`…;w=α/β/γ/λ/Z`), so every row records the reward that produced it. `resets_seen` keeps counting the start-of-test reset cycles: it is a count, not a reward.

`crn_check.py` must **not** compare reward columns: two policies that receive the same stimulus still have different histories `m_b(t)`, so their rewards differ by design.

## 4. Findings from the current code that the design must handle

### 4.1 The start-of-test reset is credited to the wrong test

Every test starts with a 2-cycle reset (`fifo_knob_seq`, `start_reset_cycles = 2`; reset policy L-4, G0 draft §2.5). At the first reset sample the FIFO still holds what the **previous** test left. Today:

- at the first sample, the RL observer marks bin `B_RST + occ_bucket(occ)` (reset in occupancy bucket) with the occupancy left by test t−1, and the cover properties RB08 (`$fell(rst_n) && occ_m == DEPTH`) and RB09 (`$fell(rst_n)` with 1 ≤ `occ_m` ≤ 31) can fire on that occupancy;
- at the second sample the occupancy is already 0, so the observer marks bin 38 (reset when empty) in **every** test;
- no other rare bin can fire during the start reset: RB01–RB07 and RB10–RB13 have `disable iff (!rst_n)`, and `$fell(rst_n)` is false at the second edge.

The occupancy at the end of test t−1 is caused by the arm chosen for t−1, but that reward has already been paid.

**Rule (agreed in review):** the reward window of a test starts after its start-of-test reset. Bins and rare bins hit during that reset are credited to no test. They are an artefact of the reset policy, identical for every method. Details:

1. "Skip" means *do not mark bins*. On the start-reset samples the observer still sets `occ = 0` and clears the runs (`fifo_rl_observer.sv` L127–131); an early `return` before that would break the occupancy model. `resets_seen` still counts these cycles.
2. After the rule, bin 38 comes only from resets injected by `k_reset` (presets A5 and A9). RB08 and RB09 are still earned through injected resets, which is what they mean as arm behaviour.
3. Snapshot timing: the observer triggers an event when it has processed the **last** start-reset sample. The test waits for this event (forked with `seq.start`) and then takes the `rb_hits` snapshot. RB08/RB09 can only fire at the first edge, so a snapshot at the second sample is one full cycle after their action blocks and before the first edge with `rst_n = 1`, whatever the scheduling-region order. This needs `start_reset_cycles ≥ 2`: if `reset_at_start = 1` and `start_reset_cycles < 2`, the test stops with `uvm_fatal`.
4. The oracle window does not change (`test_start_ns`, PR #17): an activation during the start reset of test t still counts at test t. The rule changes which test is paid, not when an event is measured.

5. Leading sample: a test starts at a driver clock edge, and the monitor's sample of that same edge reaches the observer after the test has started. Every test window therefore begins with one idle sample (`rst_n = 1`, no write, no read) before the start reset. It is also outside the reward window: no bin is marked and the runs are cleared; it is counted in `cycles` (46 does not change). The observer stops with `uvm_fatal` if there is more than one such sample or if it is not idle. Exactly one was seen in all 1,200 v02 tests on Questa 2021.2. The rule needs a start reset; with `reset_at_start = 0` (used by no preset) the leading sample would be marked.

Measured (random and ucb1, seeds 1–3, B = 200, N = 40): the start reset hits RB09 in 944 and RB08 in 35 of 1,200 tests, and no other rare bin.

The rule changes the semantics of the existing `new_coverage_bins` column; Quân logs the ISSUE in `docs/04`. RL-06 is not affected: its binary reward uses the RB-01 run, which the reset already clears.

### 4.2 Cost is constant, so λ has no effect

All presets have `reset_at_start = 1`. Gap cycles and injected resets are counted inside N (`fifo_knob_seq` counting rule). Every test therefore has the same length, whatever the arm. Checked on data: `cycles` = 46 = N + 6 in every row of the 14 existing CSVs, including A0. A constant penalty does not change which arm is best; with clipping it only distorts the scale. **Decision:** λ = 0 for the FIFO Q2 study. Ablation A-λ is pre-registered as **not applicable** for fixed-length tests, with this reason. The `reward_cost` column stays. Cost becomes informative only if test length varies (episodic tests without reset, A-5; stop-on-event).

### 4.3 Which rare bins can be reached in one test: a rule tied to N

Each test starts with a reset, and the rare-bin model resets with it (FIFO plan §4.5: "RB-07 counts since the last reset because each RL test starts with a reset"). `min_txn(RB-k)` = the fewest transactions of one legal stimulus, inside one test, that hit RB-k. Gap cycles and injected resets count as transactions.

| Rare bin | Shortest stimulus | min_txn |
|---|---|---|
| RB-07 | 128 accepted writes since reset | 128 |
| RB-05 | fill to 32, then 32 reads | 64 |
| RB-12 | fill to 28, then 8 cycles of accepted write + read | 36 |
| RB-01 | fill to 32, then 3 writes | 35 |
| RB-03 | fill to 32, then write + read | 33 |
| RB-08 | fill to 32, then one injected reset | 33 |
| RB-06 | 32 writes from empty | 32 |
| RB-13 | 16 idle cycles, then 8 writes | 24 |
| RB-02, RB-04, RB-09, RB-10, RB-11 | short patterns | ≤ 4 |

**Rule frozen at G0** (the list follows from N, G0 item 5):

```
S_R(N) = { RB-k : min_txn(RB-k) ≤ N }
```

"Reachable" means shown by one legal stimulus within one test (scope §8). It does not depend on the action space. At N = 40, RB-05 and RB-07 are out and `|S_R| = 11`. If N ≥ 128, all 13 bins qualify.

**RB-08.** It is in `S_R(40)` by the rule, but with the 10 presets it is practically never hit. Quân computed the exact per-test probability at N = 40 (dynamic programming over the knob generator, replay ignored): A5 ≈ 2.2·10⁻⁸, A9 ≈ 3.7·10⁻⁸, and 0 for the presets without injected resets. Consequences:

- keeping RB-08 only rescales ΔR by about 10/11;
- G0 states that RB-08 is expected never to be hit with the 10 presets, so its absence is not read as a policy failure;
- RB-08 is not a leave-one-out target (§5): there is no signal to measure.

If the action space later becomes the 1080-arm grid, this changes (MIX_WR + BURST_LONG + RST_FREQ hits RB-08 in about 3 % of tests). The rule stays; the target list of §5 is redone.

### 4.4 Ablations: one convention, two not applicable

Protocol §14 sets each weight to 0 in turn (A-α, A-β, A-γ, A-λ; A-noR = A-β).

| Ablation | Reward |
|---|---|
| A-noR (β = 0) | ΔC / (1 + ρ) |
| A-α (α = 0) | ρ·ΔR / (1 + ρ) |
| A-γ | not applicable: γ = 0 in the G0 configuration, because D carries no information before the first activation (§2.5) |
| A-λ | not applicable: Cost is constant for fixed-length tests (§4.2) |

**Convention (agreed in review):** an ablation shares the c and ρ of the main method, sets one weight to 0 and **keeps the denominator `Z = 1 + ρ`**. Removing a term therefore also changes the reward scale. For UCB-type policies, scaling every reward by s is exactly equivalent to c → c/s, so the convention would not matter if each variant had its own tuned c; it matters because c is shared. Thompson sampling with the Bernoulli trick has no parameter that absorbs the scale, which is one more reason to state the convention. G0 states it, and the threats section notes that A-noR and A-α change the reward scale as well as the information.

The code enforces the convention: `RL_REWARD = v02` with α = 0 or β = 0 stops with `uvm_fatal` unless `RL_W_NORM` (`Z`) is given.

The informative ablations are therefore A-noR and A-α. A reviewer will ask about A-γ and A-λ; G0 says why they are not applicable before the results exist.

### 4.5 The reward scale matters for UCB1

The 2026-10-24 loop check (lab notebook §A, entry of 2026-10-24) found UCB1 with c = 1 close to round-robin: the gap between arms was about 0.16, the exploration bonus about 0.73. ΔC and ΔR as defined above are smaller still (typical values well below 0.1 once common bins have saturated). With c = 1, UCB1 explores almost uniformly: 57–63 pulls per arm out of 600 in the v02 runs of 2026-12-23 (10 arms, 3 seeds). This is a policy question (RL-04/05: Thompson sampling, tuned c, sliding-window UCB), not a reason to inflate the reward.

ΔR is not rare under the presets. Quân simulated the knob generator (20 000 tests per preset, N = 40, occupancy-based rare bins only, replay ignored): depending on the arm, 42–99 % of tests hit at least one rare bin, mostly RB02 and RB04, each hit in roughly half of all tests. "Rare" in `S_R` therefore means rare by the spec, not under the arm distribution. The novelty decay handles this: with `|S_R| = 11`, a first hit adds 1/11 ≈ 0.09, a hit after 100 earlier hits about 0.009. It also means that ρ changes the gaps between arms, so ρ and c interact whatever the normalisation and are tuned together (§5).

Novelty rewards also shrink as bins saturate, so they are non-stationary. This favours discounted or sliding-window UCB (A-2).

### 4.6 ΔC and ΔR overlap on 14 observer bins

Some observer bins record the same event as a rare bin, or an event that implies one. The observer and the cover properties sample on the same clock edge with the same rule: a write is accepted if and only if occupancy ≠ 32, a read if and only if occupancy ≠ 0, a reset clears the occupancy, and the reset bins use the occupancy just before the reset (as `$fell(rst_n)` does). So, in every test:

| Rare bin | Observer bins | Relation |
|---|---|---|
| RB01 (≥ 3 writes while full) | 30 (write-when-full run = 3) | same event |
| | 31, 32 (run = 4, run = 8) | each implies RB01 |
| RB02 (≥ 3 reads while empty) | 35 (read-when-empty run = 3) | same event |
| | 36, 37 (run = 4, run = 8) | each implies RB02 |
| RB03 (WR+RD while full) | 27 (occupancy 32 × WR+RD) | same event |
| RB04 (WR+RD while empty) | 3 (occupancy 0 × WR+RD) | same event |
| RB08 (reset while full) | 44 (reset at occupancy 32) | same event |
| RB09 (reset at occupancy 1–31) | 39–43 (reset at occupancy 1–7, 8–15, 16–23, 24–30, 31) | RB09 = union of the five |
| RB05, RB06, RB07, RB10–RB13 | none | — |

If nothing is done, one event enters the reward twice, through ΔC and through ΔR. Ablation A-noR (β = 0) would also still reward these rare events through ΔC, so it would not remove what it claims to remove.

**Rule (agreed in review):** an observer bin leaves `S_C` when its hit implies a hit of a rare bin in `S_R(N)`. The code holds the table above as a fixed map (rare bin → observer bins) and computes

```
S_C = {0 … 44} \ map(S_R(N))
```

At N = 40 this removes the 14 bins above, so `|S_C| = 31`. Each of these events then enters the reward once, through ΔR, and A-noR removes it completely. The cost is detail on resets: bins 39–43 are replaced by the single bin RB09. Bins 28, 29, 33, 34 (runs of 1 and 2) and 38 (reset when empty, after §4.1 only from injected resets) stay in `S_C`.

`S_C` is derived from `S_R(N)`, **not** from the rewarded set. In a leave-one-out run the rewarded set is `S_R(N) \ {RB-k}`, but `S_C` keeps RB-k's observer bins out, so no term carries a signal of the target (§5). If `S_C` were derived from the rewarded set, removing RB-k would put its observer bins back into `S_C`, and the target would be rewarded through ΔC.

The equivalence above follows from the code. It is checked on data before merging the v0.2 code (§6).

## 5. How to choose the open details without leakage

Two details are open: the aggregation (sum over hit bins, as above, or the **max** novelty among hit bins, which gives larger values and rewards the single rarest bin) and ρ.

- **Aggregation: chosen on pseudo-targets, before G0, by leave-one-out.** Targets: the rare bins of `S_R(N)` with enough hits in a pilot at the frozen N. RB-08 is excluded (§4.3); RB-11, RB-13, RB-06 and RB-12 may also be too rare with the 10 presets. The pilot (policy, seeds, B) and the hit threshold are written in the RL-04/05 plan before the pilot is run. For each target RB-k: the rewarded set is `S_R(N) \ {RB-k}` (`RL_RB_SET`), `S_C` is unchanged (§4.6), so the reward carries no signal of RB-k. Run the loop and measure the first test that hits RB-k. Without this, the reward contains the target and the check is circular. The same rule applies to any further RB-01 loop check with a v0.2 reward.
- **ρ: formula, grid, selection rule and budget frozen at G0 (item 6); values selected on the dev split (item 8).** ρ is not tuned on pseudo-targets: they are spec rare bins of the same family as `S_R`, so they would bias the choice toward large ρ.
  - **Option A (the plan).** RL-04/05 runs before G0, on pseudo-targets, with ρ = 1, and selects the policy family and its exploration parameter c* (c for the UCB variants, the corresponding parameter for Thompson sampling). On dev: ρ ∈ {0.5, 1, 2} × c ∈ {c*/2, c*, 2c*}, 9 configurations.
  - **Option B (fallback, written into G0 now).** If the dev budget cannot cover 9 configurations: c* is frozen and only ρ is tuned (3 configurations). G0 states that this favours ρ = 1, the value c* was selected with.
  - The tuning budget is the same for every method that has hyperparameters (P-5) and is written in G0 as numbers (configurations × dev seeds). The selection rule (for example best median time to first activation on dev, with a fixed tie-break) is written in G0.
  - ρ = 0 (β = 0) is **not** a tuning candidate (decided 2026-12-23). This keeps A-noR meaningful, because tuning cannot then select the ablation as the main method. Including it would be more neutral, so G0 states the exclusion and its reason.
  - Until G0 item 8, every run that needs a v0.2 reward uses ρ = 1, untuned.

## 6. Implementation plan (after review)

| File | Change |
|---|---|
| `fifo_rl_observer.sv` | per-test bin set `H_t`, per-bin test counts `m_b`; fixed map rare bin → observer bins, `S_C` derived from `S_R(N)`; ΔC over `S_C`; start-reset samples: no bin marked, `occ = 0` and runs cleared, `resets_seen` counted; event after the last start-reset sample (§4.1) |
| `fifo_rl_test.sv` | wait for the observer event (fork with `seq.start`), then `rb_hits` snapshot; `uvm_fatal` if `reset_at_start = 1` and `start_reset_cycles < 2`; `S_R(N)` from the min_txn table and `RL_TXN`; rewarded set from `RL_RB_SET` (default `S_R(N)`); ΔR, D, Cost, `r_t`; new columns, `rb_mask` with prefix `m`; `reward_mode = v02`; weight plusargs |
| `config/rl.cfg`, `run_rl.do`, `Makefile` | `RL_REWARD v02`, `RL_W_C`, `RL_W_R`, `RL_W_D`, `RL_W_COST`, `RL_W_NORM` (`Z`, default α + β + γ), `RL_RB_SET` |
| `scripts/rl_summary.py` | mean of each component per policy |
| `docs/` (Quân) | `docs/03` §11: the new columns and `test_start_ns`; `docs/04`: ISSUE on `new_coverage_bins` (§4.1); G0 §2.6 (item 6: formula, options A and B, RB-08 statement, ablation convention, A-γ and A-λ not applicable) and §3 (oracle window unchanged by the start-reset rule); DEC-019 for γ = 0 (deviation from scope §9.3) |

Checks before merging:

- CRN check still passes (stimulus unchanged).
- On the clean DUT `reward_D = 0` in every test.
- `r_t ∈ [0, 1]` in every row; `rb_mask` starts with `m` in every row.
- At N = 40: `|S_R| = 11`, `|S_C| = 31`; with `RL_RB_SET` without RB01, `|S_C|` is still 31.
- A hand-computed ΔC and ΔR for 3 tests of one run matches the CSV.
- In every test, the `rb_mask` bits of RB01–RB04, RB08 and RB09 agree with the observer bins of §4.6 (the equivalence, checked on data).
- Bin 38 is hit only in tests with `resets_injected > 0`.
- The number of tests whose start-of-test reset hits RB08 or RB09 (read from the snapshot) is counted and reported (§4.1).

## 7. Open questions

None. The two questions of round 4 are decided by the team (2026-12-23) and reported to the advisor with G0: ρ = 0 is not a tuning candidate (§5), and γ = 0 is a deviation from scope §9.3 and R-3, to be recorded as DEC-019 (§2.5).

## 8. Changes after review

### Round 5 (2026-12-23, decisions on the two remaining questions)

1. ρ = 0 is excluded from the tuning grid; option A is the plan and option B the fallback (§5).
2. γ = 0 is decided and will be recorded as DEC-019 (§2.5, §6). No question is left in §7.

### Round 4 (2026-12-23, answers to the round-3 questions and review of PR #24)

1. `S_C` is derived from `S_R(N)`, not from the rewarded set: confirmed (§4.6). A-α uses the same convention and threats note as A-noR: confirmed (§4.4). Both questions are removed from §7.
2. Leading idle sample of each test: rule added (§4.1, detail 5), with the measured start-reset counts.
3. `detector_event` uses the black-box detectors only; new column `observability_setting`; `rb01_events` (§2.3, §3).
4. An ablation without an explicit `Z` stops the run (§4.4).
5. Measured UCB1 arm counts at c = 1 (§4.5).

### Round 3 (2026-12-10, Quân's answers to the round-2 questions)

1. Start-of-test reset (Q1): rule adopted with its four details: bins not marked but occupancy and runs still reset, bin 38 only from injected resets, snapshot after an observer event with `uvm_fatal` if `start_reset_cycles < 2`, oracle window unchanged (§4.1, §6).
2. λ = 0 and A-λ not applicable (Q2): confirmed on data; `reward_cost` stays (§4.2, §3).
3. `S_R` (Q3): the rule `S_R(N) = {RB-k : min_txn ≤ N}` is frozen instead of a list, with the min_txn table. RB-08 stays in `S_R(40)`, G0 says it is expected never to be hit, and it is not a leave-one-out target (§4.3, §5).
4. Weights (Q4 and Quân's follow-up of 2026-12-10): the G0 entry is now `r = (ΔC + ρ·ΔR)/(1 + ρ)` with γ = λ = 0. On dev, ρ ∈ {0.5, 1, 2} × c ∈ {c*/2, c*, 2c*} (option A), or ρ only with c* frozen (option B); no tuning on pseudo-targets; ρ = 0 as a candidate is open for the advisor; ρ = 1 until G0 item 8. This replaces the α, β, γ grid of round 2 (§2.5, §5).
5. γ and ablations (Q5 and the follow-up): γ = 0 because D carries no information before the first activation, a deviation from the scope recorded as a DEC; A-γ is not applicable. Ablations share the main method's c and ρ and keep its denominator; G0 and the threats section note the change of scale (§2.5, §4.4).
6. Overlap (Q6): `S_C` is derived from `S_R(N)` through a fixed map, never set by hand (§2.1, §4.6).
7. `rb_mask` gets the prefix `m` (§3). Leave-one-out targets are restricted to rare bins with enough hits in a pilot (§5).
8. ΔR is not rare under the presets (42–99 % of tests hit a rare bin); "rare" means rare by the spec (§4.5).
9. §7 now lists the questions still open.

### Round 2 (2026-12-09)

1. Dev split not available: the choice of weight values is pending G0 item 8; α = β = 1, γ = λ = 0 until then (§1, §5).
2. ΔC and ΔR overlap: the overlap covers 14 observer bins, not only bins 30 and 35 (§4.6). They are removed from `S_C`, which also simplifies leave-one-out (§2.1, §5) and adds a data check (§6).
3. Commit reference: no change; `f72416a` was the head of `main` when the note was written.
4. RB09 frequency in §4.1: the old sentence gave a frequency that was not counted on data. It now says "can fire"; the count comes from `rb_mask` in the v0.2 checks (§4.1, §6).
5. RB-08 at N = 40: reachable in principle only, through a random `k_reset` reset while full (§4.3, §7 question 3).
