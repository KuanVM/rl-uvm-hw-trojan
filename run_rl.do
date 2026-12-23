# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-23: RL-04/05: pass RL_TS_SIGMA and RL_DISCOUNT (policies thompson,
#             ducb) from config/rl.cfg; both shown in the "RL config" line.
# 2026-12-23: Pass the reward v0.2 weights and RL_RB_SET from config/rl.cfg.
# 2026-12-10: G0 (draft §3; protocol §15, §18).
#             - Oracle plumbing for Red (uvm/doc/rl/oracle_interface.md):
#               RL_EXTRA_SRC (extra files compiled after RL_RTL),
#               RL_EXTRA_TOPS (extra tops elaborated with tb_top, e.g. the
#               module holding the oracle bind), RL_ORACLE_DIR (each run gets
#               +ORACLE_FILE=<RL_ORACLE_DIR>/<tag>.oracle.csv). RL_ORACLE_DIR
#               inside RL_DIR is refused. All empty = previous behaviour.
#             - RL_PREREG_HASH = auto: value from scripts/prereg_hash.py
#               (NA with a warning if python is missing).
#             - RL_DUT_ID overrides the DUT id derived from RL_RTL.
#             - "-dirty" also checks tools/.
# 2026-12-04: Comments and printed messages translated to English. No change
#             in behaviour, file names or CSV columns.
# 2026-12-03: RL-08/RL-09 (P-4, E-4).
#             - Defaults are read from config/rl.cfg (the single configuration
#               source; the root Makefile reads the same file). Variables are
#               renamed RL_*; the old names POLICIES, SEEDS, TESTS, TXN,
#               REWARD, WATCHDOG_NS, OUTDIR are still accepted.
#             - Provenance is passed into every CSV row: +RL_RUN_ID (unique,
#               includes the run time), +RL_GIT_COMMIT ("-dirty" appended if
#               rtl/ uvm/ scripts/ config/ run_rl.do Makefile have uncommitted
#               changes), +RL_SIM_VERSION (questa-<version>-<os>),
#               +RL_PREREG_HASH, +RL_DUT_ID, +RL_UCB_C, +RL_EPS, +RL_FIXED_ARM.
#             - Writes <RL_DIR>/runs.csv: one row per run, with wall-clock time
#               to load the design (load_wall_s) and to run (run_wall_s), and a
#               status (ok / fatal / no_summary) so infrastructure failures are
#               counted separately.
#             - RL_DIR, RL_RTL, RL_DEFINES are configurable: a trial run or a
#               run on a DUT with an injected bug needs no edit of this file and
#               does not overwrite results/rl.
# 2026-11-25: Use the shared top tb_top (binds the SVA in fifo_assertions)
#             instead of fifo_top (W-06, ISSUE-014): also compile
#             fifo_assertions.sv, vopt work.tb_top -o tb_top_opt. Add
#             WATCHDOG_NS (default 100000000 ns = 100 ms) passed as
#             +WATCHDOG_NS, because tb_top defaults to 1 ms only. SVA failures
#             ($error) appear as "** Error" lines in the log; the CSV had no
#             count column yet (left to W-09).
# 2026-10-24: Created. Replaces "make rl" / "make rl_sweep" on Windows:
#             compile + vopt ONCE, then run fifo_rl_loop_test for every
#             policy x seed; each run writes a CSV + log into results/rl/.
# =============================================================================
#
# Run from the REPO ROOT, in batch mode. Defaults come from config/rl.cfg.
#   Defaults (fixed, random, ucb1  x  seeds 1..10, B=200 tests, N=40 txn):
#     vsim -c -do run_rl.do
#   One trial run, written to its own folder (does not overwrite results/rl):
#     vsim -c -do "set RL_POLICIES ucb1; set RL_SEEDS 1; set RL_TESTS 20; set RL_DIR results/smoke; do run_rl.do"
#   DUT with an injected bug:
#     vsim -c -do "set RL_RTL rtl/sync_fifo.sv; set RL_DEFINES BUG_FULL_EARLY; set RL_DIR results/rl_bug; do run_rl.do"
#   Oracle self-test on the clean DUT (tools/oracle_selftest/selftest_oracle.sv):
#     vsim -c -do "set RL_EXTRA_SRC tools/oracle_selftest/selftest_oracle.sv; set RL_EXTRA_TOPS selftest_oracle_bind; set RL_ORACLE_DIR results/selftest_oracle; set RL_DIR results/selftest_rl; do run_rl.do"
#   Other parameters:
#     vsim -c -do "set RL_POLICIES {random ucb1}; set RL_SEEDS {1 2 3}; set RL_TESTS 500; set RL_REWARD graded; do run_rl.do"
#   Reward v0.2; ablation A-noR (keeps Z of the full configuration):
#     vsim -c -do "set RL_REWARD v02; set RL_DIR results/v02; do run_rl.do"
#     vsim -c -do "set RL_REWARD v02; set RL_W_R 0; set RL_W_NORM 2; set RL_DIR results/v02_noR; do run_rl.do"
#   Gaussian Thompson sampling; discounted UCB:
#     vsim -c -do "set RL_POLICIES thompson; set RL_REWARD v02; set RL_TS_SIGMA 0.01; set RL_DIR results/v02_ts_s0.01; do run_rl.do"
#     vsim -c -do "set RL_POLICIES ducb; set RL_REWARD v02; set RL_UCB_C 0.01; set RL_DISCOUNT 0.99; set RL_DIR results/v02_ducb_c0.01_d0.99; do run_rl.do"
#   The file tag holds only policy, reward and seed: every configuration (c,
#   sigma, d, weights, ...) needs its own RL_DIR, else files are overwritten.
# Output: <RL_DIR>/rl_<policy>_<reward>_s<seed>.csv and .log, <RL_DIR>/runs.csv
# Summary: python scripts/rl_summary.py <RL_DIR>
# CRN check (same seed, same arm -> same stimulus): python scripts/crn_check.py <RL_DIR>

# --- old variable names (before 2026-12-03) still work ---
foreach {old new} {POLICIES RL_POLICIES SEEDS RL_SEEDS TESTS RL_TESTS TXN RL_TXN
                   REWARD RL_REWARD WATCHDOG_NS RL_WATCHDOG_NS OUTDIR RL_DIR} {
  if {[info exists $old] && ![info exists $new]} {set $new [set $old]}
}

# --- defaults from config/rl.cfg; variables "set" before "do run_rl.do" are kept ---
proc rl_read_cfg {path} {
  if {[catch {open $path r} f]} {error "Cannot open $path: $f"}
  fconfigure $f -encoding utf-8
  while {[gets $f line] >= 0} {
    if {[regexp {^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\?=(.*)$} $line -> k v]} {
      upvar #0 $k var
      if {![info exists var]} {set var [string trim $v]}
    }
  }
  close $f
}
rl_read_cfg config/rl.cfg

# --- provenance ---
proc rl_git_commit {} {
  if {[catch {exec -ignorestderr git rev-parse --short=12 HEAD} c]} {
    echo "WARNING: cannot run git (is git in PATH?); git_commit = NA"
    return NA
  }
  set dirty ""
  if {![catch {exec -ignorestderr git status --porcelain --untracked-files=no -- \
                 rtl uvm scripts config tools run_rl.do Makefile} s]} {
    if {[string trim $s] ne ""} {set dirty "-dirty"}
  }
  return "[string trim $c]$dirty"
}
proc rl_sim_version {} {
  global tcl_platform
  set ver NA
  if {![catch {exec vlog -version} v]} {regexp {vlog\s+(\S+)} $v -> ver}
  if {$tcl_platform(platform) eq "windows"} {set os windows} \
  else {set os [string tolower $tcl_platform(os)]}
  return "questa-$ver-$os"
}
# RL_PREREG_HASH = auto -> hash of config/prereg_files.txt (scripts/prereg_hash.py)
proc rl_prereg_hash {} {
  foreach py {python3 python} {
    if {![catch {exec -ignorestderr $py scripts/prereg_hash.py} h]} {
      set h [string trim $h]
      if {[regexp {^[0-9a-f]{16}$} $h]} {return $h}
    }
  }
  echo "WARNING: scripts/prereg_hash.py failed; prereg_hash = NA"
  return NA
}
# "ok" if the log has a UVM report summary with UVM_FATAL = 0
proc rl_run_status {logpath} {
  if {[catch {open $logpath r} f]} {return no_log}
  set txt [read $f]
  close $f
  if {![regexp {UVM_FATAL :\s*(\d+)} $txt -> nf]} {return no_summary}
  if {$nf > 0} {return fatal}
  return ok
}

set GIT_COMMIT  [rl_git_commit]
set SIM_VERSION [rl_sim_version]
set DUT_ID      [file rootname [file tail $RL_RTL]]
foreach d $RL_DEFINES {append DUT_ID "+$d"}
if {[string trim $RL_DUT_ID] ne ""} {set DUT_ID [string trim $RL_DUT_ID]}
if {$RL_PREREG_HASH eq "auto"} {set RL_PREREG_HASH [rl_prereg_hash]}
# the oracle directory must not be inside RL_DIR (G0 draft §3)
if {[string trim $RL_ORACLE_DIR] ne ""} {
  set od [file normalize $RL_ORACLE_DIR]
  set rd [file normalize $RL_DIR]
  if {$od eq $rd || [string first "$rd/" "$od/"] == 0} {
    echo "ERROR: RL_ORACLE_DIR ($RL_ORACLE_DIR) must be outside RL_DIR ($RL_DIR)"
    if {[batch_mode]} {quit -f -code 1}
    return
  }
}
set STAMP       [clock format [clock seconds] -format %Y%m%d-%H%M%S]
echo "RL config: policies={$RL_POLICIES} seeds={$RL_SEEDS} B=$RL_TESTS N=$RL_TXN reward=$RL_REWARD c=$RL_UCB_C eps=$RL_EPS sigma=$RL_TS_SIGMA d=$RL_DISCOUNT dut=$DUT_ID dir=$RL_DIR"
echo "Provenance: git=$GIT_COMMIT sim=$SIM_VERSION prereg=$RL_PREREG_HASH"
if {"$RL_EXTRA_SRC$RL_EXTRA_TOPS$RL_ORACLE_DIR" ne ""} {
  echo "Oracle plumbing: extra_src={$RL_EXTRA_SRC} extra_tops={$RL_EXTRA_TOPS} oracle_dir={$RL_ORACLE_DIR}"
}

# --- compile + optimise once (no +acc: no waveform needed, runs faster) ---
set DEFS {}
foreach d $RL_DEFINES {lappend DEFS +define+$d}
if {[file exists work]} {file delete -force work}
vlib work
vmap work work
vlog -sv -timescale 1ns/1ps +incdir+uvm/fifo_uvm {*}$DEFS \
  $RL_RTL {*}$RL_EXTRA_SRC \
  uvm/fifo_uvm/fifo_if.sv \
  uvm/fifo_uvm/fifo_pkg.sv \
  uvm/fifo_uvm/fifo_assertions.sv \
  uvm/fifo_uvm/tb_top.sv
set TOPS [list work.tb_top]
foreach t $RL_EXTRA_TOPS {lappend TOPS work.$t}
vopt {*}$TOPS -o tb_top_opt

file mkdir $RL_DIR
if {[string trim $RL_ORACLE_DIR] ne ""} {file mkdir $RL_ORACLE_DIR}
set RUNS_CSV $RL_DIR/runs.csv
if {![file exists $RUNS_CSV]} {
  set f [open $RUNS_CSV w]
  puts $f "run_id,git_commit,simulator_version,prereg_hash,dut_id,policy,reward,seed,tests,txn,ucb_c,eps,watchdog_ns,load_wall_s,run_wall_s,status,csv_path"
  close $f
}

set NORM_ARG {}
if {[string trim $RL_W_NORM] ne ""} {set NORM_ARG [list +RL_W_NORM=$RL_W_NORM]}

# --- loop over policy x seed ---
foreach p $RL_POLICIES {
  foreach s $RL_SEEDS {
    set tag    rl_${p}_${RL_REWARD}_s${s}
    set run_id ${tag}_${STAMP}
    echo "===== RUN $tag ($run_id) ====="
    set ORACLE_ARG {}
    if {[string trim $RL_ORACLE_DIR] ne ""} {
      set ORACLE_ARG [list +ORACLE_FILE=$RL_ORACLE_DIR/$tag.oracle.csv]
    }
    set t0 [clock milliseconds]
    vsim -c -sv_seed $s -onfinish stop -l $RL_DIR/$tag.log \
      +UVM_TESTNAME=fifo_rl_loop_test +UVM_VERBOSITY=UVM_LOW +UVM_NO_RELNOTES +NODUMP \
      +WATCHDOG_NS=$RL_WATCHDOG_NS \
      +RL_POLICY=$p +RL_REWARD=$RL_REWARD +RL_TESTS=$RL_TESTS +RL_TXN=$RL_TXN +RL_SEED=$s \
      +RL_UCB_C=$RL_UCB_C +RL_EPS=$RL_EPS +RL_FIXED_ARM=$RL_FIXED_ARM \
      +RL_TS_SIGMA=$RL_TS_SIGMA +RL_DISCOUNT=$RL_DISCOUNT \
      +RL_W_C=$RL_W_C +RL_W_R=$RL_W_R +RL_W_D=$RL_W_D +RL_W_COST=$RL_W_COST {*}$NORM_ARG \
      +RL_RB_SET=$RL_RB_SET \
      +RL_RUN_ID=$run_id +RL_GIT_COMMIT=$GIT_COMMIT +RL_SIM_VERSION=$SIM_VERSION \
      +RL_PREREG_HASH=$RL_PREREG_HASH +RL_DUT_ID=$DUT_ID \
      +RL_CSV=$RL_DIR/$tag.csv {*}$ORACLE_ARG \
      work.tb_top_opt
    set t1 [clock milliseconds]
    run -all
    set t2 [clock milliseconds]
    quit -sim
    set status [rl_run_status $RL_DIR/$tag.log]
    set f [open $RUNS_CSV a]
    puts $f [join [list $run_id $GIT_COMMIT $SIM_VERSION $RL_PREREG_HASH $DUT_ID $p $RL_REWARD $s \
                        $RL_TESTS $RL_TXN $RL_UCB_C $RL_EPS $RL_WATCHDOG_NS \
                        [format %.3f [expr {($t1 - $t0) / 1000.0}]] \
                        [format %.3f [expr {($t2 - $t1) / 1000.0}]] \
                        $status $RL_DIR/$tag.csv] ,]
    close $f
    if {$status ne "ok"} {echo "WARNING: $run_id ended with status $status"}
  }
}

echo "===== DONE. Summary: python scripts/rl_summary.py $RL_DIR ====="
if {[batch_mode]} {quit -f}
