# Synchronous FIFO: Verification Plan and Test Plan (UVM)

| Field | Value |
|-------|-------|
| **Design Name** | `sync_fifo` |
| **Author** | Vũ Minh Quân |
| **Date Created** | 2026-09-17 |
| **Last Updated** | 2026-12-03 |
| **Version** | 1.3 |
| **Status** | Executed; all open items O1–O9 closed or decided (§9.4). Candidate G0 artifact for the FIFO (study protocol `docs/03` §4) |
| **Tools** | Questa 2021.2, UVM 1.1d |
| **Methodology** | UVM (Universal Verification Methodology) |
| **Language** | SystemVerilog (IEEE 1800-2017) |

> **Reading guide:** Sections 1–8 are the plan as written before implementation. Where the implementation differs, the plan is annotated in place. [Section 9](#9-execution-status-and-results) records what was actually run, the results, and what is still open. Full report: [FIFO_Verification_Report.pdf](report/FIFO_Verification_Report.pdf).

| Version | Date | Change |
|---|---|---|
| 1.0 | 2026-09-17 | Initial plan |
| 1.1 | 2026-11-06 | Plan aligned with implementation; status columns, results and open items added |
| 1.1.1 | 2026-11-16 | Paths changed to the repository layout (§3.3, §3.4); O7 scoreboard part done; O8, O9 added |
| 1.2 | 2026-11-25 | Scoreboard replaced by the PR #1 reference model (own occupancy; data, flag and hold checks; reset). Regression and bug injection re-run (§9). O8 closed; O1 flag part closed |
| 1.3 | 2026-12-03 | **Plan of record for the study** (lab notebook ISSUE-012): §0, §3.6 knob library, §3.7 scoreboard rules and §4.5 rare-bin register merged from the study plan `89ae1f3` and updated to the implementation. Assertions split into BB/GB groups with new BB assertions A11–A14, reported through UVM once per event (O2, O9). New tests T07, T11 (reset during traffic), T12 (rare-bin reachability). Occupancy and transition coverage (O4); `default:` exclusion (O5); DEPTH = 32 fixed by the spec (O6). Regression and bug injection re-run (§9) |

---

## 0. Role of This DUT in the Hardware Trojan Study

> Merged from the study plan (`89ae1f3` §0) on 2026-12-03; this document is now the single FIFO plan of record (lab notebook ISSUE-012).

- **MVP host only.** The FIFO is used to build the UVM + policy pipeline and as a host for generated (Tier-B) Trojans with controlled rarity. It is not standalone evidence; the study uses three DUTs (`docs/01` §3.6, DEC-018).
- **Coverage closure is not the research target.** Random and RL stimulus both close FIFO coverage quickly (Gadde et al., SMACD 2024). The research target is activation of rare sequential Trojan triggers.
- **Trojan-agnostic plan.** Everything here (coverage, rare-bins, detectors, knobs, the handwritten tests) is derived from the FIFO specification only and is frozen and hashed at gate G0 **before** any FIFO Trojan is generated. Blue maintains this document; Red never edits it.
- **Detector admissibility.** Only interface checks (scoreboard; BB assertions, §5) are admissible black-box detectors. Assertions on internal signals (GB) are reported separately (`docs/01` §6, §7).
- **Handwritten suite = baseline B-H.** The tests of §6 are the reference baseline of the study (`docs/03` §7.1, DEC-015).

---

## 1. DUT Overview

### 1.1 Description

The DUT is a **synchronous FIFO** (First-In-First-Out) buffer operating in a single clock domain. It stores up to 32 words of 8-bit data using a register-file memory array. Full/empty status is tracked via a **counter-based** approach (as opposed to the extra-pointer-bit method). The FIFO is used to decouple producer/consumer timing — a producer writes data in bursts, the consumer reads at its own pace, and the FIFO absorbs the difference.

### 1.2 Block Diagram

```
                    ┌──────────────────────────────────┐
                    │          sync_fifo                │
     clk ──────────▶│                                  │
     rst_n ─────────▶│  ┌────────────────────────────┐ │
                    │  │  mem[0:31]  (8-bit × 32)    │ │
     wr_en ─────────▶│  │                            │ │
     data_in[7:0] ──▶│  │   wr_ptr ──▶ [write side]  │──▶ full
                    │  │                            │ │
     rd_en ─────────▶│  │   rd_ptr ──▶ [read side]   │──▶ empty
                    │  │                            │──▶ data_out[7:0]
                    │  │   count ──▶ [status logic]  │ │
                    │  └────────────────────────────┘ │
                    └──────────────────────────────────┘
```

### 1.3 Port List

| Port | Direction | Width | Description |
|------|-----------|-------|-------------|
| `clk` | input | 1 | System clock (100 MHz, 10ns period) |
| `rst_n` | input | 1 | Active-low synchronous reset |
| `wr_en` | input | 1 | Write enable — stores `data_in` when `!full` |
| `rd_en` | input | 1 | Read enable — outputs next word when `!empty` |
| `data_in` | input | 8 | Write data |
| `data_out` | output | 8 | Read data (**registered** — updates 1 cycle after `rd_en`) |
| `full` | output | 1 | High when `count == DEPTH` (**combinational**) |
| `empty` | output | 1 | High when `count == 0` (**combinational**) |

### 1.4 Parameters

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `DATA_WIDTH` | int | 8 | Bit-width of each FIFO word |
| `DEPTH` | int | 32 | Number of entries in the FIFO |

### 1.5 Internal Signals (from RTL analysis)

| Signal | Width | Description |
|--------|-------|-------------|
| `mem[0:DEPTH-1]` | DATA_WIDTH × DEPTH | Register-file memory array |
| `wr_ptr` | `$clog2(DEPTH)` = 5 bits | Write pointer (wraps at DEPTH-1 → 0 via natural overflow) |
| `rd_ptr` | `$clog2(DEPTH)` = 5 bits | Read pointer (same wrap behavior) |
| `count` | `$clog2(DEPTH)+1` = 6 bits | Occupancy counter (0 to DEPTH) |

### 1.6 Design Decisions & Verification Implications

| # | Design Decision | RTL Evidence | Verification Implication |
|---|----------------|-------------|--------------------------|
| D1 | **Synchronous reset** (not async) | `always_ff @(posedge clk) if (!rst_n)` | Reset only takes effect at next `posedge clk`. Driver must hold `rst_n=0` for multiple cycles. |
| D2 | **Writes gated by `!full`** | `wr_en && !full` (write block) | Overflow is silently ignored — no error flag. Must verify data isn't corrupted. |
| D3 | **Reads gated by `!empty`** | `rd_en && !empty` (read block) | Underflow is silently ignored. `data_out` holds its last value. |
| D4 | **`data_out` is registered** | Inside `always_ff`, updates on `posedge clk` | Output appears **1 cycle after** `rd_en`. Monitor must sample `data_out` with this latency. |
| D5 | **`full`/`empty` are combinational** | `assign full = (count == DEPTH)` | Flags update **same cycle** as count changes. No 1-cycle delay on flags. |
| D6 | **Simultaneous R/W: count unchanged** | `2'b11: count <= count` (counter case) | When both R+W valid: one word in, one word out, net zero change. |
| D7 | **Counter-based full/empty** | `count` register, not extra pointer bit | Simpler to verify — count is directly observable. |
| D8 | **Pointer wrap via natural overflow** | `wr_ptr` is 5 bits, wraps 31→0 automatically | Works because DEPTH=32 is a power of 2. **Would break for non-power-of-2 depths.** |
| D9 | **Memory not cleared on reset** | Only pointers and count reset, not `mem[]` | Old data remains in memory after reset, but is inaccessible (pointers reset). Not a bug, but worth knowing. |

---

## 2. Feature Extraction Matrix

| ID | Feature | Description | Verified By | Priority |
|----|---------|-------------|-------------|----------|
| F01 | Reset behavior | `rst_n=0`: `wr_ptr=0`, `rd_ptr=0`, `count=0`, `data_out=0`, `empty=1`, `full=0` | T01, A01 | P0 |
| F02 | Single write | `wr_en=1 && !full` stores `data_in` at `mem[wr_ptr]`, increments `wr_ptr` | T02, T09 | P0 |
| F03 | Single read | `rd_en=1 && !empty` outputs `mem[rd_ptr]` to `data_out` (next cycle), increments `rd_ptr` | T02, T09 | P0 |
| F04 | Full flag assertion | `full` goes high when `count` reaches `DEPTH` (32) | T03, A02, cp_full | P0 |
| F05 | Empty flag assertion | `empty` goes high when `count` reaches 0 | T04, A03, cp_empty | P0 |
| F06 | Overflow protection | Write when `full=1` is silently ignored: no corruption of stored data or pointers | T06, A04 | P0 |
| F07 | Underflow protection | Read when `empty=1` is silently ignored: `data_out` holds last value | T07, A05 | P0 |
| F08 | FIFO ordering (FIFO property) | Data read out in exact same order as written in | T08, scoreboard | P0 |
| F09 | Simultaneous R/W | `wr_en=1 && rd_en=1` when neither full nor empty: both execute, count unchanged | T05, cx_wr_rd, A10 | P1 |
| F10 | Pointer wrap-around | `wr_ptr`/`rd_ptr` correctly wrap from 31→0 after sustained operation | T10, scoreboard | P1 |
| F11 | Full/empty mutual exclusion | `full` and `empty` are never both 1 simultaneously | A07 | P0 |
| F12 | Stress robustness | No failures under 1000+ random constrained transactions | T09, coverage | P2 |
| F13 | Count arithmetic | `count` +1 on write only, −1 on read only, unchanged on simultaneous R/W, never > DEPTH | A06, A08, A09, A10 | P0 |
| F14 | Reset during traffic | A reset in the middle of traffic empties the FIFO; only data written afterwards is read back | T11, A01, scoreboard | P0 |
| F15 | Interface-level flag and output behaviour | Flags respond to accepted operations, stay stable on idle cycles; `data_out` holds without an accepted read | A11–A14, scoreboard 1.2/1.4 | P0 |

> F13 was added during implementation, when assertions A08–A10 were written. F14 and F15 were added in v1.3 (O7, O9). The final status of each feature is in [Section 9.2](#92-feature-status).

---

## 3. Verification Architecture (UVM)

### 3.1 UVM Testbench Block Diagram

```mermaid
flowchart TD
    subgraph TOP["tb_top.sv (module)"]
        CLK["Clock Generator<br/>10ns period"]
        IF["fifo_if<br/>(interface)"]
        DUT["sync_fifo<br/>(DUT)"]
        CLK --> IF
        IF <--> DUT
    end

    subgraph TEST["fifo_test (extends uvm_test)"]
        subgraph ENV["fifo_env (extends uvm_env)"]
            subgraph AGENT["fifo_agent (extends uvm_agent)"]
                SEQR["fifo_sequencer<br/>(extends uvm_sequencer)"]
                DRV["fifo_driver<br/>(extends uvm_driver)"]
                MON["fifo_monitor<br/>(extends uvm_monitor)"]
            end
            SCB["fifo_scoreboard<br/>(extends uvm_scoreboard)"]
            COV["fifo_coverage<br/>(extends uvm_subscriber)"]
        end
    end

    SVA["fifo_assertions<br/>(bind module)"]

    SEQ["fifo_sequence<br/>(extends uvm_sequence)"]

    SEQ -->|"start(sequencer)"| SEQR
    SEQR -->|"seq_item_port"| DRV
    DRV -->|"drives via drv_cb"| IF
    IF -->|"observes via mon_cb"| MON
    MON -->|"analysis_port.write()"| SCB
    MON -->|"analysis_port.write()"| COV
    SVA -->|"bind"| DUT
```

### 3.2 Component Responsibilities

| Component | File | UVM Base Class | Responsibility |
|-----------|------|----------------|----------------|
| Interface | `fifo_if.sv` | *(not a class)* | Bundles signals, clocking blocks (`drv_cb`, `mon_cb`), modports |
| Sequence Item | `fifo_seq_item.sv` | `uvm_sequence_item` | One atomic transaction: `rand` fields (`wr_en`, `rd_en`, `data_in`) + DUT outputs (`data_out`, `full`, `empty`) |
| Sequence | `fifo_sequence.sv` | `uvm_sequence` | Randomized and directed sequences; `fifo_directed_sequence` sets each cycle explicitly (`op`, `writes`, `reads`, `reset_cycles`) |
| Sequencer | `fifo_sequencer.sv` | `uvm_sequencer` | Arbitrates between sequences, passes items to driver (mostly boilerplate) |
| Driver | `fifo_driver.sv` | `uvm_driver` | Gets seq_items via `seq_item_port`, drives DUT pins through `drv_cb`, applies the initial reset |
| Monitor | `fifo_monitor.sv` | `uvm_monitor` | Passively samples all signals via `mon_cb`, broadcasts via `uvm_analysis_port` |
| Scoreboard | `fifo_scoreboard.sv` | `uvm_scoreboard` | Receives from monitor via `uvm_tlm_analysis_fifo` (`mon_fifo`). Reference queue `[$]` with its own occupancy (never uses the DUT's `full`/`empty`). Checks 1.1 read data (1-cycle latency), 1.2 `full`/`empty` against the model, 1.4 `data_out` holds when there is no read. Clears the model on `rst_n = 0` |
| Coverage | `fifo_coverage.sv` | `uvm_subscriber` | Receives from monitor; samples the covergroup on every non-reset item; keeps its own spec occupancy model for `cp_occupancy` and transitions |
| Agent | `fifo_agent.sv` | `uvm_agent` | Bundles sequencer + driver + monitor, supports `UVM_ACTIVE`/`UVM_PASSIVE` mode |
| Environment | `fifo_env.sv` | `uvm_env` | Instantiates agent + scoreboard + coverage, connects TLM ports |
| Test | `fifo_test.sv` | `uvm_test` | Base test + 7 tests (§6.1) |
| Assertions | `fifo_assertions.sv` | *(module, not class)* | SVA bound to the DUT: BB and GB assertion groups, cover properties C01–C05, rare-bin cover properties RB01–RB13; failures reported through `uvm_error` once per event |
| SVA counters | `fifo_sva_stats.sv` | *(class, static)* | Failure events per group (BB/GB) and rare-bin hits, shared between the assertion module and UVM classes (RL CSV columns `det_sva_bb`, `det_sva_gb`) |
| Package | `fifo_pkg.sv` | — | Bundles all class `include`s, `import uvm_pkg::*` |
| Top | `tb_top.sv` | *(module)* | Clock gen, DUT + interface instantiation, `config_db` set of the virtual interface, SVA `bind`, `run_test()` |

### 3.3 File Hierarchy (as implemented)

Paths are relative to the repository root (`rl-uvm-hw-trojan/`). The testbench was first developed in a standalone `00_uvm_fifo/{rtl,tb,scripts,doc}` tree; in this repository `tb/` is `uvm/fifo_uvm/` and the RTL is in the root `rtl/` folder.

```
rl-uvm-hw-trojan/
├── rtl/sync_fifo.sv              DUT with bug-injection switches (all off by default)
├── rtl/sync_fifo_clean.sv        same DUT without switches (used by the RL flow)
├── config/rl.cfg                 single configuration source of the RL loop
└── uvm/
    ├── fifo_uvm/                 testbench ("tb/")
    │   ├── fifo_if.sv            interface + clocking blocks
    │   ├── fifo_pkg.sv           package: includes all classes in dependency order
    │   ├── fifo_sva_stats.sv     SVA event and rare-bin counters (shared with the bound module)
    │   ├── fifo_seq_item.sv      fifo_sequence.sv   fifo_sequencer.sv
    │   ├── fifo_driver.sv        fifo_monitor.sv    fifo_agent.sv
    │   ├── fifo_scoreboard.sv    fifo_coverage.sv   fifo_env.sv
    │   ├── fifo_test.sv          fifo_base_test + 7 tests
    │   ├── fifo_assertions.sv    SVA module (bound to DUT): BB/GB groups, covers, rare bins
    │   ├── tb_top.sv             single top for both flows: clock, DUT, interface, bind, run_test()
    │   ├── Makefile              questa_sim / result / gui / regress / bugs
    │   └── fifo_knobs.sv, fifo_knob_seq.sv, fifo_rl_observer.sv, rl_bandit.sv,
    │       rl_csv_logger.sv, fifo_rl_test.sv   RL loop (knobs: §3.6)
    ├── scripts/                  run_one.sh, regress.sh, bugs.sh, gui.sh, build_report.py, crop_wave.py
    └── doc/                      this plan, report/, results/
```

### 3.4 Compile and Run

```bash
cd uvm/fifo_uvm
make questa_sim TESTNAME=fifo_test_random                 # one test (UVM 1.1d bundled with Questa)
make result TESTNAME=fifo_test_random SEED=3              # one test + full result set in out/runs/
make regress                                              # all tests x 5 seeds, merged coverage
make bugs                                                 # bug-injection campaign
```

Compile order used by the scripts: `fifo_if.sv` → `fifo_pkg.sv` → `sync_fifo.sv` (with `+cover`) → `fifo_assertions.sv` → `tb_top.sv`.

### 3.5 `fifo_pkg.sv` Include Order

```systemverilog
package fifo_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "fifo_seq_item.sv"      // 1. transaction (no dependencies)
  `include "fifo_sequence.sv"      // 2. sequences (depends on seq_item)
  `include "fifo_sequencer.sv"     // 3. sequencer (depends on seq_item)
  `include "fifo_driver.sv"        // 4. driver (depends on seq_item)
  `include "fifo_monitor.sv"       // 5. monitor (depends on seq_item)
  `include "fifo_agent.sv"         // 6. agent (depends on drv + mon + seqr)
  `include "fifo_scoreboard.sv"    // 7. scoreboard (depends on seq_item)
  `include "fifo_coverage.sv"      // 8. coverage (depends on seq_item)
  `include "fifo_env.sv"           // 9. env (depends on agent + scb + cov)
  `include "fifo_test.sv"          // 10. test (depends on env + sequences)
endpackage
```

> In the repository, `fifo_pkg.sv` also includes the RL loop classes (`fifo_knobs`, `fifo_knob_seq`, `fifo_rl_observer`, `rl_bandit`, `rl_csv_logger`, `fifo_rl_test`) between these files. They do not change the four tests above.


### 3.6 Knob-Driven Sequence Library (DUT-agnostic interface)

> Merged from the study plan (`89ae1f3` §3.7) and updated to the implementation (`fifo_knobs.sv`, `fifo_knob_seq.sv`, PR #1). Knob definitions: `docs/01` §9.1. Frozen at G0.

The policy never picks FIFO-specific scenarios. Each test it sets a knob vector; the knob sequence turns it into N cycles.

| Knob | FIFO meaning | Levels (as implemented) |
|------|--------------|--------|
| `k_mix` | Weights over op kinds WR / RD / WR+RD / IDLE | BASE 36/16/24/24 (marginals of π₀), WR 70/10/10/10, RD 10/70/10/10, WRRD 15/15/60/10, BAL 25/25/25/25 |
| `k_burst` | Run length of the same op kind | short 1–2 / medium 3–8 / long 9–40 cycles |
| `k_gap` | IDLE cycles between bursts | 0 / 1–4 / 5–20 |
| `k_data` | `data_in` mode | uniform / corner {00, FF, 01, 02, 04, 08, 10, 20, 40, 80} / repeat within burst / reuse of the last 32 written values |
| `k_reset` | Reset injection per cycle | 0 / 0.1 % / 1 % |
| `k_replay` | Replay one of the last 8 bursts at a burst boundary (25 %) | off / on |

Full grid: 5 × 3 × 3 × 4 × 3 × 2 = 1,080 vectors. The loop currently uses 10 named presets:

| Arm | Vector | Intent |
|---|---|---|
| A0 | π₀: the `fifo_seq_item` default constraints, i.i.d. per cycle (= `fifo_test_random` distribution) | Frozen baseline B0 |
| A1 | WR mix, medium bursts | Approach and stay full |
| A2 | RD mix, medium bursts | Approach and stay empty |
| A3 | WRRD mix, medium bursts | Concurrency |
| A4 | BAL mix, long bursts, short gaps | Boundary transitions |
| A5 | BASE mix, short bursts, reset 1 % | Reset interleaving |
| A6 | BASE mix, short bursts, corner data | Data-pattern conditions |
| A7 | BAL mix, medium bursts, repeated data | Repeated values |
| A8 | BAL mix, short bursts, long gaps | Sparse traffic |
| A9 | BAL mix, medium bursts, short gaps, reused data, reset 0.1 %, replay | History-dependent patterns |

Each test starts with a 2-cycle reset and ends with 2 idle cycles (not counted in N). N, B, the presets and π₀ are frozen at G0 (`config/rl.cfg`).

### 3.7 Scoreboard Reference-Model Rules

> Merged from the study plan (`89ae1f3` §3.8); implemented by the v1.2 scoreboard (PR #3).

The reference model tracks its **own** occupancy and never trusts the DUT's `full`/`empty`, so a corrupted flag cannot mislead it. On each monitor sample (pre-edge values):

```text
if (!rst_n):           ref_q.delete(); expect data_out == 0; skip all checks
1.1 data:              if the previous sample had an accepted read, data_out == the value popped then
1.4 hold:              otherwise data_out == its expected held value
1.2 flags:             full  == (ref_q.size() == DEPTH);  empty == (ref_q.size() == 0)
wr_acc = wr_en && (ref_q.size() != DEPTH)
rd_acc = rd_en && (ref_q.size() != 0)
if (rd_acc)            exp = ref_q.pop_front()     // compared with data_out at the NEXT sample
if (wr_acc)            ref_q.push_back(data_in)
```

When empty with both enables, only the write is accepted, so the scoreboard does not pop the word just written. Items left in the model at the end of a test are reported, not failed: a test may legitimately end with a non-empty FIFO, and an occupancy divergence is already caught on every cycle by check 1.2 (O1).

---

## 4. Coverage Plan

### 4.1 Functional Coverage

| Covergroup | Coverpoint / Cross | Bins | Description | Target | Implemented | Result |
|------------|-------------------|------|-------------|--------|:---:|---|
| `fifo_cg` | `cp_wr_en` | `{0}`, `{1}` | Write enable toggle | 100% | Yes | 100% |
| | `cp_rd_en` | `{0}`, `{1}` | Read enable toggle | 100% | Yes | 100% |
| | `cx_wr_rd` | cross `cp_wr_en × cp_rd_en` | All 4 combos: (0,0) (0,1) (1,0) (1,1) | 100% | Yes | 100% |
| | `cp_full` | `{0}`, `{1}` | Full flag both states | 100% | Yes | 100% |
| | `cp_empty` | `{0}`, `{1}` | Empty flag both states | 100% | Yes | 100% |
| | `cx_wr_full` | cross `cp_wr_en × cp_full` | Catches write-when-full scenario | 100% | Yes | 100% |
| | `cx_rd_empty` | cross `cp_rd_en × cp_empty` | Catches read-when-empty scenario | 100% | Done | 100% (merged; 0 hits in some seeds) |
| | `cp_data_in` | `zero={0}`, `low={[1:127]}`, `high={[128:254]}`, `max={255}` | Data value distribution | 100% | Yes | 100% |
| | `cp_occupancy` | `empty_={0}`, `low_={[1:8]}`, `mid_={[9:16]}`, `high_={[17:24]}`, `near_full_={[25:31]}`, `full_={32}` | FIFO fill levels (spec occupancy model in the coverage class) | >95% | Yes (v1.3) | §9.1 |
| | `cp_full_trans`, `cp_empty_trans`, `cp_occupancy_trans` | see §4.2 | Transitions | 100% | Yes (v1.3) | §9.1 |

### 4.2 Transition Coverage (Advanced)

**Status: implemented in v1.3** (O4 closed), as transition bins of `fifo_cg`. Occupancy comes from the coverage class's own spec model, not from DUT internals.

| Coverpoint | Transitions | Description |
|-----------|-------------|-------------|
| `cp_full_trans` | `0 => 1`, `1 => 0` | Full flag rising and falling edges |
| `cp_empty_trans` | `0 => 1`, `1 => 0` | Empty flag rising and falling edges |
| `cp_occupancy_trans` | `0 => 1` (first write), `31 => 32` (becomes full), `32 => 31` (leaves full), `1 => 0` (becomes empty) | Critical occupancy transitions |

### 4.3 Code Coverage Targets

| Metric | Target | Exclusions | Result |
|--------|--------|------------|---|
| Line coverage | >95% | The `default:` statement of the count case (unreachable: all four values of the 2-bit selector are listed); excluded by the regression scripts with a written comment (O5) | §9.1 |
| Branch coverage | >95% | Same `default:` branch (O5) | §9.1 |
| Toggle coverage | >90% | None | §9.1 (`rst_n` 1→0 now toggles: T11, T12) |
| Expression coverage | >90% | `wr_en && !full`, `rd_en && !empty`: all truth table rows | §9.1 |

### 4.4 Coverage Closure Strategy

```
1. Run T09 (random_stress, 1000+ transactions) → generate initial coverage
2. Analyze coverage report:
   - `vcover report -details -annotate fifo_cov.ucdb`
3. Identify uncovered bins → map to directed tests:
   - cp_occupancy "full_" not hit? → run T03 (fill_to_full)
   - cx_wr_full (1,1) not hit? → run T06 (write_when_full)
4. Mark truly impossible bins as `ignore_bins` with justification
5. Re-run all tests → merge coverage → check ≥95%
```

### 4.5 Spec-Derived Rare-Bin Register (G0 artifact)

> Merged from the study plan (`89ae1f3` §4.5, written 2026-09-25 from the specification, before any Trojan existed) and implemented 2026-12-03 as cover properties in `fifo_assertions.sv`. The list is unchanged; only the formal encoding was added. After G0 it is never edited; changes become deviations (`docs/03` §20).

**Rules.** Derived only from the FIFO specification. All bins are observable at the interface (BB-admissible). "Accepted" is judged against a spec occupancy model inside the assertion module (§3.7 rules), never against DUT internals. A bin enters the rare-bin denominator only after a Blue-written directed test reaches it (`docs/01` §8): T12 (`fifo_test_rarebin_reach`) reaches all 13 and fails if any is missed. Hits are counted in `fifo_sva_stats::rb_hits` for the RL reward term R-2 (`docs/01` §16.2).

| ID | Rare behaviour (interface-observable) | Encoding (cover property) | Reached by |
|----|----------------------------------------|---|---|
| RB-01 | ≥ 3 consecutive write attempts while full | `(wr_en && occ == DEPTH) [*3]` | T12 |
| RB-02 | ≥ 3 consecutive read attempts while empty | `(rd_en && occ == 0) [*3]` | T12 |
| RB-03 | `wr_en && rd_en` while full (only the read accepted) | `wr_en && rd_en && occ == DEPTH` | T12 |
| RB-04 | `wr_en && rd_en` while empty (only the write accepted) | `wr_en && rd_en && occ == 0` | T12 |
| RB-05 | full → empty within ≤ DEPTH + 4 cycles | `(occ == DEPTH) ##[1:DEPTH+4] (occ == 0)` | T12 |
| RB-06 | empty → full within ≤ DEPTH + 4 cycles | `(occ == 0) ##[1:DEPTH+4] (occ == DEPTH)` | T12 |
| RB-07 | ≥ 4·DEPTH accepted writes since the last reset (≥ 4 pointer wraps) | `wr_since_rst == 4*DEPTH` | T12 |
| RB-08 | Reset asserted while full | `$fell(rst_n) && occ == DEPTH` | T12 |
| RB-09 | Reset asserted with 1 ≤ occupancy ≤ DEPTH − 1 | `$fell(rst_n) && 1 <= occ <= DEPTH-1` | T12 |
| RB-10 | ≥ 4 consecutive accepted writes with identical `data_in` | `wr_acc ##1 (wr_acc && data_in == $past(data_in)) [*3]` | T12 |
| RB-11 | Alternating `00`/`FF` over ≥ 4 consecutive accepted writes | both orders, 4 cycles | T12 |
| RB-12 | ≥ 8 consecutive cycles of accepted simultaneous R/W at occupancy ≥ DEPTH − 4 | `(wr_acc && rd_acc && occ >= DEPTH-4) [*8]` | T12 |
| RB-13 | ≥ 16 consecutive IDLE cycles followed by ≥ 8 consecutive accepted writes | `(!wr_en && !rd_en) [*16] ##1 wr_acc [*8]` | T12 |

Encoding notes (decided 2026-12-03, before G0): "consecutive" means consecutive clock cycles; reset bins are judged at the edge where reset arrives (`$fell(rst_n)`); RB-07 counts since the last reset because each RL test starts with a reset.

---

## 5. Assertion Plan

The table shows the properties **as implemented** in `uvm/fifo_uvm/fifo_assertions.sv`. The plan had 7 properties; A08–A10 were added during implementation, A01/A04/A05 were refined (see Note), and A11–A14 were added in v1.3 so that the black-box setting has its own assertions (O9).

**Group** BB = interface signals only (admissible as black-box detector); GB = reads DUT internals `count`, `wr_ptr`, `rd_ptr` (gray-box, reported separately; `docs/01` §6, §7).

| ID | Assertion label | Group | SVA Description | Condition (as implemented) | Feature | Result |
|----|--------------|:---:|-----------------|-----------|---------|---|
| A01 | `A01_RESET_STATE` | BB | After reset de-asserts, FIFO is in a clean state | `$rose(rst_n) \|-> (empty && !full)` | F01 | §9 |
| A02 | `A02_FULL_IFF_DEPTH` | GB | Full high if and only if count equals DEPTH | `full == (count == DEPTH)` | F04 | §9 |
| A03 | `A03_EMPTY_IFF_ZERO` | GB | Empty high if and only if count equals 0 | `empty == (count == 0)` | F05 | §9 |
| A04 | `A04_NO_WR_WHEN_FULL` | GB | A write attempt while full does not move the write pointer | `(full && wr_en) \|=> $stable(wr_ptr)` | F06 | §9 |
| A05 | `A05_NO_RD_WHEN_EMPTY` | GB | A read attempt while empty does not move the read pointer | `(empty && rd_en) \|=> $stable(rd_ptr)` | F07 | §9 |
| A06 | `A06_COUNT_BOUNDS` | GB | Count never exceeds DEPTH | `count <= DEPTH` | F13 | §9 |
| A07 | `A07_FULL_EMPTY_MUTEX` | BB | Full and empty never both high | `!(full && empty)` | F11 | §9 |
| A08 | `A08_COUNT_INC_ON_WRITE` | GB | Valid write only → count +1 | `(wr_en && !full && !(rd_en && !empty)) \|=> count == $past(count)+1` | F13 | §9 |
| A09 | `A09_COUNT_DEC_ON_READ` | GB | Valid read only → count −1 | `(rd_en && !empty && !(wr_en && !full)) \|=> count == $past(count)-1` | F13 | §9 |
| A10 | `A10_COUNT_STABLE_ON_RW` | GB | Valid simultaneous R/W → count unchanged | `(wr_en && !full && rd_en && !empty) \|=> $stable(count)` | F09, F13 | §9 |
| A11 | `A11_WR_CLEARS_EMPTY` | BB | An accepted write alone leaves the FIFO not empty | `(wr_en && !full && !rd_en) \|=> !empty` | F05, F15 | §9 |
| A12 | `A12_RD_CLEARS_FULL` | BB | An accepted read alone leaves the FIFO not full | `(rd_en && !empty && !wr_en) \|=> !full` | F04, F15 | §9 |
| A13 | `A13_DOUT_HOLD` | BB | Without an accepted read, `data_out` holds | `!(rd_en && !empty) \|=> $stable(data_out)` | F07, F15 | §9 |
| A14 | `A14_IDLE_FLAGS_STABLE` | BB | An idle cycle leaves both flags unchanged | `(!wr_en && !rd_en) \|=> ($stable(full) && $stable(empty))` | F15 | §9 |

Cover properties: `C01_FULL_REACHED`, `C02_EMPTY_REACHED`, `C03_SIMULTANEOUS`, `C04_WR_WHEN_FULL`, `C05_RD_WHEN_EMPTY`, and the rare-bin register RB01–RB13 (§4.5).

> [!NOTE]
> - All properties except A01 use `disable iff (!rst_n)`.
> - **A01** checks in the same cycle (`|->`), because `full` and `empty` are combinational from `count`.
> - **A04/A05** check only when a write/read is actually attempted. The plan's form (`full |=> $stable(wr_ptr) || !full`) was weaker.
> - **A06** checks count bounds (F13). Pointer wrap (F10) is checked by the scoreboard.
> - **Reporting (v1.3, O2):** a failure is reported with `` `uvm_error `` (id `SVA_BB` or `SVA_GB`), so UVM counts it, and **once per failure event**: a failure that persists over consecutive cycles is one event. Repeats are logged at `UVM_HIGH`. Event counts per group are kept in `fifo_sva_stats` and written to the RL CSV (`det_sva_bb`, `det_sva_gb`). Messages print `$sampled` values.

### Bind Strategy

```systemverilog
// In fifo_assertions.sv — keeps assertions separate from RTL
module fifo_assertions #(parameter int DATA_WIDTH = 8, parameter int DEPTH = 32) (
  input logic clk, rst_n,
  input logic wr_en, rd_en,
  input logic [DATA_WIDTH-1:0] data_in, data_out,
  input logic full, empty,
  input logic [$clog2(DEPTH)-1:0] wr_ptr, rd_ptr,   // DUT internals, reachable through bind
  input logic [$clog2(DEPTH):0]   count
);
  // All properties and assertions defined here
endmodule

// In tb_top.sv: bind to DUT without modifying RTL
bind sync_fifo fifo_assertions #(.DATA_WIDTH(DATA_WIDTH), .DEPTH(DEPTH)) sva_inst (.*);
```

---

## 6. Test Plan

### 6.1 Test Summary

| ID | Test Name | Pri | Type | Lens | Features | Implemented as | Status |
|----|-----------|-----|------|------|----------|---|---|
| T01 | `test_reset` | P0 | Directed | Reset | F01 | `fifo_test_reset` | Done, 5/5 seeds PASS |
| T02 | `test_single_write_read` | P0 | Directed | Data | F02, F03, F08 | (not separate) | Indirect: covered by `fifo_test_fill_drain` |
| T03 | `test_fill_to_full` | P0 | Directed | Boundary | F02, F04 | `fifo_test_fill_drain` (fill phase) | Done, 5/5 PASS |
| T04 | `test_drain_to_empty` | P0 | Directed | Boundary | F03, F05 | `fifo_test_fill_drain` (drain phase) | Done, 5/5 PASS |
| T05 | `test_simultaneous_rw` | P1 | Directed | Adversarial | F09 | (not separate) | Indirect: covered by random only: `cx_wr_rd`, `C03`, A10 hit |
| T06 | `test_write_when_full` | P0 | Directed | Adversarial | F06 | `fifo_test_write_when_full` | Done, 5/5 PASS |
| T07 | `test_read_when_empty` | P0 | Directed | Adversarial | F07 | `fifo_test_read_when_empty` (v1.3) | Done (§9.1) |
| T08 | `test_fifo_ordering` | P0 | Directed | Data | F08 | (not separate) | Indirect: covered by fill_drain (32 values in order) |
| T09 | `test_random_stress` | P2 | Random | All | F12, all | `fifo_test_random` (2,000 items) | Done, 5/5 PASS |
| T10 | `test_alternating_rw` | P1 | Directed | Temporal | F10 | (not separate) | Indirect: wrap reached in fill_drain, random and T12 (≥ 4 wraps); all pointer bits toggle 0↔1 |
| T11 | `test_reset_midway` | P0 | Directed | Reset & Recovery | F14 | `fifo_test_reset_midway` (v1.3) | Done (§9.1) |
| T12 | `test_rarebin_reach` | P0 | Directed | Rare-bin reachability | §4.5 | `fifo_test_rarebin_reach` (v1.3) | Done: all 13 rare bins reached (§9.1) |

Done: implemented and passing. Indirect: no separate test, covered by another test (evidence given). Missing: not covered.

### 6.2 Detailed Test Specifications

---

#### T01 — `test_reset`

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Reset & Recovery |
| **Features** | F01 |
| **Prerequisite** | None (first test to run) |
| **Stimulus** | 1. Assert `rst_n = 0` for 5 clock cycles. 2. Release `rst_n = 1`. 3. Hold `wr_en=0`, `rd_en=0` throughout. |
| **Expected Behavior** | After `rst_n` rises: `empty=1`, `full=0`, `data_out=0`. Internal: `wr_ptr=0`, `rd_ptr=0`, `count=0`. |
| **Pass Criteria** | All output signals match expected on the first cycle after reset de-assertion. |
| **UVM Implementation** | Sequence sends 5 items with `rst_n=0`, then releases. Driver handles reset via `vif.rst_n <= 0`. |
| **Coverage Bins Hit** | `cp_empty{1}`, `cp_full{0}`, `cp_occupancy{empty_}` |

---

#### T02 — `test_single_write_read`

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Data Integrity |
| **Features** | F02, F03, F08 |
| **Prerequisite** | T01 (reset) |
| **Stimulus** | 1. Reset. 2. Write 1 word (`data_in=0xAB, wr_en=1, rd_en=0`). 3. Wait 1 cycle. 4. Read 1 word (`wr_en=0, rd_en=1`). 5. Wait 1 cycle (registered output). |
| **Expected Behavior** | `data_out = 0xAB` one cycle after `rd_en`. `empty` goes `1→0` on write, back to `1` after read. |
| **Pass Criteria** | Scoreboard: `data_out === 0xAB`. Flags: `empty=1` before write, `empty=0` after write, `empty=1` after read. |
| **UVM Implementation** | Directed sequence with inline constraints: `item.randomize() with { wr_en==1; rd_en==0; data_in==8'hAB; };` then `item.randomize() with { wr_en==0; rd_en==1; };` |
| **Coverage Bins Hit** | `cp_wr{1}`, `cp_rd{1}`, `cp_data_in{high}`, `cp_empty{0,1}`, `cp_occupancy{empty_, low_}` |

---

#### T03 — `test_fill_to_full`

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Boundary |
| **Features** | F02, F04 |
| **Prerequisite** | T01 |
| **Stimulus** | 1. Reset. 2. Write 32 words sequentially (`data_in = 0,1,2,...,31`), `rd_en=0` throughout. |
| **Expected Behavior** | After 32nd write: `full=1`, `empty=0`, `count=32`. `full` was `0` for writes 1-31. |
| **Pass Criteria** | `full === 1` after DEPTH writes. `empty === 0` throughout. No assertion violations. |
| **UVM Implementation** | Sequence with `repeat(32)` loop, inline constraint: `{ wr_en==1; rd_en==0; }`. Use incrementing `data_in` for later ordering checks. |
| **Coverage Bins Hit** | `cp_full{0,1}`, `cp_full_trans{0=>1}`, `cp_occupancy{all bins from empty_ to full_}` |

---

#### T04 — `test_drain_to_empty`

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Boundary |
| **Features** | F03, F05 |
| **Prerequisite** | T03 (FIFO must be full) |
| **Stimulus** | 1. Start from full FIFO (run T03 first). 2. Read 32 words, `wr_en=0` throughout. |
| **Expected Behavior** | After 32nd read: `empty=1`, `full=0`, `count=0`. Data read back: `0,1,2,...,31` (FIFO ordering from T03). |
| **Pass Criteria** | `empty === 1` after DEPTH reads. Scoreboard: all 32 data values match in order. |
| **UVM Implementation** | Chain sequence: `fifo_seq_fill` followed by `fifo_seq_drain`. Or single sequence with two phases. |
| **Coverage Bins Hit** | `cp_empty{0,1}`, `cp_empty_trans{0=>1}`, `cp_full_trans{1=>0}`, `cp_occupancy{full_ down to empty_}` |

---

#### T05 — `test_simultaneous_rw`

| Field | Detail |
|-------|--------|
| **Priority** | P1 |
| **Type** | Directed |
| **Lens** | Adversarial |
| **Features** | F09 |
| **Prerequisite** | T01 |
| **Stimulus** | 1. Reset. 2. Write 16 words to half-fill. 3. Drive `wr_en=1, rd_en=1` for 10 consecutive cycles with new data. |
| **Expected Behavior** | Count stays at 16 during simultaneous R/W (per RTL counter case: `2'b11 → count unchanged`). Data integrity preserved: reads return previously written data in order, new writes stored correctly. |
| **Pass Criteria** | Scoreboard: 0 mismatches. Count stable at 16 during simultaneous R/W phase. |
| **UVM Implementation** | Sequence phase 1: fill with `{ wr_en==1; rd_en==0; }` ×16. Phase 2: `{ wr_en==1; rd_en==1; }` ×10. |
| **Coverage Bins Hit** | `cx_wr_rd{(1,1)}`, `cp_occupancy{mid_}` |

---

#### T06 — `test_write_when_full`

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Adversarial + Boundary |
| **Features** | F06 |
| **Prerequisite** | T01 |
| **Stimulus** | 1. Reset. 2. Fill FIFO completely (32 writes: values `0x00..0x1F`). 3. Attempt 3 more writes (`data_in = 0xFF`), `rd_en=0`. 4. Read all 32 entries back. |
| **Expected Behavior** | Extra writes silently ignored. `full` stays 1. On readback: values are `0x00..0x1F` — **no `0xFF` anywhere**. `wr_ptr` does not advance past write 32. |
| **Pass Criteria** | Scoreboard: all 32 reads match original data. `0xFF` does **not** appear in any read. |
| **UVM Implementation** | Sequence: fill phase (32 items), overflow phase (3 items with `data_in=0xFF`), drain phase (32 reads). |
| **Coverage Bins Hit** | `cx_wr_full{(1,1)}` — the key bin |

---

#### T07 — `test_read_when_empty`

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Adversarial + Boundary |
| **Features** | F07 |
| **Prerequisite** | T01 |
| **Stimulus** | 1. Reset. 2. Attempt 3 reads (`rd_en=1, wr_en=0`) from empty FIFO. 3. Check `data_out`, `empty`, `rd_ptr`. |
| **Expected Behavior** | `data_out` stays at 0 (reset value). `empty` stays 1. `rd_ptr` does not advance. |
| **Pass Criteria** | `empty === 1` throughout. `data_out === 0` (unchanged from reset). No assertion violations. |
| **UVM Implementation** | Sequence: 3 items with `{ wr_en==0; rd_en==1; }`. Monitor verifies no change. |
| **Coverage Bins Hit** | `cx_rd_empty{(1,1)}` — the key bin |

---

#### T08 — `test_fifo_ordering`

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Data Integrity |
| **Features** | F08 |
| **Prerequisite** | T01 |
| **Stimulus** | 1. Reset. 2. Write 4 known values: `0xAA, 0xBB, 0xCC, 0xDD`. 3. Read 4 values. |
| **Expected Behavior** | Read order: `0xAA, 0xBB, 0xCC, 0xDD` — **exact FIFO order**. |
| **Pass Criteria** | Scoreboard: all 4 reads match expected in sequence. Any out-of-order → **FAIL**. |
| **UVM Implementation** | Directed sequence with hardcoded `data_in` values. Scoreboard reference queue enforces ordering. |
| **Coverage Bins Hit** | `cp_data_in{high}`, `cp_occupancy{low_}` |

---

#### T09 — `test_random_stress`

| Field | Detail |
|-------|--------|
| **Priority** | P2 |
| **Type** | Constrained-Random |
| **Lens** | All (safety net) |
| **Features** | F12, all |
| **Prerequisite** | T01 |
| **Stimulus** | 1. Reset. 2. Run 2000 randomized transactions with default constraints: `wr_en dist {1:=60, 0:=40}`, `rd_en dist {1:=40, 0:=60}`. This biases toward filling. |
| **Expected Behavior** | Zero scoreboard mismatches. All assertions pass. Coverage targets hit. |
| **Pass Criteria** | `fail_count == 0`. Coverage > 95%. No `UVM_ERROR` or `UVM_FATAL`. |
| **UVM Implementation** | Default `fifo_sequence` with `num_transactions=2000`. Constraints in `fifo_seq_item`. Run: `vsim +UVM_TESTNAME=fifo_test_random`. |
| **Coverage Bins Hit** | Most or all bins — this is the primary coverage driver |

---

#### T10 — `test_alternating_rw`

| Field | Detail |
|-------|--------|
| **Priority** | P1 |
| **Type** | Directed |
| **Lens** | Temporal / Sequence |
| **Features** | F10 |
| **Prerequisite** | T01 |
| **Stimulus** | 1. Reset. 2. Repeat 96 times (DEPTH × 3): write 1 word (incrementing data), then read 1 word. |
| **Expected Behavior** | Every read returns the value just written. Pointers wrap from 31→0 three times without error. |
| **Pass Criteria** | Scoreboard: 96 reads, 0 mismatches. No assertion violations (especially A06 — pointer bounds). |
| **UVM Implementation** | Sequence with `repeat(96)` loop, alternating `{ wr_en==1; rd_en==0; }` then `{ wr_en==0; rd_en==1; }`. |
| **Coverage Bins Hit** | `cp_occupancy{empty_, low_}` (oscillates between 0 and 1), pointer wrap coverage |

---

#### T11 — `test_reset_midway` (v1.3, O7)

| Field | Detail |
|-------|--------|
| **Priority** | P0 |
| **Type** | Directed |
| **Lens** | Reset & Recovery |
| **Features** | F14 |
| **Stimulus** | Write 10 (0x10…0x19), read 3, one simultaneous R/W, reset for 2 cycles, idle 1, write 3 (0xC0…0xC2), read 4 (the last on an empty FIFO). |
| **Expected Behavior** | After the reset the FIFO is empty; the reads return 0xC0, 0xC1, 0xC2 only; the final read is ignored. |
| **Pass Criteria** | Scoreboard 0 mismatches (model cleared on reset); no SVA failure. |

#### T12 — `test_rarebin_reach` (v1.3, §4.5)

| Field | Detail |
|-------|--------|
| **Priority** | P0 (G0 prerequisite) |
| **Type** | Directed |
| **Lens** | Rare-bin reachability |
| **Stimulus** | One sequence of about 245 cycles that walks through RB-01…RB-13 in order (comments in `fifo_rarebin_reach_sequence` track the occupancy). |
| **Pass Criteria** | All 13 rare bins hit (the test's `report_phase` fails otherwise); scoreboard 0 mismatches. |

### 6.3 Feature-to-Test Traceability Matrix (as planned)

> This is the matrix written before implementation. The as-executed matrix, with evidence, is in [Section 9.2](#92-feature-status).

> *Every feature must have ≥1 test. Every test must map to ≥1 feature.*

| | T01 | T02 | T03 | T04 | T05 | T06 | T07 | T08 | T09 | T10 |
|------|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| F01 | x | | | | | | | | | |
| F02 | | x | x | | | | | | x | |
| F03 | | x | | x | | | | | x | |
| F04 | | | x | | | | | | | |
| F05 | | | | x | | | | | | |
| F06 | | | | | | x | | | | |
| F07 | | | | | | | x | | | |
| F08 | | x | | | | | | x | | |
| F09 | | | | | x | | | | | |
| F10 | | | | | | | | | | x |
| F11 | | | | | | | | | | |
| F12 | | | | | | | | | x | |

> [!NOTE]
> **F11** (full/empty mutex) has no dedicated test — it's verified **continuously** by assertion A07 during every test. This is fine; not every feature needs a directed test if an assertion guards it 100% of the time.

---

## 7. Milestones & Schedule

| # | Milestone | Exit Criteria | Status |
|---|-----------|---------------|--------|
| M1 | RTL done | `sync_fifo.sv` compiles, smoke-tested | Done |
| M2 | Interface done | `fifo_if.sv` compiles, no warnings | Done |
| M3 | UVM skeleton runs | item + driver + monitor + `tb_top.sv` compile; reset test prints `UVM_INFO` | Done |
| M4 | Scoreboard integrated | Random test runs end-to-end; scoreboard reports pass/fail | Done |
| M5 | All directed tests pass | T01–T08, T10 all PASS | Done for the implemented tests (T01, T03, T04, T06, T07, T11, T12); T02, T05, T08, T10 covered indirectly (§6.1) |
| M6 | Coverage targets met | Functional >95%, code >90% | Done (§9.1) |
| M7 | Assertions clean | All SVA properties active, zero violations in passing tests | Done: 14/14 active, 0 failures (§9.1) |
| M8 | Sign-off | README written, Makefile works, can explain every line | Partial: Makefile/regression done; README and open items pending |

---

## 8. Risks & Mitigations

| # | Risk | Impact | Likelihood | Mitigation | Outcome |
|---|------|--------|------------|------------|---|
| R1 | `data_out` timing mismatch: monitor samples same cycle as `rd_en`, but output is registered (1-cycle delay) | Scoreboard false failures on every read | High (very common) | Let the scoreboard account for the latency | Handled: scoreboard sets `expect_read` and checks `data_out` on the next item |
| R2 | Pointer wrap only works for power-of-2 DEPTH | Tests pass at DEPTH=32 but design breaks at DEPTH=20 | Medium | Add parameterized test with non-power-of-2 DEPTH | Decided (O6): the FIFO spec of the study fixes DEPTH = 32 (`docs/01` §4.1); other depths are out of scope. Design decision D8 documents the power-of-2 limitation |
| R3 | UVM `config_db` / virtual interface wiring errors | Simulation crashes before any test runs | High (first time) | Bring up `tb_top` → `fifo_if` → DUT first, then add classes | Resolved |
| R4 | Random constraints don't hit corner cases (full, empty) | Low coverage on `cx_wr_full`, `cx_rd_empty` | Medium | Directed tests T06, T07 | Occurred in v1.1 (C05 = 0 hits with seed 1); resolved by T07 (v1.3) |
| R5 | Simultaneous R/W scoreboard logic mismatches RTL | Wrong order for same-cycle R+W | Medium | Process write before read in scoreboard | Handled: reads and writes are accepted from the model's own occupancy; the read pops before the write pushes. Confirmed by `BUG_COUNT_RW` detection |

---

## 9. Execution Status and Results

Regression run on 2026-11-05 with Questa 2021.2 (v1.1, 4 tests). Re-run on 2026-11-25 with the v1.2 scoreboard (identical summary). **Re-run on 2026-12-03 for v1.3** (Questa 2021.2_1, Linux, 7 tests). Evidence files are in [`results/`](results/). The report in [`report/`](report/) still describes v1.1.

### 9.1 Regression (v1.3, 2026-12-03)

| Test | Plan ID | Seeds | PASS | Reads checked (seed 1) | Cycles per seed |
|---|---|---:|---:|---:|---:|
| `fifo_test_reset` | T01 | 5 | 5 | 0 | 15 |
| `fifo_test_fill_drain` | T03, T04 | 5 | 5 | 32 | 74 |
| `fifo_test_write_when_full` | T06 | 5 | 5 | 32 | 77 |
| `fifo_test_read_when_empty` | T07 | 5 | 5 | 1 | 19 |
| `fifo_test_reset_midway` | T11 | 5 | 5 | 6 | 36 |
| `fifo_test_rarebin_reach` | T12 | 5 | 5 | 141 | 255 |
| `fifo_test_random` | T09 | 5 | 5 | 853 | 2,010 |
| **Total** | | **35** | **35** | 5,296 reads over all runs; **0 data, 0 flag, 0 hold mismatches**; 0 SVA failures | 2,486 |

A run passes only if `UVM_ERROR = 0` (scoreboard and SVA), `UVM_FATAL = 0`, there is no simulator `** Error`, and the scoreboard prints PASS. T12 also requires all 13 rare bins to be hit: it hit them in every seed.

Coverage merged over 35 runs, with the `default:` exclusion of O5:

| Metric | Bins | Covered |
|---|---:|---:|
| Covergroup bins (`fifo_cg`, incl. occupancy and transitions) | 38 | **100 %** |
| Assertions | 14 | 100 % (all attempted, 0 failures) |
| Directives (C01–C05, RB01–RB13) | 18 | **100 %** |
| Statements | 17 | 100 % |
| Branches | 12 | 100 % |
| Conditions / expressions | 4 / 2 | 100 % |
| Toggles | 76 | 100 % (`rst_n` 1→0 now toggles) |
| **Total** | | **100 %** |

Details: [`results/regression_summary.txt`](results/regression_summary.txt).

### 9.2 Feature Status

| ID | Feature | Evidence (as executed) | Status |
|---|---|---|---|
| F01 | Reset behavior | T01, T11; A01 | Done |
| F02 | Single write | fill_drain, random, T12; scoreboard; A08 | Done |
| F03 | Single read | fill_drain, random, T12; scoreboard (1-cycle latency); A09 | Done |
| F04 | Full flag | fill_drain, write_when_full, T12; A02, A12; scoreboard 1.2; `cp_full`, `C01` | Done |
| F05 | Empty flag | fill_drain, T07, T12; A03, A11; scoreboard 1.2; `cp_empty`, `C02` | Done |
| F06 | Overflow protection | T06, T12 (RB-01, RB-03); A04; `cx_wr_full`, `C04` | Done |
| F07 | Underflow protection | **T07**, T12 (RB-02, RB-04); A05, A13; scoreboard 1.4; `cx_rd_empty`, `C05` | Done |
| F08 | FIFO ordering | fill_drain (0…31 in order); scoreboard queue model | Done |
| F09 | Simultaneous R/W | random, T12 (RB-12); `cx_wr_rd`, `C03`; A10 | Done |
| F10 | Pointer wrap-around | fill_drain, random, T12 (RB-07: ≥ 4 wraps); scoreboard | Done |
| F11 | Full/empty mutex | A07 in every run | Done |
| F12 | Stress robustness | 2,000-item random × 5 seeds, 0 mismatches | Done |
| F13 | Count arithmetic | A06, A08, A09, A10 in every run | Done |
| F14 | Reset during traffic | **T11**, T12 (RB-08, RB-09); scoreboard model cleared on reset | Done |
| F15 | Interface flag and output behaviour | A11–A14 in every run; scoreboard 1.2 and 1.4 | Done |

### 9.3 Bug Injection (environment validation, v1.3)

Five RTL bugs were compiled in one at a time (`+define+BUG_<NAME>`), each run with all 7 tests × 5 seeds. Full table: [`results/bug_report.txt`](results/bug_report.txt). Checks are tagged [BB] or [GB] (§5); `SCB_*` checks are scoreboard (BB).

| Bug | Detected by (failing seeds) | Checks that fired |
|---|---|---|
| `BUG_FULL_EARLY` | fill_drain, write_when_full, T12, random (5/5 each) | A02 [GB]; scoreboard data + flag |
| `BUG_WRITE_WHEN_FULL` | write_when_full, T12, random (5/5) | A04 [GB]; scoreboard data |
| `BUG_READ_WHEN_EMPTY` | **T07, T11, T12 (5/5 each)**; random 3/5 | A05 [GB], **A13 [BB]**; scoreboard data + hold |
| `BUG_COUNT_RW` | **T12 (5/5)**, random (5/5) | A10 [GB]; scoreboard data + flag (+ hold in random) |
| `BUG_DATA_BITFLIP` | fill_drain, write_when_full, T12, random (5/5) | scoreboard data only |

**5/5 detected.** Every bug is now caught by at least one **directed** test in every seed; in v1.1–v1.2, `BUG_READ_WHEN_EMPTY` and `BUG_COUNT_RW` depended on the random test. In the **black-box** setting every bug is still detected, by the scoreboard (and A13 for `BUG_READ_WHEN_EMPTY`); the GB assertions add earlier, more specific reports. First-error times of the four v1.1 tests are unchanged.

### 9.4 Open Items

| ID | Item | Found by | Action | Status |
|---|---|---|---|---|
| O1 | Scoreboard passed while data was lost (`BUG_FULL_EARLY` + fill_drain) | Bug injection | Flag check 1.2 (v1.2) | **Closed** 2026-12-03: 1.2 catches any occupancy divergence on every cycle; items left at the end of a test are reported, not failed, because a test may legitimately end non-empty (§3.7) |
| O2 | SVA failures used `$error`, not counted by UVM | Bug injection | `uvm_error` per event | **Closed** 2026-12-03 (§5 note) |
| O3 | No directed read-when-empty test | Bug injection, R4 | `fifo_test_read_when_empty` | **Closed** 2026-12-03: T07; bug caught 5/5 |
| O4 | Occupancy and transition coverage not implemented | Plan review | Implement | **Closed** 2026-12-03: §4.1–4.2, 100 % |
| O5 | Unreachable `default:` counted as a miss | Coverage review | Exclusion with a written reason | **Closed** 2026-12-03: excluded in `regress.sh` / `run_one.sh` |
| O6 | Only DEPTH = 32 simulated (R2) | Plan review | Second configuration or scope statement | **Decided** 2026-12-03: DEPTH = 32 is fixed by the study's spec; out of scope (R2, D8) |
| O7 | No reset during traffic | Toggle coverage | Mid-test reset test + scoreboard reset handling | **Closed**: scoreboard (2026-11-16/25), T11 (2026-12-03) |
| O8 | Scoreboard gated reads on the DUT's `empty` (ISSUE-010) | Study review | Own-occupancy gating | **Closed** 2026-11-25 (v1.2) |
| O9 | GB assertions not labelled; no BB assertions (ISSUE-011) | Study review | Label; add interface-only assertions | **Closed** 2026-12-03: BB/GB groups, A11–A14 (§5) |
