// =============================================================================
// CHANGE LOG (newest first)
// 2026-12-10: Created (G0 draft §3, P-3). Self-test of the oracle plumbing on
//             the CLEAN DUT. Not a Trojan and not used in any study result.
// =============================================================================
//
// Purpose: check, without any Trojan, that
//   1. run_rl.do compiles extra sources (RL_EXTRA_SRC), elaborates an extra
//      top holding a bind (RL_EXTRA_TOPS) and passes +ORACLE_FILE per run
//      (RL_ORACLE_DIR);
//   2. scripts/oracle_join.py assigns every oracle event to the right test.
//
// The "trigger" is a spec-level event that the RL observer already counts:
// RB-01, >= 3 consecutive cycles with wr_en = 1 while the FIFO is full, read
// here from the DUT ports. On the clean DUT `full` equals the spec occupancy
// = 32, so for every test the joined trojan_activated_oracle must equal the
// CSV column rb01_hit, and activation_count must equal the RB-01 event count
// (CSV column detector_event, see note in uvm/doc/rl/oracle_interface.md).
//
// Same interface as a real oracle module (uvm/doc/rl/oracle_interface.md):
// it only WRITES "cycle,time_ns" lines to the file given by +ORACLE_FILE, one
// line per activation event (the trigger condition becomes true).
//
// Use:
//   vsim -c -do "set RL_EXTRA_SRC tools/oracle_selftest/selftest_oracle.sv; \
//     set RL_EXTRA_TOPS selftest_oracle_bind; set RL_ORACLE_DIR results/selftest_oracle; \
//     set RL_DIR results/selftest_rl; do run_rl.do"
//   python3 scripts/oracle_join.py results/selftest_rl results/selftest_oracle results/selftest_joined
//   python3 tools/oracle_selftest/check_selftest.py results/selftest_joined

module selftest_oracle (
  input logic clk,
  input logic rst_n,
  input logic wr_en,
  input logic full
);
  int          fd;
  string       path;
  longint      cycle;
  int unsigned run;

  initial begin
    cycle = 0;
    run   = 0;
    fd    = 0;
    if ($value$plusargs("ORACLE_FILE=%s", path)) begin
      fd = $fopen(path, "w");
      if (fd == 0) $fatal(1, "selftest_oracle: cannot open %s", path);
      $fdisplay(fd, "cycle,time_ns");
      $fflush(fd);
    end
  end

  always @(posedge clk) begin
    cycle <= cycle + 1;
    if (!rst_n) begin
      run <= 0;
    end else if (wr_en && full) begin
      run <= run + 1;
      if (run + 1 == 3 && fd != 0) begin
        $fdisplay(fd, "%0d,%0d", cycle, $time);  // $time in ns (timescale 1ns/1ps)
        $fflush(fd);
      end
    end else begin
      run <= 0;
    end
  end

  final if (fd != 0) $fclose(fd);
endmodule

// Extra top: binds the oracle into every sync_fifo instance.
module selftest_oracle_bind;
  bind sync_fifo selftest_oracle u_selftest_oracle (
    .clk   (clk),
    .rst_n (rst_n),
    .wr_en (wr_en),
    .full  (full)
  );
endmodule
