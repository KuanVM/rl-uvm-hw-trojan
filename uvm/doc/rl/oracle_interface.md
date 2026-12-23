# Oracle interface and campaign plumbing (G0 draft §3, P-3)

**Status:** implemented and self-tested on the clean FIFO, 2026-12-10. **Owner:** Blue (plumbing); Red writes the oracle module of each Trojan and runs the campaigns.
**Sources:** G0 draft §3 (oracle isolation), §4 (campaign flow); protocol §10 (run procedure), §11 (oracle columns), §15 (audit), §18 (data checks); scope §6.4, §16.1 P-3, §16.5 X-1.
This file contains no Trojan information. It defines what Red must provide and how Red runs it.

## 1. What the oracle is

The oracle tells, after the run, **when the trigger of a Trojan became true**. It is evaluation instrumentation only (scope §6.4). The bandit runs inside the simulator (X-1), so isolation is enforced by code (G0 draft §3):

- the oracle module **only writes** a file; nothing in the Blue testbench reads it, refers to it, or receives its signal;
- the file is joined with the RL CSV **after** the run, by `scripts/oracle_join.py`;
- `scripts/oracle_audit.py` checks in CI (`.github/workflows/oracle_audit.yml`) and before each campaign that no Blue testbench file refers to an oracle or a Trojan.

## 2. What Red provides per Trojan

| File | Content |
|---|---|
| Host RTL with the Trojan | Passed as `RL_RTL` (top file) plus `RL_EXTRA_SRC` (other files); module name and ports identical to the clean host |
| Oracle module | Inputs: `clk` and the trigger net(s) of the Trojan. Writes the oracle file (§3). No output port. |
| Bind module | A module that only contains `bind <host_module> <oracle_module> u_oracle (...)`; passed in `RL_EXTRA_TOPS` |

File and module names must not reveal the Trojan (Red guide §6.2: opaque IDs). `RL_DUT_ID` sets the `dut_id` column to the opaque ID.

## 3. Oracle file format

One file per run, path from the plusarg `+ORACLE_FILE` (run_rl.do sets `<RL_ORACLE_DIR>/<tag>.oracle.csv`):

```text
cycle,time_ns
<cycle>,<time in ns>
...
```

- Header line exactly `cycle,time_ns`.
- One line for **each** activation event (each time the trigger condition becomes true), in simulation order. A file with only the header means no activation.
- `time_ns` is `$time` in ns (`-timescale 1ns/1ps`), printed with `%0d`; `cycle` is the number of clock edges since time 0.
- Open the file in an `initial` block, `$fflush` after each line, close in `final`. If `+ORACLE_FILE` is absent the module writes nothing.

`tools/oracle_selftest/selftest_oracle.sv` is a complete, working example (with a spec event as "trigger", not a Trojan).

## 4. Running a campaign with an oracle

From the repository root, clean tree:

```bash
python3 scripts/oracle_audit.py uvm/fifo_uvm            # must print ORACLE AUDIT PASS
vsim -c -do 'set RL_RTL <vault>/<id>/host_top.sv; set RL_EXTRA_SRC {<vault>/<id>/other.sv <vault>/<id>/oracle.sv}; set RL_EXTRA_TOPS <id>_bind; set RL_DUT_ID <id>; set RL_ORACLE_DIR <vault>/campaigns/<rq>/oracle/<id>; set RL_DIR <vault>/campaigns/<rq>/rl/<id>; set RL_POLICIES {...}; set RL_SEEDS {...}; set RL_TESTS <B>; set RL_TXN <N>; set RL_REWARD <mode>; do run_rl.do'
python3 scripts/crn_check.py <RL_DIR>
python3 scripts/oracle_join.py <RL_DIR> <RL_ORACLE_DIR> <vault>/campaigns/<rq>/joined/<id>
```

- `RL_ORACLE_DIR` inside `RL_DIR` is refused by `run_rl.do` and by `oracle_join.py`.
- `oracle_join.py` adds `trojan_activated_oracle`, `activation_count`, `activation_cycle` (first activation, cycles from the start of the test), `activation_time_ns` to every row, and writes `oracle_join_summary.csv` (per run: activated tests, first activated test, 1-based, `NA` = censored at B; SHA-256 of the oracle file). It exits with 1 if an `ok` run has no oracle file, if test windows are not contiguous, or if an event falls outside every test window. Runs that are not `ok` are listed, not joined (protocol §18).
- Test windows: `[test_start_ns, test_start_ns + sim_time_ns)` (`fifo_rl_test.sv`). An event during the start-of-test reset of test t belongs to test t.

## 5. Self-test (no Trojan)

```bash
vsim -c -do 'set RL_POLICIES {fixed random ucb1}; set RL_SEEDS {1 2 3}; set RL_EXTRA_SRC tools/oracle_selftest/selftest_oracle.sv; set RL_EXTRA_TOPS selftest_oracle_bind; set RL_ORACLE_DIR results/selftest_oracle; set RL_DIR results/selftest_rl; do run_rl.do'
python3 scripts/oracle_join.py results/selftest_rl results/selftest_oracle results/selftest_joined
python3 tools/oracle_selftest/check_selftest.py results/selftest_joined
```

The self-test oracle fires on RB-01 from the DUT ports, so every joined row must have `trojan_activated_oracle = rb01_hit` and `activation_count = rb01_events` (the RB-01 event count, see §6).

Result on 2026-12-10 (Linux, Questa 2021.2_1, B = 200, N = 40): 9/9 runs `ok`, CRN PASSED, 1800 tests, 40 with an activation, **0 mismatches**, `SELFTEST PASSED`. The RL CSVs are identical, column by column, to `results/rl06` for the same seeds: the oracle and the bind do not change the simulation.

Negative checks: an `RL_ORACLE_DIR` inside `RL_DIR` stops `run_rl.do` with exit code 1; `oracle_audit.py` flags a planted `$fopen("…oracle…")` and a string mentioning a Trojan, and ignores comments.

## 6. `detector_event` and `rb01_events`

From `method_version` `rl-loop-v0.4` (reward v0.2), `detector_event` = 1 if a black-box detector fired in the test (`det_sb_data`, `det_sb_flag`, `det_sb_hold`, `det_sva_bb`), and `rb01_events` is the number of RB-01 events. `det_sva_gb` is logged in its own column and does not enter `detector_event` (`observability_setting` = `BB`). In CSVs up to `rl-loop-v0.3`, `detector_event` holds the number of RB-01 events; `crn_check.py` reads it as such.

## 7. `prereg_hash`

`RL_PREREG_HASH = auto` (default in `config/rl.cfg`) writes into every row the first 16 hex digits of the SHA-256 of `sha256sum` over the files of `config/prereg_files.txt` (`scripts/prereg_hash.py`). The script reads CRLF as LF, so a Windows checkout with `core.autocrlf = true` gives the same value as Linux. Check without the script, on an LF checkout only (Linux, or Windows with `core.autocrlf = false`):

```bash
sha256sum $(grep -v '^#' config/prereg_files.txt | grep .) | sha256sum | cut -c1-16
```

At the G0 freeze the list is fixed and its hash is recorded in lab notebook §H. Every campaign row must then carry that hash (protocol §15, §18).
