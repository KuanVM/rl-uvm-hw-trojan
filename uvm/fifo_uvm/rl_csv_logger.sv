// =============================================================================
// CHANGE LOG (newest first)
// 2026-12-04: Comments and messages translated to English. No change in
//             behaviour.
// 2026-10-13: Created. Generic CSV logger: one row per test, header from the
//             column list, flushed after every row so the log stays complete
//             if the simulation stops midway (watchdog, $finish).
// =============================================================================
//
// Independent of the FIFO. The test builds the value list in column order.
// A value that did not occur is written as "NA" (protocol §11), not 0.

class rl_csv_logger;
  protected int    fd = 0;
  protected int    n_cols = 0;
  string           path;

  function bit open(string p, string cols[$]);
    path = p;
    fd   = $fopen(p, "w");
    if (fd == 0) return 0;
    n_cols = cols.size();
    $fdisplay(fd, join_csv(cols));
    $fflush(fd);
    return 1;
  endfunction

  function void write_row(string vals[$]);
    if (fd == 0) return;
    if (vals.size() != n_cols)
      $display("[rl_csv_logger] WARNING: %0d values but the header has %0d columns", vals.size(), n_cols);
    $fdisplay(fd, join_csv(vals));
    $fflush(fd);
  endfunction

  function void close();
    if (fd != 0) $fclose(fd);
    fd = 0;
  endfunction

  static function string join_csv(string v[$]);
    string s;
    s = "";
    foreach (v[i]) s = (i == 0) ? v[i] : {s, ",", v[i]};
    return s;
  endfunction
endclass : rl_csv_logger
