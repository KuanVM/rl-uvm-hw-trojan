// =============================================================================
// CHANGE LOG (newest first)
// 2026-12-11: Reward v0.2 (uvm/doc/rl/reward_v02_design.md, sections 2.1, 4.1,
//             4.6). Start-of-test reset: start_test(n_start_reset); at most
//             one leading idle sample (rst_n = 1, before the start reset) and
//             the n_start_reset reset samples of a test mark no bin (outside
//             the reward window; occupancy and runs still cleared on the
//             resets, runs cleared on the leading sample, resets_seen and
//             cycles still counted); t_pre = number of leading samples;
//             sr_done and sr_done_ev after the last reset sample; uvm_fatal
//             if the leading sample is not idle, if there is more than one,
//             if the start reset is cut short, or if samples are missing at
//             end_test(). Per-test
//             hit set t_hit, per-bin test counts bin_tests (m_b), fixed map
//             rare bin -> observer bins, S_C from set_rare_set(S_R(N)), dC
//             (t_dC) at end_test(), hit_mask_str() for the trace. report_phase
//             prints |S_C|. Start-reset bins are no longer marked, so
//             new_coverage_bins and total_bins_hit change meaning.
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
//
// Start-of-test reset (reward v0.2 note section 4.1): the reward window of a
// test starts after its start-of-test reset. start_test(n) announces n
// start-reset cycles (0 = the test has no start reset).
// Leading sample: the test starts at a drv_cb edge, and the monitor's sample
// of that same edge reaches this observer after start_test(). That sample
// (rst_n = 1, idle, taken BEFORE the start reset) is outside the reward
// window: no bin is marked, no RB-01 count, the runs are cleared, occ is
// unchanged (idle); it is still counted in t_cycles (cycles). At most 1 per
// test (t_pre); uvm_fatal if there is more than one or if it is not idle.
// Then the n start-reset samples must have rst_n = 0 (uvm_fatal if a
// rst_n = 1 sample cuts the start reset short); on them NO bin is marked, but
// the occupancy model and the runs are still cleared and t_resets
// (resets_seen) still counts them. After the last one, sr_done = 1 and
// sr_done_ev is triggered; the test takes its rare-bin snapshot then.
// Later reset samples (resets injected by k_reset) mark B_RST + occ_bucket.
//
// dC (note section 2.1): S_C = all bins minus the observer bins of every rare
// bin in the frozen S_R(N) (set_rare_set), through the map below. m_b =
// bin_tests[b] = number of earlier tests of this simulation that hit bin b.
//   dC = (1/|S_C|) * sum over b in S_C hit in the test of 1/sqrt(1 + m_b)
//
// Map rare bin -> observer bins (frozen at G0, from the spec, note section 4.6;
// rare bin index k = 0..12 is RB01..RB13):
//   RB01 -> write-when-full run >=3, >=4, >=8   (30, 31, 32)
//   RB02 -> read-when-empty run >=3, >=4, >=8   (35, 36, 37)
//   RB03 -> occ 32 x WR+RD                      (27)
//   RB04 -> occ 0  x WR+RD                      (3)
//   RB08 -> reset at occ 32                     (44)
//   RB09 -> reset at occ 1-7 .. 31              (39..43)
//   all other rare bins -> none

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
  localparam int NUM_RB   = 13;   // rare bins RB01..RB13

  // whole-simulation state
  bit          seen_active;   // first rst_n = 1 seen (ignore the driver's initial reset)
  bit          hit_ever[NUM_BINS];
  int unsigned occ;
  int unsigned wfull_run;
  int unsigned rempty_run;
  int unsigned total_bins_hit;
  int unsigned bin_tests[NUM_BINS];   // m_b: earlier tests of this simulation that hit bin b

  // S_C (set once by set_rare_set, from the frozen S_R(N))
  bit          rare_set_done;
  bit          sc_mask[NUM_BINS];
  int unsigned n_sc;

  // statistics of the current test
  bit          in_test;
  int unsigned t_cycles;
  int unsigned t_new_bins;
  int unsigned t_rb01_events;
  int          t_rb01_first_cycle;   // -1 if not yet happened
  int unsigned t_max_wfull_run;
  int unsigned t_resets;
  bit          t_hit[NUM_BINS];      // bins hit in the current test (after its start reset)
  real         t_dC;                 // dC of the last finished test

  // start-of-test reset of the current test
  int unsigned sr_total;             // start-reset samples of the current test (n_start_reset)
  int unsigned sr_left;              // start-reset samples still expected
  int unsigned t_pre;                // leading samples (before the start reset) of the current test
  bit          sr_done;              // 1 once the last start-reset sample is processed
  event        sr_done_ev;           // triggered when sr_done becomes 1

  function new(string name = "fifo_rl_observer", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  // ---------------------------------------------------------------------------
  // Fixed map rare bin k (0..12 = RB01..RB13) -> observer bins whose hit is the
  // same event as RB(k+1) or implies it. Frozen at G0, from the spec, note
  // section 4.6. Rare bins not listed map to no observer bin.
  static function void rb_obs_bins(int unsigned k, output int ob[$]);
    ob.delete();
    case (k)
      0: for (int i = 2; i <= 4; i++) ob.push_back(B_WFULL + i);   // RB01: run >=3, >=4, >=8
      1: for (int i = 2; i <= 4; i++) ob.push_back(B_REMPTY + i);  // RB02: run >=3, >=4, >=8
      2: ob.push_back(B_OCC_OP + 6*N_OP + 3);                      // RB03: occ 32 x WR+RD
      3: ob.push_back(B_OCC_OP + 0*N_OP + 3);                      // RB04: occ 0 x WR+RD
      7: ob.push_back(B_RST + 6);                                  // RB08: reset at occ 32
      8: for (int i = 1; i <= 5; i++) ob.push_back(B_RST + i);     // RB09: reset at occ 1..31
      default: ;
    endcase
  endfunction

  // S_C = all bins minus the map of every rare bin in sr (the frozen S_R(N),
  // never the rewarded set). Bit k of sr = RB(k+1).
  function void set_rare_set(bit [NUM_RB-1:0] sr);
    int ob[$];
    foreach (sc_mask[b]) sc_mask[b] = 1;
    for (int k = 0; k < NUM_RB; k++) begin
      if (!sr[k]) continue;
      rb_obs_bins(k, ob);
      foreach (ob[i]) sc_mask[ob[i]] = 0;
    end
    n_sc = 0;
    foreach (sc_mask[b]) if (sc_mask[b]) n_sc++;
    rare_set_done = 1;
  endfunction

  // n_start_reset = start-reset cycles of this test (0 if it has no start reset)
  function void start_test(int unsigned n_start_reset);
    if (!rare_set_done)
      `uvm_fatal("RLOBS", "start_test() called before set_rare_set()")
    in_test            = 1;
    t_cycles           = 0;
    t_new_bins         = 0;
    t_rb01_events      = 0;
    t_rb01_first_cycle = -1;
    t_max_wfull_run    = 0;
    t_resets           = 0;
    t_dC               = 0.0;
    foreach (t_hit[b]) t_hit[b] = 0;
    sr_total = n_start_reset;
    sr_left  = n_start_reset;
    t_pre    = 0;
    sr_done  = 0;
    if (sr_left == 0) begin
      sr_done = 1;
      -> sr_done_ev;
    end
  endfunction

  function void end_test();
    real s;
    if (sr_left != 0)
      `uvm_fatal("RLOBS", $sformatf(
        "end_test(): %0d start-reset samples still expected (the sampling assumption is wrong)", sr_left))
    in_test = 0;
    s = 0.0;
    foreach (t_hit[b])
      if (t_hit[b] && sc_mask[b]) s += 1.0 / $sqrt(1.0 + real'(bin_tests[b]));
    t_dC = (n_sc == 0) ? 0.0 : s / real'(n_sc);
    foreach (t_hit[b]) if (t_hit[b]) bin_tests[b]++;
  endfunction

  // "h" + 45 characters 0/1 of t_hit, bin 0 first
  function string hit_mask_str();
    string s = "h";
    foreach (t_hit[b]) s = {s, t_hit[b] ? "1" : "0"};
    return s;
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
    if (in_test) t_hit[b] = 1;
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

    // start-of-test reset (note section 4.1): no bin marked, but the occupancy
    // model and the runs are cleared and the reset is counted
    if (in_test && sr_left > 0) begin
      if (t.rst_n && sr_left == sr_total) begin
        // leading sample (before the start reset): outside the reward window
        t_pre++;
        if (t_pre > 1)
          `uvm_fatal("RLOBS", $sformatf(
            "%0d samples with rst_n = 1 before the start reset (at most 1 expected)", t_pre))
        if (t.wr_en || t.rd_en)
          `uvm_fatal("RLOBS", $sformatf(
            "Leading sample before the start reset is not idle (wr_en=%0b rd_en=%0b)", t.wr_en, t.rd_en))
        wfull_run = 0; rempty_run = 0;
        return;
      end
      if (t.rst_n)
        `uvm_fatal("RLOBS", $sformatf(
          "Start reset cut short: sample with rst_n = 1 while %0d of %0d start-reset samples are still expected",
          sr_left, sr_total))
      t_resets++;
      occ = 0; wfull_run = 0; rempty_run = 0;
      sr_left--;
      if (sr_left == 0) begin
        sr_done = 1;
        -> sr_done_ev;
      end
      return;
    end

    // synchronous reset (injected): the FIFO is empty after this edge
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
      $sformatf("RL observer: %0d/%0d spec bins hit, |S_C|=%0d", total_bins_hit, NUM_BINS, n_sc), UVM_LOW)
  endfunction
endclass : fifo_rl_observer
