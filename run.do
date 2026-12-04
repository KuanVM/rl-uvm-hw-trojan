# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-04: Comments translated to English; SVA comment updated to A01-A14.
#             No change in behaviour.
# 2026-11-25: Use the shared top tb_top (binds the SVA in fifo_assertions)
#             instead of fifo_top (W-06, ISSUE-014); drop the note "fifo_sva.sv
#             temporarily removed" (fifo_sva.sv is no longer used; the SVA is
#             now fifo_assertions.sv).
# 2026-10-22: Delete the work folder with "file delete -force" instead of vdel
#             (vdel could not delete an _opt locked by the old Linux machine).
#             Add -l sim.log for a complete UTF-8 log. Write a detailed
#             covergroup report to cov_report.txt to show which bins were not
#             hit.
# 2026-10-21: Created. Questa script that runs on both Windows and Linux,
#             replacing the Makefile (Windows has no make). Recreates the work
#             library, compiles, simulates; in the GUI it adds waves, in batch
#             (-c) it quits by itself.
# =============================================================================
#
# Run from the REPO ROOT (where rtl/ and uvm/ are):
#   Batch : vsim -c -do run.do
#   GUI   : vsim -do run.do
#   Other test/seed:
#     vsim -c -do "set TEST fifo_test_random; set SEED 7; do run.do"
# In an open Questa window: File > Change Directory... to the repo folder, then type: do run.do

if {![info exists TEST]}      {set TEST fifo_test_random}
if {![info exists SEED]}      {set SEED 1}
if {![info exists VERBOSITY]} {set VERBOSITY UVM_MEDIUM}

# --- recreate the work library (delete the old folder entirely, including a locked _opt) ---
if {[file exists work]} {file delete -force work}
vlib work
vmap work work

# --- compile (SVA A01-A14 and rare-bin covers RB01-RB13 in fifo_assertions.sv, bound to the DUT in tb_top) ---
vlog -sv +acc -timescale 1ns/1ps +incdir+uvm/fifo_uvm \
  rtl/sync_fifo_clean.sv \
  uvm/fifo_uvm/fifo_if.sv \
  uvm/fifo_uvm/fifo_pkg.sv \
  uvm/fifo_uvm/fifo_assertions.sv \
  uvm/fifo_uvm/tb_top.sv

# --- simulate ---
vsim -sv_seed $SEED -onfinish stop -l sim.log \
  +UVM_TESTNAME=$TEST +UVM_VERBOSITY=$VERBOSITY \
  work.tb_top

if {![batch_mode]} {add wave -r /*}
run -all

# --- detailed covergroup report (which bins were not hit) ---
catch {coverage report -cvg -details -file cov_report.txt}

if {[batch_mode]} {quit -f}
