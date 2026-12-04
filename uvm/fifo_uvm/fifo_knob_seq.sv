// =============================================================================
// CHANGE LOG (newest first)
// 2026-12-04: Comments and messages translated to English. No change in
//             behaviour or in the random sequence.
// 2026-12-03: RL-11 (E-1). When use_stim_seed = 1, body() seeds the RNG of the
//             sequence thread with stim_seed before any random draw, and item
//             A0 (gen_legacy) is srandom'ed from that stream. The stimulus of a
//             test now depends only on (stim_seed, knob preset), not on how many
//             numbers the agent has drawn. Add stim_hash: 32-bit FNV-1a hash of
//             every item sent to the driver (rst, wr, rd, data), used to check
//             whether two runs received the same stimulus
//             (scripts/crn_check.py).
// 2026-10-13: Created. fifo_knob_seq generates N transactions from one
//             fifo_knobs: bursts by k_mix/k_burst, gaps by k_gap, data by
//             k_data, random resets by k_reset, replay of old bursts by
//             k_replay; reset at test start and 2 idle cycles at test end (not
//             counted in N).
// =============================================================================
//
// Counting rule: every item sent to the driver = 1 cycle = 1 "transaction".
//   - The reset at test start (start_reset_cycles items) and the idle at test
//     end (tail_idle) are NOT counted in N.
//   - Gap cycles and randomly injected resets (k_reset) ARE counted in N.
// The data history (k_data = REUSE) and the replay buffer live within one test
// only (the next test starts clean because the DUT is reset too).

class fifo_burst_rec;
  bit       wr[$];
  bit       rd[$];
  bit [7:0] d[$];
endclass

class fifo_knob_seq extends uvm_sequence #(fifo_seq_item);
  `uvm_object_utils(fifo_knob_seq)

  fifo_knobs knobs;                     // must be set before start()

  // secondary parameters (fixed, not knobs of the agent)
  int unsigned start_reset_cycles = 2;
  int unsigned tail_idle          = 2;  // so the driver does not hold wr/rd of the last item
  int unsigned replay_pct         = 25; // replay probability at each burst boundary when REPLAY_ON
  int unsigned replay_depth       = 8;  // number of recent bursts kept for replay
  int unsigned hist_depth         = 32; // number of recent written values kept for DATA_REUSE

  // separate stimulus stream (RL-11): set by the test before start()
  bit          use_stim_seed = 0;
  int unsigned stim_seed     = 0;

  // statistics for the logger
  bit [31:0]   stim_hash;               // FNV-1a of every item sent
  int unsigned n_sent;
  int unsigned n_reset_injected;
  int unsigned n_replayed_bursts;

  // internal state
  protected bit [7:0]      wr_hist[$];
  protected fifo_burst_rec replay_buf[$];
  protected bit [7:0]      corner_vals[10] = '{8'h00, 8'hFF, 8'h01, 8'h02, 8'h04,
                                               8'h08, 8'h10, 8'h20, 8'h40, 8'h80};

  function new(string name = "fifo_knob_seq");
    super.new(name);
  endfunction

  virtual task body();
    if (knobs == null)
      `uvm_fatal("KNOBSEQ", "knobs not set before start()")

    // Seed this thread's RNG BEFORE any random draw in the test
    if (use_stim_seed) begin
      process p = process::self();
      p.srandom(int'(stim_seed));
    end
    stim_hash = 32'h811C_9DC5;          // FNV-1a offset basis
    n_sent = 0; n_reset_injected = 0; n_replayed_bursts = 0;
    wr_hist.delete(); replay_buf.delete();

    if (knobs.reset_at_start)
      repeat (start_reset_cycles) send_raw(1'b1, 1'b0, 1'b0, 8'h00);

    if (knobs.legacy_iid) gen_legacy();
    else                  gen_knobbed();

    repeat (tail_idle) send_raw(1'b0, 1'b0, 1'b0, 8'h00);
  endtask

  // A0: exactly the old distribution (default constraints of fifo_seq_item)
  protected virtual task gen_legacy();
    fifo_seq_item it;
    while (n_sent < knobs.num_txn) begin
      it = fifo_seq_item::type_id::create("it");
      start_item(it);
      // The item's RNG comes from the stimulus stream (UVM reseeds the item by
      // name inside start_item, so it must be set again after start_item)
      if (use_stim_seed) it.srandom($urandom);
      if (!it.randomize()) `uvm_fatal("RAND", "Randomization failed!")
      it.rst_req = 1'b0;
      hash_item(it);
      finish_item(it);
      n_sent++;
    end
  endtask

  protected virtual task gen_knobbed();
    int unsigned w_wr, w_rd, w_wrrd, w_idle;
    int unsigned b_lo, b_hi, g_lo, g_hi, len, gap;
    bit          op_wr, op_rd;
    bit [7:0]    rep_val, d;
    fifo_burst_rec rec;

    knobs.get_mix_weights(w_wr, w_rd, w_wrrd, w_idle);
    knobs.get_burst_range(b_lo, b_hi);
    knobs.get_gap_range(g_lo, g_hi);
    rep_val = $urandom_range(255, 0);

    while (n_sent < knobs.num_txn) begin
      // ---- burst: replay an old burst, or generate a new one ----
      if (knobs.k_replay == REPLAY_ON && replay_buf.size() > 0 &&
          $urandom_range(99, 0) < replay_pct) begin
        rec = replay_buf[$urandom_range(replay_buf.size()-1, 0)];
        foreach (rec.wr[i]) begin
          if (n_sent >= knobs.num_txn) break;
          send_txn(rec.wr[i], rec.rd[i], rec.d[i]);
        end
        n_replayed_bursts++;
      end else begin
        randcase
          w_wr  : begin op_wr = 1; op_rd = 0; end
          w_rd  : begin op_wr = 0; op_rd = 1; end
          w_wrrd: begin op_wr = 1; op_rd = 1; end
          w_idle: begin op_wr = 0; op_rd = 0; end
        endcase
        len     = $urandom_range(b_hi, b_lo);
        rep_val = $urandom_range(255, 0);
        rec     = new();
        for (int i = 0; i < len && n_sent < knobs.num_txn; i++) begin
          d = gen_data(rep_val);
          send_txn(op_wr, op_rd, d);
          rec.wr.push_back(op_wr); rec.rd.push_back(op_rd); rec.d.push_back(d);
        end
        replay_buf.push_back(rec);
        if (replay_buf.size() > replay_depth) void'(replay_buf.pop_front());
      end

      // ---- gap: idle cycles between bursts ----
      gap = $urandom_range(g_hi, g_lo);
      for (int i = 0; i < gap && n_sent < knobs.num_txn; i++)
        send_txn(1'b0, 1'b0, gen_data(rep_val));
    end
  endtask

  protected virtual function bit [7:0] gen_data(bit [7:0] rep_val);
    case (knobs.k_data)
      DATA_UNIFORM: return $urandom_range(255, 0);
      DATA_CORNER : return corner_vals[$urandom_range(9, 0)];
      DATA_REPEAT : return rep_val;
      default     : begin // DATA_REUSE
        if (wr_hist.size() == 0) return $urandom_range(255, 0);
        return wr_hist[$urandom_range(wr_hist.size()-1, 0)];
      end
    endcase
  endfunction

  // One transaction counted in N; may be replaced by a reset according to k_reset
  protected virtual task send_txn(bit wr, bit rd, bit [7:0] d);
    if (knobs.reset_per_100k() > 0 &&
        $urandom_range(99999, 0) < knobs.reset_per_100k()) begin
      send_raw(1'b1, 1'b0, 1'b0, d);
      n_reset_injected++;
    end else begin
      send_raw(1'b0, wr, rd, d);
      if (wr) begin
        wr_hist.push_back(d);
        if (wr_hist.size() > hist_depth) void'(wr_hist.pop_front());
      end
    end
    n_sent++;
  endtask

  // Send exactly one item (1 cycle) to the driver
  protected virtual task send_raw(bit rst, bit wr, bit rd, bit [7:0] d);
    fifo_seq_item it = fifo_seq_item::type_id::create("it");
    start_item(it);
    it.rst_req = rst;
    it.wr_en   = rst ? 1'b0 : wr;
    it.rd_en   = rst ? 1'b0 : rd;
    it.data_in = d;
    hash_item(it);
    finish_item(it);
  endtask

  // 32-bit FNV-1a over 2 bytes per item: {rst, wr, rd} and data
  protected function void hash_item(fifo_seq_item it);
    bit [7:0] b[2];
    b[0] = {5'b0, it.rst_req, it.wr_en, it.rd_en};
    b[1] = it.data_in;
    foreach (b[i]) stim_hash = (stim_hash ^ {24'b0, b[i]}) * 32'h0100_0193;
  endfunction
endclass : fifo_knob_seq
