// =============================================================================
// CHANGE LOG (newest first)
// 2026-12-04: Comments translated to English. No change in behaviour.
// 2026-11-16: Ignore samples before the first rst_n = 1 (the new monitor
//             samples from t=0).
// 2026-10-13: Created. Subscriber that tracks each test for the RL loop:
//             spec-based occupancy model, 45 spec-derived bins (new bins
//             counted per test), RB-01 detector (>=3 consecutive cycles with
//             wr_en=1 while the FIFO is full), cycle count, reset count.
// =============================================================================
//
// Oracle-leak guard: everything here is based only on the FIFO SPEC (depth 32,
// writes blocked when full, reads blocked when empty, synchronous reset clears
// the FIFO). Occupancy comes from a separate reference model (like the
// scoreboard); it does NOT read the DUT's full/empty flags or internal signals,
// so the detector does not depend on a DUT that may contain a Trojan.
//
// RB-01 (pseudo-target to check the loop, NOT a research result):
//   ">=3 consecutive writes while the FIFO is full" = RB01_LEN CONSECUTIVE
//   samples (adjacent cycles) with wr_en=1 and occ==DEPTH. Any other cycle
//   (idle included) breaks the run. Each time a run reaches exactly RB01_LEN
//   it counts as 1 event.
//
// Bin list (fixed numbering, must be frozen before any Trojan exists):
//   [ 0..27] occ_bucket(7) x op(4)        op: 0 IDLE, 1 RD, 2 WR, 3 WR+RD
//   [28..32] write-when-full run  >=1,>=2,>=3,>=4,>=8
//   [33..37] read-when-empty run  >=1,>=2,>=3,>=4,>=8
//   [38..44] reset happened in occ_bucket(7)
//   occ_bucket: 0 | 1-7 | 8-15 | 16-23 | 24-30 | 31 | 32

class fifo_rl_observer extends uvm_subscriber #(fifo_seq_item);
  `uvm_component_utils(fifo_rl_observer)

  localparam int DEPTH    = 32;
  localparam int N_OCC    = 7;
  localparam int N_OP     = 4;
  localparam int N_RUN    = 5;
  localparam int B_OCC_OP = 0;
  localparam int B_WFULL  = B_OCC_OP + N_OCC*N_OP;   // 28
  localparam int B_REMPTY = B_WFULL  + N_RUN;        // 33
  localparam int B_RST    = B_REMPTY + N_RUN;        // 38
  localparam int NUM_BINS = B_RST    + N_OCC;        // 45
  localparam int RB01_LEN = 3;

  // whole-simulation state
  bit          seen_active;   // first rst_n = 1 seen (ignore the driver's initial reset)
  bit          hit_ever[NUM_BINS];
  int unsigned occ;
  int unsigned wfull_run;
  int unsigned rempty_run;
  int unsigned total_bins_hit;

  // statistics of the current test
  bit          in_test;
  int unsigned t_cycles;
  int unsigned t_new_bins;
  int unsigned t_rb01_events;
  int          t_rb01_first_cycle;   // -1 if not yet happened
  int unsigned t_max_wfull_run;
  int unsigned t_resets;

  function new(string name = "fifo_rl_observer", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  // ---------------------------------------------------------------------------
  function void start_test();
    in_test            = 1;
    t_cycles           = 0;
    t_new_bins         = 0;
    t_rb01_events      = 0;
    t_rb01_first_cycle = -1;
    t_max_wfull_run    = 0;
    t_resets           = 0;
  endfunction

  function void end_test();
    in_test = 0;
  endfunction

  // ---------------------------------------------------------------------------
  static function int occ_bucket(int unsigned o);
    if (o == 0)          return 0;
    if (o <= 7)          return 1;
    if (o <= 15)         return 2;
    if (o <= 23)         return 3;
    if (o <= DEPTH-2)    return 4;
    if (o == DEPTH-1)    return 5;
    return 6;            // full
  endfunction

  // threshold index (>=1,>=2,>=3,>=4,>=8) when the run just reached length run; -1 if not a threshold
  static function int run_bin(int unsigned run);
    case (run)
      1: return 0;
      2: return 1;
      3: return 2;
      4: return 3;
      8: return 4;
      default: return -1;
    endcase
  endfunction

  protected function void mark(int b);
    if (!hit_ever[b]) begin
      hit_ever[b] = 1;
      total_bins_hit++;
      if (in_test) t_new_bins++;
    end
  endfunction

  // ---------------------------------------------------------------------------
  virtual function void write(fifo_seq_item t);
    int  op, rb;
    bit  wr_acc, rd_acc;

    // The monitor samples from time 0: ignore the samples of the initial reset
    // (before the first rst_n = 1), as the old monitor waited for rst_n === 1.
    if (!seen_active) begin
      if (!t.rst_n) return;
      seen_active = 1;
    end

    if (in_test) t_cycles++;

    // synchronous reset: the FIFO is empty after this edge
    if (!t.rst_n) begin
      mark(B_RST + occ_bucket(occ));
      if (in_test) t_resets++;
      occ = 0; wfull_run = 0; rempty_run = 0;
      return;
    end

    op = {t.wr_en, t.rd_en};   // 0 IDLE, 1 RD, 2 WR, 3 WR+RD
    mark(B_OCC_OP + occ_bucket(occ)*N_OP + op);

    // write-when-full run (RB-01)
    if (t.wr_en && occ == DEPTH) begin
      wfull_run++;
      rb = run_bin(wfull_run);
      if (rb >= 0) mark(B_WFULL + rb);
      if (wfull_run == RB01_LEN && in_test) begin
        t_rb01_events++;
        if (t_rb01_first_cycle < 0) t_rb01_first_cycle = t_cycles;
      end
    end else begin
      wfull_run = 0;
    end
    if (in_test && wfull_run > t_max_wfull_run) t_max_wfull_run = wfull_run;

    // read-when-empty run
    if (t.rd_en && occ == 0) begin
      rempty_run++;
      rb = run_bin(rempty_run);
      if (rb >= 0) mark(B_REMPTY + rb);
    end else begin
      rempty_run = 0;
    end

    // update the spec occupancy model
    wr_acc = t.wr_en && (occ != DEPTH);
    rd_acc = t.rd_en && (occ != 0);
    if (wr_acc && !rd_acc)      occ++;
    else if (rd_acc && !wr_acc) occ--;
  endfunction

  virtual function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    `uvm_info(get_type_name(),
      $sformatf("RL observer: %0d/%0d spec bins hit", total_bins_hit, NUM_BINS), UVM_LOW)
  endfunction
endclass : fifo_rl_observer
