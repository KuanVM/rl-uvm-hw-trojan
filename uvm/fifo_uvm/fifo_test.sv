// fifo_test: base test and the four regression tests.

class fifo_base_test extends uvm_test;

  `uvm_component_utils(fifo_base_test)

  fifo_env env;

  function new(string name = "fifo_base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    `uvm_info(get_type_name(), "Executing build_phase: creating fifo_env...", UVM_HIGH)
    env = fifo_env::type_id::create("env", this);
  endfunction : build_phase

  virtual function void end_of_elaboration_phase(uvm_phase phase);
    super.end_of_elaboration_phase(phase);
    `uvm_info(get_type_name(), "Testbench Topology:", UVM_LOW)
    uvm_top.print_topology();
  endfunction : end_of_elaboration_phase

  virtual task run_phase(uvm_phase phase);
    fifo_base_sequence seq;

    super.run_phase(phase);

    `uvm_info(get_type_name(), "Starting run_phase...", UVM_LOW)
    phase.raise_objection(this, "Starting fifo_base_sequence in fifo_base_test");

    // Drain time lets the last read reach the scoreboard
    phase.phase_done.set_drain_time(this, 50ns);

    seq = fifo_base_sequence::type_id::create("seq");
    `uvm_info(get_type_name(), "Executing default sequence on env.agt.sqr...", UVM_MEDIUM)
    seq.start(env.agt.sqr);

    `uvm_info(get_type_name(), "Sequence finished. Dropping objection...", UVM_LOW)
    phase.drop_objection(this, "Completed fifo_base_sequence in fifo_base_test");
  endtask : run_phase

endclass : fifo_base_test

// Reset sequence only.

class fifo_test_reset extends fifo_base_test;

  `uvm_component_utils(fifo_test_reset)

  function new(string name = "fifo_test_reset", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual task run_phase(uvm_phase phase);
    fifo_reset_sequence seq;

    `uvm_info(get_type_name(), "Starting run_phase: executing fifo_reset_sequence...", UVM_LOW)
    phase.raise_objection(this, "Starting fifo_reset_sequence");

    phase.phase_done.set_drain_time(this, 50ns);

    seq = fifo_reset_sequence::type_id::create("seq");
    seq.start(env.agt.sqr);

    `uvm_info(get_type_name(), "Reset sequence completed. Dropping objection...", UVM_LOW)
    phase.drop_objection(this, "Completed fifo_reset_sequence");
  endtask : run_phase

endclass : fifo_test_reset

// Fill to full, then drain to empty.

class fifo_test_fill_drain extends fifo_base_test;

  `uvm_component_utils(fifo_test_fill_drain)

  function new(string name = "fifo_test_fill_drain", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual task run_phase(uvm_phase phase);
    fifo_fill_sequence  fill_seq;
    fifo_drain_sequence drain_seq;

    `uvm_info(get_type_name(), "Starting run_phase: executing fill followed by drain sequence...", UVM_LOW)
    phase.raise_objection(this, "Starting fifo_test_fill_drain");

    phase.phase_done.set_drain_time(this, 50ns);

    `uvm_info(get_type_name(), "Executing fifo_fill_sequence...", UVM_MEDIUM)
    fill_seq = fifo_fill_sequence::type_id::create("fill_seq");
    fill_seq.start(env.agt.sqr);

    `uvm_info(get_type_name(), "Executing fifo_drain_sequence...", UVM_MEDIUM)
    drain_seq = fifo_drain_sequence::type_id::create("drain_seq");
    drain_seq.start(env.agt.sqr);

    `uvm_info(get_type_name(), "Fill and drain sequences completed. Dropping objection...", UVM_LOW)
    phase.drop_objection(this, "Completed fifo_test_fill_drain");
  endtask : run_phase

endclass : fifo_test_fill_drain

// Writes while full must not corrupt stored data.

class fifo_test_write_when_full extends fifo_base_test;

  `uvm_component_utils(fifo_test_write_when_full)

  function new(string name = "fifo_test_write_when_full", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual task run_phase(uvm_phase phase);
    fifo_write_when_full_sequence seq;

    `uvm_info(get_type_name(), "Starting run_phase: executing fifo_write_when_full_sequence...", UVM_LOW)
    phase.raise_objection(this, "Starting fifo_write_when_full_sequence");

    phase.phase_done.set_drain_time(this, 50ns);

    seq = fifo_write_when_full_sequence::type_id::create("seq");
    seq.start(env.agt.sqr);

    `uvm_info(get_type_name(), "Write-when-full sequence completed. Dropping objection...", UVM_LOW)
    phase.drop_objection(this, "Completed fifo_write_when_full_sequence");
  endtask : run_phase

endclass : fifo_test_write_when_full

// 2000 random items.

class fifo_test_random extends fifo_base_test;

  `uvm_component_utils(fifo_test_random)

  function new(string name = "fifo_test_random", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual task run_phase(uvm_phase phase);
    fifo_random_stress_sequence seq;

    `uvm_info(get_type_name(), "Starting run_phase: executing 2000-item random stress sequence...", UVM_LOW)
    phase.raise_objection(this, "Starting fifo_random_stress_sequence");

    phase.phase_done.set_drain_time(this, 50ns);

    seq = fifo_random_stress_sequence::type_id::create("seq");
    seq.start(env.agt.sqr);

    `uvm_info(get_type_name(), "Random stress sequence completed. Dropping objection...", UVM_LOW)
    phase.drop_objection(this, "Completed fifo_random_stress_sequence");
  endtask : run_phase

endclass : fifo_test_random

// =============================================================================
// Directed tests added 2026-12-03 (FIFO plan v1.3)
// =============================================================================

// T07: read when empty.
class fifo_test_read_when_empty extends fifo_base_test;

  `uvm_component_utils(fifo_test_read_when_empty)

  function new(string name = "fifo_test_read_when_empty", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual task run_phase(uvm_phase phase);
    fifo_read_when_empty_sequence seq;
    phase.raise_objection(this, "Starting fifo_read_when_empty_sequence");
    phase.phase_done.set_drain_time(this, 50ns);
    seq = fifo_read_when_empty_sequence::type_id::create("seq");
    seq.start(env.agt.sqr);
    phase.drop_objection(this, "Completed fifo_read_when_empty_sequence");
  endtask : run_phase

endclass : fifo_test_read_when_empty

// O7: reset in the middle of traffic.
class fifo_test_reset_midway extends fifo_base_test;

  `uvm_component_utils(fifo_test_reset_midway)

  function new(string name = "fifo_test_reset_midway", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual task run_phase(uvm_phase phase);
    fifo_reset_midway_sequence seq;
    phase.raise_objection(this, "Starting fifo_reset_midway_sequence");
    phase.phase_done.set_drain_time(this, 50ns);
    seq = fifo_reset_midway_sequence::type_id::create("seq");
    seq.start(env.agt.sqr);
    phase.drop_objection(this, "Completed fifo_reset_midway_sequence");
  endtask : run_phase

endclass : fifo_test_reset_midway

// Rare-bin reachability: every rare bin RB01-RB13 is hit (FIFO plan §4.5).
class fifo_test_rarebin_reach extends fifo_base_test;

  `uvm_component_utils(fifo_test_rarebin_reach)

  function new(string name = "fifo_test_rarebin_reach", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  virtual task run_phase(uvm_phase phase);
    fifo_rarebin_reach_sequence seq;
    phase.raise_objection(this, "Starting fifo_rarebin_reach_sequence");
    phase.phase_done.set_drain_time(this, 50ns);
    seq = fifo_rarebin_reach_sequence::type_id::create("seq");
    seq.start(env.agt.sqr);
    phase.drop_objection(this, "Completed fifo_rarebin_reach_sequence");
  endtask : run_phase

  // Every rare bin must have been hit; otherwise the reachability claim fails.
  virtual function void report_phase(uvm_phase phase);
    string missing = "";
    super.report_phase(phase);
    for (int i = 1; i <= 13; i++) begin
      string id = (i < 10) ? $sformatf("RB0%0d", i) : $sformatf("RB%0d", i);  // %02d pads with a space in Questa
      if (!fifo_sva_stats::rb_hits.exists(id)) missing = {missing, " ", id};
    end
    if (missing != "")
      `uvm_error(get_type_name(), {"Rare bins not reached:", missing})
    else
      `uvm_info(get_type_name(), "RAREBIN REACH: all 13 rare bins RB01-RB13 reached", UVM_LOW)
  endfunction : report_phase

endclass : fifo_test_rarebin_reach
