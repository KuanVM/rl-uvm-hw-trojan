// =============================================================================
// CHANGE HISTORY (newest first)
// 2026-12-03: FIFO plan O4: occupancy coverpoint and transition coverage
//             (flags and occupancy). Occupancy comes from a spec model kept
//             here (same rules as the scoreboard, never from DUT internals).
//             Reset cycles (rst_n = 0) are no longer sampled.
// 2026-11-05: Handwritten covergroup (PR #2).
// =============================================================================
// fifo_coverage: functional coverage, sampled on every monitor item outside reset.

class fifo_coverage extends uvm_subscriber #(fifo_seq_item);

  `uvm_component_utils(fifo_coverage)

  localparam int DEPTH = 32;

  // Number of sampled items
  int num_samples = 0;

  // Spec occupancy model: occupancy before the current clock edge
  int unsigned occ = 0;

  covergroup fifo_cg with function sample(fifo_seq_item item, int unsigned occ);
    option.per_instance = 1;
    option.name         = "fifo_cg";
    option.comment      = "Functional coverage metrics for Synchronous FIFO";

    cp_wr_en: coverpoint item.wr_en {
      bins wr_deasserted = {1'b0};
      bins wr_asserted   = {1'b1};
    }

    cp_rd_en: coverpoint item.rd_en {
      bins rd_deasserted = {1'b0};
      bins rd_asserted   = {1'b1};
    }

    cx_wr_rd: cross cp_wr_en, cp_rd_en;

    cp_full: coverpoint item.full {
      bins not_full = {1'b0};
      bins is_full  = {1'b1};
    }

    cp_empty: coverpoint item.empty {
      bins not_empty = {1'b0};
      bins is_empty  = {1'b1};
    }

    cx_wr_full: cross cp_wr_en, cp_full;

    cx_rd_empty: cross cp_rd_en, cp_empty;

    cp_data_in: coverpoint item.data_in {
      bins zero = {0};
      bins low  = {[1:127]};
      bins high = {[128:254]};
      bins max  = {255};
    }

    // O4: FIFO fill levels (plan §4.1)
    cp_occupancy: coverpoint occ {
      bins empty_     = {0};
      bins low_       = {[1:8]};
      bins mid_       = {[9:16]};
      bins high_      = {[17:24]};
      bins near_full_ = {[25:DEPTH-1]};
      bins full_      = {DEPTH};
    }

    // O4: transition coverage (plan §4.2)
    cp_full_trans: coverpoint item.full {
      bins rise = (1'b0 => 1'b1);
      bins fall = (1'b1 => 1'b0);
    }

    cp_empty_trans: coverpoint item.empty {
      bins rise = (1'b0 => 1'b1);
      bins fall = (1'b1 => 1'b0);
    }

    cp_occupancy_trans: coverpoint occ {
      bins first_write   = (0 => 1);
      bins becomes_full  = (DEPTH-1 => DEPTH);
      bins leaves_full   = (DEPTH => DEPTH-1);
      bins becomes_empty = (1 => 0);
    }

  endgroup : fifo_cg

  function new(string name = "fifo_coverage", uvm_component parent = null);
    super.new(name, parent);
    fifo_cg = new();
  endfunction : new

  virtual function void write(fifo_seq_item t);
    bit wr_acc, rd_acc;
    if (t == null) return;

    // Reset: the FIFO empties at this edge; reset cycles are not sampled
    if (!t.rst_n) begin
      occ = 0;
      return;
    end

    fifo_cg.sample(t, occ);
    num_samples++;
    `uvm_info(get_type_name(),
      $sformatf("Sampled item #%0d for coverage: %s occ=%0d", num_samples, t.convert2string(), occ),
      UVM_DEBUG)

    // Update the spec model (own occupancy; DUT flags are not used)
    wr_acc = t.wr_en && (occ != DEPTH);
    rd_acc = t.rd_en && (occ != 0);
    if (wr_acc && !rd_acc)      occ++;
    else if (rd_acc && !wr_acc) occ--;
  endfunction : write

  virtual function void report_phase(uvm_phase phase);
    super.report_phase(phase);

    `uvm_info(get_type_name(), "==================================================", UVM_LOW)
    `uvm_info(get_type_name(), "              FIFO COVERAGE SUMMARY               ", UVM_LOW)
    `uvm_info(get_type_name(), "==================================================", UVM_LOW)
    `uvm_info(get_type_name(), $sformatf("  Total Transactions Sampled : %0d", num_samples), UVM_LOW)
    `uvm_info(get_type_name(), $sformatf("  Overall Instance Coverage  : %0.2f%%", fifo_cg.get_inst_coverage()), UVM_LOW)
    `uvm_info(get_type_name(), "==================================================", UVM_LOW)
  endfunction : report_phase

endclass : fifo_coverage
