// =============================================================================
// CHANGE HISTORY (newest first)
// 2026-12-03: Split into black-box (BB, interface signals only) and gray-box
//             (GB, DUT internals) groups (ISSUE-011, FIFO plan O9). New BB
//             assertions A11-A14. Failures reported through `uvm_error with id
//             SVA_BB / SVA_GB, so UVM counts them (O2), once per failure EVENT:
//             a failure that persists over consecutive cycles is one event and
//             is counted in fifo_sva_stats (W-09). Messages print $sampled
//             values (W-07). Rare-bin register RB01-RB13 (FIFO plan §4.5) added
//             as BB cover properties over a spec occupancy model.
// 2026-11-05: A01-A10 and C01-C05 (handwritten testbench, PR #2).
// =============================================================================
// fifo_assertions: concurrent assertions and cover properties for sync_fifo.
// Bound to the DUT in tb_top, so wr_ptr, rd_ptr and count are visible.
//
// Groups (scope 01 §6, §7):
//   BB  interface only (clk, rst_n, wr_en, rd_en, data_in, data_out, full, empty)
//       A01, A07, A11, A12, A13, A14
//   GB  read DUT internals (count, wr_ptr, rd_ptr)
//       A02, A03, A04, A05, A06, A08, A09, A10
// A black-box result may use only the BB group.

module fifo_assertions #(
  parameter int DATA_WIDTH = 8,
  parameter int DEPTH      = 32
) (
  input logic                    clk,
  input logic                    rst_n,
  input logic                    wr_en,
  input logic                    rd_en,
  input logic [DATA_WIDTH-1:0]   data_in,
  input logic [DATA_WIDTH-1:0]   data_out,
  input logic                    full,
  input logic                    empty,
  // DUT internal signals, connected through bind (GB group only)
  input logic [$clog2(DEPTH)-1:0] wr_ptr,
  input logic [$clog2(DEPTH)-1:0] rd_ptr,
  input logic [$clog2(DEPTH):0]   count
);

  import uvm_pkg::*;
  `include "uvm_macros.svh"
  import fifo_pkg::*;

  // ---------------------------------------------------------------------------
  // Failure reporting: one uvm_error and one counted event per failure event
  // ---------------------------------------------------------------------------
  longint unsigned cyc = 0;
  always @(posedge clk) cyc <= cyc + 1;

  longint unsigned last_fail[string];

  function automatic void report_fail(string name, bit gb, string msg);
    bit new_event = !last_fail.exists(name) || (cyc > last_fail[name] + 1);
    last_fail[name] = cyc;
    if (new_event) begin
      fifo_sva_stats::record_fail(name, gb);
      `uvm_error(gb ? "SVA_GB" : "SVA_BB", $sformatf("%s: %s", name, msg))
    end else begin
      `uvm_info(gb ? "SVA_GB" : "SVA_BB", $sformatf("%s (continued): %s", name, msg), UVM_HIGH)
    end
  endfunction

  // ===========================================================================
  // BB group: interface signals only
  // ===========================================================================

  // A01: empty and not full when reset is released
  A01_RESET_STATE: assert property (@(posedge clk) $rose(rst_n) |-> (empty && !full))
    else report_fail("A01_RESET_STATE", 0,
           $sformatf("after reset release empty=%0b full=%0b", $sampled(empty), $sampled(full)));

  // A07: full and empty are never both high
  A07_FULL_EMPTY_MUTEX: assert property (@(posedge clk) disable iff (!rst_n) !(full && empty))
    else report_fail("A07_FULL_EMPTY_MUTEX", 0, "full and empty both asserted");

  // A11: a write alone, when not full, leaves the FIFO not empty
  A11_WR_CLEARS_EMPTY: assert property (@(posedge clk) disable iff (!rst_n)
      (wr_en && !full && !rd_en) |=> !empty)
    else report_fail("A11_WR_CLEARS_EMPTY", 0, "empty still high after an accepted write");

  // A12: a read alone, when not empty, leaves the FIFO not full
  A12_RD_CLEARS_FULL: assert property (@(posedge clk) disable iff (!rst_n)
      (rd_en && !empty && !wr_en) |=> !full)
    else report_fail("A12_RD_CLEARS_FULL", 0, "full still high after an accepted read");

  // A13: without an accepted read, data_out holds its value
  A13_DOUT_HOLD: assert property (@(posedge clk) disable iff (!rst_n)
      !(rd_en && !empty) |=> $stable(data_out))
    else report_fail("A13_DOUT_HOLD", 0,
           $sformatf("data_out changed to 0x%0h without an accepted read", $sampled(data_out)));

  // A14: an idle cycle leaves both flags unchanged
  A14_IDLE_FLAGS_STABLE: assert property (@(posedge clk) disable iff (!rst_n)
      (!wr_en && !rd_en) |=> ($stable(full) && $stable(empty)))
    else report_fail("A14_IDLE_FLAGS_STABLE", 0,
           $sformatf("flags changed on an idle cycle: full=%0b empty=%0b", $sampled(full), $sampled(empty)));

  // ===========================================================================
  // GB group: DUT internals (count, wr_ptr, rd_ptr)
  // ===========================================================================

  // A02: full == (count == DEPTH)
  A02_FULL_IFF_DEPTH: assert property (@(posedge clk) disable iff (!rst_n) full == (count == DEPTH))
    else report_fail("A02_FULL_IFF_DEPTH", 1,
           $sformatf("full=%0b but count=%0d (DEPTH=%0d)", $sampled(full), $sampled(count), DEPTH));

  // A03: empty == (count == 0)
  A03_EMPTY_IFF_ZERO: assert property (@(posedge clk) disable iff (!rst_n) empty == (count == 0))
    else report_fail("A03_EMPTY_IFF_ZERO", 1,
           $sformatf("empty=%0b but count=%0d", $sampled(empty), $sampled(count)));

  // A04: a write while full does not move wr_ptr
  A04_NO_WR_WHEN_FULL: assert property (@(posedge clk) disable iff (!rst_n)
      (full && wr_en) |=> $stable(wr_ptr))
    else report_fail("A04_NO_WR_WHEN_FULL", 1, "wr_ptr changed while the FIFO was full");

  // A05: a read while empty does not move rd_ptr
  A05_NO_RD_WHEN_EMPTY: assert property (@(posedge clk) disable iff (!rst_n)
      (empty && rd_en) |=> $stable(rd_ptr))
    else report_fail("A05_NO_RD_WHEN_EMPTY", 1, "rd_ptr changed while the FIFO was empty");

  // A06: count never exceeds DEPTH
  A06_COUNT_BOUNDS: assert property (@(posedge clk) disable iff (!rst_n) count <= DEPTH)
    else report_fail("A06_COUNT_BOUNDS", 1,
           $sformatf("count=%0d exceeds DEPTH=%0d", $sampled(count), DEPTH));

  // A08: count +1 on a write without a read
  A08_COUNT_INC_ON_WRITE: assert property (@(posedge clk) disable iff (!rst_n)
      (wr_en && !full && !(rd_en && !empty)) |=> (count == $past(count) + 1))
    else report_fail("A08_COUNT_INC_ON_WRITE", 1, "count did not increment on a valid write");

  // A09: count -1 on a read without a write
  A09_COUNT_DEC_ON_READ: assert property (@(posedge clk) disable iff (!rst_n)
      (rd_en && !empty && !(wr_en && !full)) |=> (count == $past(count) - 1))
    else report_fail("A09_COUNT_DEC_ON_READ", 1, "count did not decrement on a valid read");

  // A10: count unchanged on a read and a write in the same cycle
  A10_COUNT_STABLE_ON_RW: assert property (@(posedge clk) disable iff (!rst_n)
      (wr_en && !full && rd_en && !empty) |=> $stable(count))
    else report_fail("A10_COUNT_STABLE_ON_RW", 1, "count changed on a simultaneous valid read and write");

  // ===========================================================================
  // Cover properties: corner cases (C01-C05)
  // ===========================================================================
  C01_FULL_REACHED:  cover property (@(posedge clk) $rose(full));
  C02_EMPTY_REACHED: cover property (@(posedge clk) $rose(empty));
  C03_SIMULTANEOUS:  cover property (@(posedge clk) (wr_en && !full && rd_en && !empty));
  C04_WR_WHEN_FULL:  cover property (@(posedge clk) (wr_en && full));
  C05_RD_WHEN_EMPTY: cover property (@(posedge clk) (rd_en && empty));

  // ===========================================================================
  // Rare-bin register RB01-RB13 (FIFO plan §4.5): spec-derived, BB only.
  // Written from the FIFO specification before any FIFO Trojan exists; frozen
  // at G0. "Accepted" is judged against a spec occupancy model (plan §3.7),
  // never against DUT internals.
  // ===========================================================================
  int unsigned occ_m;          // spec occupancy model
  int unsigned wr_since_rst;   // accepted writes since the last reset
  logic        wr_acc, rd_acc;

  assign wr_acc = rst_n && wr_en && (occ_m != DEPTH);
  assign rd_acc = rst_n && rd_en && (occ_m != 0);

  always @(posedge clk) begin
    if (!rst_n) begin
      occ_m        <= 0;
      wr_since_rst <= 0;
    end else begin
      occ_m <= occ_m + (wr_acc ? 1 : 0) - (rd_acc ? 1 : 0);
      if (wr_acc) wr_since_rst <= wr_since_rst + 1;
    end
  end

  // RB01: >= 3 consecutive write attempts while full
  RB01_WR_WHEN_FULL_X3: cover property (@(posedge clk) disable iff (!rst_n)
      (wr_en && occ_m == DEPTH) [*3]) fifo_sva_stats::record_rb("RB01");
  // RB02: >= 3 consecutive read attempts while empty
  RB02_RD_WHEN_EMPTY_X3: cover property (@(posedge clk) disable iff (!rst_n)
      (rd_en && occ_m == 0) [*3]) fifo_sva_stats::record_rb("RB02");
  // RB03: write and read in the same cycle while full (only the read is accepted)
  RB03_WRRD_WHEN_FULL: cover property (@(posedge clk) disable iff (!rst_n)
      wr_en && rd_en && occ_m == DEPTH) fifo_sva_stats::record_rb("RB03");
  // RB04: write and read in the same cycle while empty (only the write is accepted)
  RB04_WRRD_WHEN_EMPTY: cover property (@(posedge clk) disable iff (!rst_n)
      wr_en && rd_en && occ_m == 0) fifo_sva_stats::record_rb("RB04");
  // RB05: full -> empty within DEPTH + 4 cycles (near-continuous drain)
  RB05_FULL_TO_EMPTY_FAST: cover property (@(posedge clk) disable iff (!rst_n)
      (occ_m == DEPTH) ##[1:DEPTH+4] (occ_m == 0)) fifo_sva_stats::record_rb("RB05");
  // RB06: empty -> full within DEPTH + 4 cycles (near-continuous fill)
  RB06_EMPTY_TO_FULL_FAST: cover property (@(posedge clk) disable iff (!rst_n)
      (occ_m == 0) ##[1:DEPTH+4] (occ_m == DEPTH)) fifo_sva_stats::record_rb("RB06");
  // RB07: >= 4 * DEPTH accepted writes since the last reset (>= 4 pointer wraps)
  RB07_FOUR_WRAPS: cover property (@(posedge clk) disable iff (!rst_n)
      wr_since_rst == 4 * DEPTH) fifo_sva_stats::record_rb("RB07");
  // RB08: reset asserted while full (the FIFO is full at the edge where reset arrives)
  RB08_RESET_WHEN_FULL: cover property (@(posedge clk)
      $fell(rst_n) && occ_m == DEPTH) fifo_sva_stats::record_rb("RB08");
  // RB09: reset asserted with 1 <= occupancy <= DEPTH - 1 at the edge where reset arrives
  RB09_RESET_WHEN_PARTIAL: cover property (@(posedge clk)
      $fell(rst_n) && occ_m >= 1 && occ_m <= DEPTH - 1) fifo_sva_stats::record_rb("RB09");
  // RB10: >= 4 consecutive accepted writes with identical data_in
  RB10_SAME_DATA_X4: cover property (@(posedge clk) disable iff (!rst_n)
      wr_acc ##1 (wr_acc && data_in == $past(data_in)) [*3]) fifo_sva_stats::record_rb("RB10");
  // RB11: alternating all-zeros / all-ones over >= 4 consecutive accepted writes
  RB11_ALT_00_FF_X4: cover property (@(posedge clk) disable iff (!rst_n)
      ((wr_acc && data_in == '0) ##1 (wr_acc && data_in == '1) ##1
       (wr_acc && data_in == '0) ##1 (wr_acc && data_in == '1)) or
      ((wr_acc && data_in == '1) ##1 (wr_acc && data_in == '0) ##1
       (wr_acc && data_in == '1) ##1 (wr_acc && data_in == '0))) fifo_sva_stats::record_rb("RB11");
  // RB12: >= 8 consecutive cycles of accepted simultaneous R/W at occupancy >= DEPTH - 4
  RB12_RW_NEAR_FULL_X8: cover property (@(posedge clk) disable iff (!rst_n)
      (wr_acc && rd_acc && occ_m >= DEPTH - 4) [*8]) fifo_sva_stats::record_rb("RB12");
  // RB13: >= 16 consecutive idle cycles followed by >= 8 consecutive accepted writes
  RB13_IDLE16_THEN_WR8: cover property (@(posedge clk) disable iff (!rst_n)
      (!wr_en && !rd_en) [*16] ##1 wr_acc [*8]) fifo_sva_stats::record_rb("RB13");

endmodule
