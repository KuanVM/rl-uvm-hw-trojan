# Reward v0.2 for the FIFO RL loop: design note (RL-01…RL-03)

**Status:** draft for review by Quân, then advisor. No code yet. Revised 2026-12-09 after the review on PR #19 (§8).
**Owner:** Minh Đức (Blue: knobs, agent, rewards; DEC-017).
**Written from:** scope `docs/01` §6.1, §6.3, §8, §9.3, §16.2 (R-1…R-4); protocol `docs/03` §11, §13.5, §14; FIFO plan v1.3 §4.5; the current code on `main` @ `f72416a`. No Trojan exists and none was read (knowledge-exposure log: nothing to add).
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

## 2. Components

Notation: one simulation run = one seed = B tests. `H_t(S)` = set of bins in bin set `S` hit at least once in test `t`. `m_b(t)` = number of earlier tests **in the same run** in which bin `b` was hit. Counting tests instead of cycles makes the measure independent of how often a bin repeats inside one test.

### 2.1 ΔC: novelty on the spec bins of the RL observer (R-1)

Bin set `S_C` = the spec bins of `fifo_rl_observer.sv` (occupancy × operation, write-when-full runs, read-when-empty runs, reset in occupancy bucket), **minus every bin whose hit implies a hit of a rare bin in `S_R`** (§4.6). With `S_R` of §4.3 at N = 40, 14 bins are removed and `|S_C| = 31` of 45.

```
ΔC_t = (1 / |S_C|) · Σ_{b ∈ H_t(S_C)} 1 / √(1 + m_b(t))        ∈ [0, 1]
```

A bin seen for the first time in the run gives 1; a bin seen in every earlier test fades as 1/√t. This is the count-based form of R-1. It is dense: it is non-zero in every test, unlike the current `new_coverage_bins`, which was non-zero in only 11–17 of 200 tests in the 2026-10-24 loop check (scope §16.2).

### 2.2 ΔR: novelty on the spec rare-bin register (R-2)

Bin set `S_R` = the rare bins of FIFO plan v1.3 §4.5 that are reachable within one test at the frozen N (§4.3 below). Hits come from `fifo_sva_stats::rb_hits` (cover properties RB01–RB13 in `fifo_assertions.sv`), read as a per-test difference.

```
ΔR_t = (1 / |S_R|) · Σ_{b ∈ H_t(S_R)} 1 / √(1 + m_b(t))        ∈ [0, 1]
```

The rare-bin register was written from the spec on 2026-09-25 and is frozen at G0 (FIFO plan §4.5), so this term carries no Trojan knowledge as long as G0 is signed before any Trojan exists. Ablation A-noR (β = 0) remains mandatory (protocol §14).

### 2.3 D: detector events (R-3)

```
D_t = 1  if det_sb_data + det_sb_flag + det_sb_hold + det_sva_bb > 0 in test t, else 0
```

BB setting: scoreboard checks and **BB assertions only**. `det_sva_gb` reads DUT internals (`count`, `wr_ptr`, `rd_ptr`) and enters D only in the GB setting, which is labelled separately (scope §6.2, §7).

### 2.4 Cost

```
Cost_t = min(1, cycles_t / L)
```

`L` = the nominal test length in monitored cycles: N transactions + 2 start-of-test reset cycles + 2 tail idle cycles + 2 cycles for the monitor (about N + 6). Logged for completeness. See §4.2: in the current loop it is constant.

### 2.5 Combination

```
r_t = clip_[0,1]( (α·ΔC_t + β·ΔR_t + γ·D_t) / (α + β + γ) − λ·Cost_t )
```

with α, β, γ, λ ≥ 0 and α + β + γ > 0. Dividing by α + β + γ keeps `r_t ≤ 1` for any weights, so changing a weight does not change the reward scale the policy sees.

## 3. Logging (protocol §11 names)

New columns per test, after `reward_total`:

| Column | Content |
|---|---|
| `reward_dC` | ΔC_t |
| `reward_dR` | ΔR_t |
| `reward_D` | D_t |
| `reward_cost` | Cost_t |
| `reward_dS` | `NA` (GB structural term, Q1 only) |
| `new_rare_bins` | number of rare bins hit for the first time in the run |
| `rb_mask` | rare bins hit in this test, 13 characters, RB01 first (`0100…`) |

`reward_mode` gets a new value `v02`; `binary` and `graded` stay for the RB-01 loop check. The weights go into `policy_params` (`…;w=α/β/γ/λ`), so every row records the reward that produced it.

`crn_check.py` must **not** compare reward columns: two policies that receive the same stimulus still have different histories `m_b(t)`, so their rewards differ by design.

## 4. Findings from the current code that the design must handle

### 4.1 The start-of-test reset is credited to the wrong test

Every test starts with a 2-cycle reset (`fifo_knob_seq`, `start_reset_cycles = 2`; reset policy L-4, G0 draft §2.5). At the first reset cycle the FIFO still holds what the **previous** test left. Two things are then credited to the new test:

- the RL observer marks bin `B_RST + occ_bucket(occ)` (reset in occupancy bucket), so the current `new_coverage_bins` column already has this problem;
- the cover properties RB08 (`$fell(rst_n) && occ == DEPTH`) and RB09 (`$fell(rst_n)` with partial occupancy) can fire: RB08 when the previous test ended with a full FIFO, RB09 when it ended with 1–31 items. How often this happens has not been counted: the current CSV has no per-test rare-bin column. It is counted from `rb_mask` (§3) in the v0.2 checks (§6), before G0.

The occupancy at the end of test t−1 is caused by the arm chosen for t−1, but that reward has already been paid. **Proposal:** the reward window of a test starts after its start-of-test reset. Bins and rare bins hit during that reset are credited to no test. They are an artefact of the reset policy, identical for every method. RB08 and RB09 can still be earned through resets injected by `k_reset`, which is what they mean as arm behaviour. Implementation: the observer skips the first `start_reset_cycles` reset samples of each test, and the test takes the `rb_hits` snapshot when the observer has seen them.

This changes the semantics of the existing `new_coverage_bins` column. It should be logged as an ISSUE whether or not v0.2 adopts the fix.

### 4.2 Cost is constant, so λ has no effect

All presets have `reset_at_start = 1`. Gap cycles and injected resets are counted inside N (`fifo_knob_seq` counting rule). Every test therefore has the same length, whatever the arm, and `Cost_t` is the same for every test. A constant penalty does not change which arm is best; with clipping it only distorts the scale. **Proposal:** λ = 0 for the FIFO Q2 study. Pre-register ablation A-λ as **not applicable** for fixed-length tests, with this reason. Cost becomes informative only if test length varies (episodic tests without reset, A-5; stop-on-event).

### 4.3 Some rare bins cannot be reached in one test at N = 40

Each test starts with a reset, and the rare-bin model resets with it (FIFO plan §4.5: "RB-07 counts since the last reset because each RL test starts with a reset"). Minimum cycles inside one test:

| Bin | Needs | Min. transactions | Reachable at N = 40 |
|---|---|---|---|
| RB-05 full → empty fast | 32 writes, then 32 reads | 64 | **no** |
| RB-07 4·DEPTH writes since reset | 128 accepted writes | 128 | **no** |
| RB-06 empty → full fast | 32 writes | 32 | yes |
| RB-01, RB-03, RB-12 | fill to 28–32, then 1–8 more | 33–36 | yes |
| RB-08 | fill to 32, then a reset from `k_reset` while full | 32 + a reset | **in principle only** (below) |
| others | short patterns | < 25 | yes |

RB-08 does not count the start-of-test reset (§4.1), so inside a test it needs a reset from `k_reset` at a moment when the FIFO is full. These resets are random: among the 10 presets only A5 (`RST_FREQ`, 1 % per transaction) and A9 (`RST_RARE`, 0.1 % per transaction) inject them. RB-08 is therefore reachable in principle at N = 40, but not guaranteed in a given test or run. It is kept in `S_R` below, because scope §8 asks for reachability, not for a hit rate; §7 question 3 asks whether to keep it.

T12 shows that every bin is reachable in a handwritten test, but the denominator of ΔR must use the bins reachable **at the frozen N** (scope §8: a bin enters the denominator only when shown reachable). **Proposal:** `S_R` is fixed together with N (G0 item 5). At N = 40, `|S_R| = 11`. If N ≥ 128, all 13 bins qualify. A short directed check for each bin at the chosen N (or the argument above) goes into the G0 record.

### 4.4 Two ablations are degenerate by construction

- **A-λ:** not applicable (§4.2).
- **A-γ:** D is zero on a clean DUT and, with a Trojan, fires only after the payload is visible, that is after activation. Before the first detection in a run, D adds nothing. The primary metric is time to first activation (scope §11), so A-γ is expected to show no effect on it. It can only change later tests (repeated activation, detection counts).

The informative ablations are therefore A-α and A-β (= A-noR). A reviewer will ask about this. It is better to state it in G0 than after the results.

### 4.5 The reward scale matters for UCB1

The 2026-10-24 loop check (lab notebook §A, entry of 2026-10-24) found UCB1 with c = 1 close to round-robin: the gap between arms was about 0.16, the exploration bonus about 0.73. ΔC and ΔR as defined above are smaller still (typical values well below 0.1 once common bins have saturated). With c = 1, UCB1 will explore almost uniformly. This is a policy question (RL-04/05: Thompson sampling, tuned c, sliding-window UCB), not a reason to inflate the reward. But both must be chosen together, on pseudo-targets, within the same tuning budget for every method (P-5).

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

**Proposal:** an observer bin leaves `S_C` when its hit implies a hit of a rare bin in `S_R`. At N = 40 this removes the 14 bins above, so `|S_C| = 31`. Each of these events then enters the reward once, through ΔR, and A-noR removes it completely. The cost is detail on resets: bins 39–43 are replaced by the single bin RB09. Bins 28, 29, 33, 34 (runs of 1 and 2) and 38 (reset when empty) stay in `S_C`. If a rare bin leaves `S_R` (for example RB-08, §7 question 3), its observer bins return to `S_C` by the same rule.

The rule also makes leave-one-out simple (§5): no bin left in `S_C` implies a rare bin, so removing RB-k from `S_R` is enough.

The equivalence above follows from the code. It is checked on data before merging the v0.2 code (§6).

## 5. How to choose the open details without leakage

Two details are open: the aggregation (sum over hit bins, as above, or the **max** novelty among hit bins, which gives larger values and rewards the single rarest bin) and the weights.

- **Aggregation: chosen on pseudo-targets, before G0, by leave-one-out.** For each reachable rare bin RB-k: remove RB-k from `S_R`. The observer bins that encode or imply RB-k are already out of `S_C` (§4.6), so the reward then carries no signal of the target. Run the loop and measure the first test that hits RB-k. Without this, the reward contains the target and the check is circular. The same rule applies to any further RB-01 loop check with a v0.2 reward.
- **Weights: formula, grid and selection rule frozen at G0; values selected on the dev split.** The dev/test split is G0 item 8 and waits for a Red (protocol §5.3), so the choice of weight values is **pending G0 item 8**. Until then, every run that needs a v0.2 reward (the RL-04/05 policy selection on pseudo-targets, loop checks) uses α = β = 1, γ = 0, λ = 0. These values are not tuned; they are replaced by the values that G0 item 8 selects. Proposed grid for G0: α ∈ {0.5, 1}, β ∈ {0, 0.5, 1}, γ ∈ {0, 0.25}, λ = 0, so 12 configurations. The selection rule (for example best median time to first activation on dev, ties broken by the simpler configuration) and the tuning budget (configurations × dev seeds) are the same for every method that has hyperparameters (P-5).

## 6. Implementation plan (after review)

| File | Change |
|---|---|
| `fifo_rl_observer.sv` | per-test bin set `H_t`, per-bin test counts `m_b`, ΔC over `S_C` without the bins of §4.6; skip start-of-test reset samples (§4.1) |
| `fifo_rl_test.sv` | `rb_hits` snapshot after the start reset, `H_t(S_R)`, ΔR, D, Cost, `r_t`; new columns; `reward_mode = v02`; weight plusargs |
| `config/rl.cfg`, `run_rl.do`, `Makefile` | `RL_REWARD v02`, `RL_W_C`, `RL_W_R`, `RL_W_D`, `RL_W_COST`, `RL_RB_SET` |
| `scripts/rl_summary.py` | mean of each component per policy |
| `docs/03` §11 (Quân) | the new columns; `test_start_ns` |

Checks before merging: CRN check still passes (stimulus unchanged); on the clean DUT `reward_D = 0` in every test; `r_t ∈ [0, 1]` in every row; a hand-computed ΔC and ΔR for 3 tests of one run matches the CSV; in every test, the `rb_mask` bits of RB01–RB04, RB08 and RB09 agree with the observer bins of §4.6 (the equivalence, checked on data); the number of tests whose start-of-test reset hits RB08 or RB09 is counted and reported (§4.1).

## 7. Questions for Quân and the advisor

1. Adopt the start-of-test reset rule of §4.1? It also changes `new_coverage_bins` and should get an ISSUE.
2. λ = 0 and A-λ marked not applicable (§4.2)?
3. `S_R` tied to the frozen N (§4.3)? At N = 40, RB-05 and RB-07 are out, and RB-08 is reachable in principle only: keep it in `S_R`?
4. Weight grid and tuning budget of §5, with α = β = 1, γ = λ = 0 until G0 item 8: acceptable as the G0 entry for item 6?
5. Is stating the expected null result of A-γ in G0 acceptable (§4.4)?
6. Remove from `S_C` the 14 observer bins that encode or imply a rare bin (§4.6)?

## 8. Changes after review (2026-12-09, PR #19)

1. Dev split not available: the choice of weight values is pending G0 item 8; α = β = 1, γ = λ = 0 until then (§1, §5).
2. ΔC and ΔR overlap: the overlap covers 14 observer bins, not only bins 30 and 35 (§4.6). They are removed from `S_C`, which also simplifies leave-one-out (§2.1, §5) and adds a data check (§6).
3. Commit reference: no change; `f72416a` was the head of `main` when the note was written.
4. RB09 frequency in §4.1: the old sentence gave a frequency that was not counted on data. It now says "can fire"; the count comes from `rb_mask` in the v0.2 checks (§4.1, §6).
5. RB-08 at N = 40: reachable in principle only, through a random `k_reset` reset while full (§4.3, §7 question 3).
