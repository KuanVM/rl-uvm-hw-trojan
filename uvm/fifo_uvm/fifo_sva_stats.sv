// fifo_sva_stats: counters shared between the bound assertion module
// (fifo_assertions) and the UVM classes (e.g. fifo_rl_test).
//
// - Assertion failures are counted per EVENT, not per failing cycle: a failure
//   that persists over consecutive cycles counts once (see fifo_assertions).
// - Black-box (BB) assertions use only interface signals; gray-box (GB)
//   assertions read DUT internals (count, wr_ptr, rd_ptr). Scope doc 01 §6, §7:
//   BB results may use BB counters only.
// - Rare-bin cover properties (RB01..RB13, FIFO plan §4.5) record their hits.

class fifo_sva_stats;

  static int unsigned bb_events = 0;          // failure events, interface-only assertions
  static int unsigned gb_events = 0;          // failure events, internal-signal assertions
  static int unsigned events_by_name[string]; // failure events per assertion
  static int unsigned rb_hits[string];        // hits per rare-bin cover property

  static function void record_fail(string name, bit gb);
    if (gb) gb_events++;
    else    bb_events++;
    if (events_by_name.exists(name)) events_by_name[name]++;
    else                             events_by_name[name] = 1;
  endfunction

  static function void record_rb(string name);
    if (rb_hits.exists(name)) rb_hits[name]++;
    else                      rb_hits[name] = 1;
  endfunction

  // Number of distinct rare bins hit so far
  static function int unsigned rb_bins_hit();
    return rb_hits.num();
  endfunction

endclass : fifo_sva_stats
