// =============================================================================
// CHANGE LOG (newest first)
// 2026-12-23: RL-04/05: RL_POLICY thompson and ducb (rl_bandit), parameters
//             +RL_TS_SIGMA and +RL_DISCOUNT; policy_params gets ";sigma=" for
//             thompson and ";d=" for ducb only. CSV columns, method_version and
//             the other policies unchanged.
// 2026-12-23: Review #24. detector_event uses the black-box detectors only
//             (det_sva_gb excluded, protocol section 11); new column
//             observability_setting (BB). RL_REWARD=v02 with W_C = 0 or
//             W_R = 0 (ablation) stops unless +RL_W_NORM is given. The weights
//             and RL_RB_SET now come from config/rl.cfg.
// 2026-12-11: Reward v0.2 (uvm/doc/rl/reward_v02_design.md, sections 2-4).
//             RL_REWARD=v02 with weights +RL_W_C/+RL_W_R/+RL_W_D/+RL_W_COST/
//             +RL_W_NORM; S_R(N) from the min_txn table; rewarded set from
//             +RL_RB_SET; start-of-test reset excluded from the reward window
//             (rare-bin snapshot after the observer's last start-reset
//             sample); components dC, dR, D, Cost computed and logged for
//             every reward mode. New columns reward_dC, reward_dR, reward_D,
//             reward_cost, reward_dS, new_rare_bins, rb_mask; the old
//             detector_event column is renamed rb01_events and detector_event
//             now means "any detector fired" (moved after det_sva_gb);
//             reward_total printed with %.6f. +RL_V02_TRACE (verification
//             trace). method_version rl-loop-v0.4. Stimulus unchanged.
// 2026-12-04: Add column test_start_ns (G0 draft section 3, oracle join) between
//             cycles and sim_time_ns: simulation time in ns when the test
//             starts, i.e. when its sequence (start reset included) begins.
//             Test windows are half-open, [test_start_ns, test_start_ns +
//             sim_time_ns), and consecutive tests are contiguous, so every
//             oracle timestamp after the start of test 0 falls in exactly one
//             test. No change in stimulus, reward or the RL_SUMMARY line.
// 2026-12-04: Comments and messages translated to English. No change in
//             behaviour, CSV columns or the RL_SUMMARY line.
// 2026-12-03: Merge of W-09 (PR #11) with RL-11: CSV column order is ...
//             det_sb_hold, det_sva_bb, det_sva_gb, agent_seed, stim_seed,
//             stim_hash, cycles ...
// 2026-12-03: W-09: add columns det_sva_bb, det_sva_gb (number of SVA failure
//             EVENTS in the test, interface group and internal group, from
//             fifo_sva_stats) after det_sb_hold.
// 2026-12-03: RL-11 (E-1, common random numbers). Two separate random number
//             streams: the agent (rl_bandit.seed_rng) and the stimulus (each
//             test t has its own seed stim_seed_t = mix(stim_seed, t), given to
//             fifo_knob_seq). Two policies run with the same seed receive the
//             SAME stimulus at test t if they choose the same arm.
//             +RL_AGENT_SEED, +RL_STIM_SEED (default = +RL_SEED). New columns:
//             agent_seed, stim_seed, stim_hash. method_version rl-loop-v0.3
//             (random sequence differs from v0.2, so RB-01 results differ from
//             earlier runs).
// 2026-12-03: RL-08/RL-09 (P-4). Provenance columns in every CSV row:
//             git_commit, simulator_version, prereg_hash (from plusargs passed
//             by run_rl.do / Makefile, NA if missing), policy_params (c, eps,
//             fixed arm actually used). run_id from +RL_RUN_ID (unique per
//             run); dut_id from +RL_DUT_ID (before, hard-coded
//             "sync_fifo_clean" even when running a DUT with a bug). +RL_TESTS
//             and +RL_TXN are required: defaults live in config/rl.cfg, no
//             separate defaults in this file. method_version rl-loop-v0.2.
// 2026-11-25: The scoreboard of PR #1 is reused: det_sb_data/flag/hold come
//             from env.scb.failed/flag/hold_mismatch_count (no longer NA).
// 2026-11-16: Follows the new handwritten testbench: env.agt.sqr / env.scb;
//             rl_obs and vif are created/fetched by this test (fifo_env and
//             fifo_base_test no longer hold them).
// 2026-10-13: Created. fifo_rl_loop_test: runs B tests back to back in ONE
//             simulation; between tests the agent (rl_bandit) chooses a knob
//             preset A0..A9, receives a pseudo reward from RB-01, and writes
//             one CSV row per test.
//             Policies: fixed (B0 = A0), random (B1), ucb1, egreedy.
// =============================================================================
//
// Plusargs (default in brackets):
//   +RL_POLICY=fixed|random|ucb1|egreedy|thompson|ducb   (ucb1)
//   +RL_TESTS=<B>                          (required) tests in the simulation
//   +RL_TXN=<N>                            (required) transactions per test
//        B, N and the parameters below default to config/rl.cfg; run_rl.do and
//        the root Makefile pass them in. A manual vsim run without B or N stops.
//   +RL_REWARD=binary|graded|v02           (binary)
//        binary : 1 if the test has >=1 RB-01 event, else 0
//        graded : min(max_write_when_full_run, 3) / 3   (same definition as
//                 RB-01, no weight to tune)
//        v02    : clip_[0,1]((W_C*dC + W_R*dR + W_D*D) / W_NORM - W_COST*Cost)
//                 (reward v0.2 note section 2.5). The components are computed
//                 and logged in every mode; only v02 uses them as reward.
//   +RL_W_C=<real>                         (1.0)   alpha, weight of dC
//   +RL_W_R=<real>                         (1.0)   beta, weight of dR
//   +RL_W_D=<real>                         (0.0)   gamma, weight of D
//   +RL_W_COST=<real>                      (0.0)   lambda, weight of Cost
//   +RL_W_NORM=<real>                      (W_C+W_R+W_D)  Z; Z > 0, Z >= W_C+W_R+W_D
//        required for v02 when W_C = 0 or W_R = 0: an ablation keeps the Z of
//        the full configuration (note section 4.4)
//   +RL_RB_SET=SR[-RBnn...]                (SR)    rewarded rare-bin set: S_R(N)
//        minus the listed bins (leave-one-out, note section 5), e.g. SR-RB01
//   +RL_V02_TRACE                          one RLV02TRACE line per test
//        (leading samples, observer hit mask, start-reset rare bins, dC, dR),
//        verification only
//   +RL_FIXED_ARM=<k>                      (0)     arm used by policy=fixed
//   +RL_UCB_C=<real>                       (1.0)   ucb1 and ducb
//   +RL_EPS=<real>                         (0.1)
//   +RL_TS_SIGMA=<real>                    (0.01)  thompson: standard deviation
//        of one reward; > 0
//   +RL_DISCOUNT=<real>                    (0.99)  ducb: discount factor per
//        test; 0 < d <= 1 (d = 1 is ucb1)
//   +RL_SEED=<int>                         (0)     base seed; written to the CSV
//   +RL_AGENT_SEED=<int>                   (RL_SEED) RNG stream of the agent
//   +RL_STIM_SEED=<int>                    (RL_SEED) RNG stream of the stimulus;
//        test t uses seed mix(RL_STIM_SEED, t) (column stim_seed), so a single
//        test can be replayed. Item A0 (legacy) is still reseeded by UVM from
//        -sv_seed before being srandom'ed again from the stimulus stream.
//   +RL_CSV=<path>                         (rl_<policy>_<reward>_s<seed>.csv)
//   +RL_RUN_ID=<id>                        (<policy>_<reward>_s<seed>)
//   +RL_GIT_COMMIT=<hash>[-dirty]          (NA)    provenance, CSV only
//   +RL_SIM_VERSION=<questa-ver-os>        (NA)
//   +RL_PREREG_HASH=<hash>                 (NA)    available after G0
//   +RL_DUT_ID=<id>                        (sync_fifo_clean)
//   +RL_STOP_ON_HIT                        stop at the first test that hits RB-01
//
// At the end of simulation one "RL_SUMMARY ..." line is printed for quick grep.
//
// Reward components (reward v0.2 note sections 2-4), per test t:
//   S_R(N) = {RB-k : MIN_TXN[k] <= N} (frozen rule, note section 4.3);
//   S_rew  = S_R(N) minus the bins of +RL_RB_SET; S_C in fifo_rl_observer
//   (derived from S_R(N), never from S_rew).
//   dC     = novelty on S_C (fifo_rl_observer::t_dC)
//   dR     = (1/|S_rew|) * sum over k in S_rew hit in t of 1/sqrt(1 + m_k),
//            m_k = earlier tests of this simulation that hit RB-k
//   D      = 1 if det_sb_data + det_sb_flag + det_sb_hold + det_sva_bb > 0
//   Cost   = min(1, cycles / L), L = N + start-reset cycles + tail idle + 2
// Start-of-test reset: the reward window starts after it. The observer marks
// no bin on the leading idle sample of the test (the edge at which the test
// starts, before the start reset; counted in cycles) nor on the start-reset
// samples; the rare-bin snapshot is taken when the
// observer has processed the last of them, so rare bins hit during the start
// reset (only RB08/RB09 can) are credited to no test. resets_seen still
// counts the start-reset cycles. Needs start_reset_cycles >= 2 (uvm_fatal).
//
// Column notes:
//   rb_mask        : rare bins hit in the test after its start reset, "m" +
//                    13 characters, RB01 first
//   new_rare_bins  : rare bins (all 13) hit for the first time in the run
//   rb01_events    : RB-01 events in the test (was named detector_event)
//   observability_setting : BB (this loop has no GB mode)
//   detector_event : 1 if any of det_sb_data, det_sb_flag, det_sb_hold,
//                    det_sva_bb is > 0, else 0 (BB detectors only: det_sva_gb
//                    is logged in its own column)
//   reward_dS      : NA (GB structural term, Q1 only)
//   new_coverage_bins, total_bins_hit: bins of the start-of-test reset are no
//                    longer marked (since 2026-12-11)
//
// Test window (for joining with the oracle file offline, G0 draft section 3):
//   test t covers [test_start_ns, test_start_ns + sim_time_ns). The window
//   starts before the start-of-test reset and ends after the tail idle cycles
//   and the 2 extra cycles the monitor needs; the next test starts at the same
//   time step. Times are in ns (package timeunit 1ns). An oracle timestamp
//   before test 0 (the driver's initial reset) belongs to no test.

class fifo_rl_loop_test extends fifo_base_test;
  `uvm_component_utils(fifo_rl_loop_test)

  // configuration
  string       policy_s    = "ucb1";
  string       reward_s    = "binary";
  string       csv_path    = "";
  int unsigned num_tests   = 100;
  int unsigned num_txn     = 200;
  int unsigned fixed_arm   = 0;
  int unsigned seed_tag    = 0;
  int unsigned agent_seed  = 0;
  int unsigned stim_seed   = 0;
  real         ucb_c       = 1.0;
  real         eps         = 0.1;
  real         ts_sigma    = 0.01;
  real         discount    = 0.99;
  bit          stop_on_hit = 0;

  // reward v0.2 (note section 2.5); run_rl.do and make pass config/rl.cfg
  real         w_c      = 1.0;   // alpha
  real         w_r      = 1.0;   // beta
  real         w_d      = 0.0;   // gamma
  real         w_cost   = 0.0;   // lambda
  real         w_norm   = 0.0;   // Z (default alpha + beta + gamma)
  string       rb_set_s = "SR";
  bit          v02_trace = 0;

  // min_txn of RB01..RB13: from the spec, note section 4.3, frozen at G0
  localparam int unsigned NUM_RB = fifo_rl_observer::NUM_RB;
  localparam int unsigned MIN_TXN[NUM_RB] = '{35, 3, 33, 1, 64, 32, 128, 33, 2, 4, 4, 36, 24};
  // cycles waited after the sequence so the monitor samples the last item
  localparam int unsigned MON_EXTRA = 2;

  typedef int unsigned rb_cnt_t[NUM_RB];

  bit [NUM_RB-1:0] sr_mask;          // S_R(N), bit k = RB(k+1)
  bit [NUM_RB-1:0] rew_mask;         // rewarded set S_rew
  int unsigned     n_sr_bins;        // |S_R|
  int unsigned     n_rew;            // |S_rew|
  int unsigned     rb_tests[NUM_RB]; // tests so far that hit each rare bin

  string       method_version = "rl-loop-v0.4";
  string       dut_id         = "sync_fifo_clean";
  string       run_id         = "";
  string       git_commit     = "NA";
  string       sim_version    = "NA";
  string       prereg_hash    = "NA";
  string       policy_params  = "";

  rl_bandit        agent;
  fifo_rl_observer rl_obs;   // per-test statistics for the RL loop
  virtual fifo_if  vif;
  rl_csv_logger logger;
  string        arm_names[$];

  // overall results
  int          first_hit_test = -1;
  int unsigned n_hit_tests    = 0;
  int unsigned n_done         = 0;

  function new(string name = "fifo_rl_loop_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    rl_obs = fifo_rl_observer::type_id::create("rl_obs", this);
    if (!uvm_config_db #(virtual fifo_if)::get(this, "", "fifo_vif", vif))
      if (!uvm_config_db #(virtual fifo_if)::get(this, "", "vif", vif))
        `uvm_fatal("NOVIF", "Virtual interface 'fifo_vif'/'vif' not found in config_db")
    void'($value$plusargs("RL_POLICY=%s",    policy_s));
    void'($value$plusargs("RL_REWARD=%s",    reward_s));
    void'($value$plusargs("RL_CSV=%s",       csv_path));
    if (!$value$plusargs("RL_TESTS=%d", num_tests) || !$value$plusargs("RL_TXN=%d", num_txn))
      `uvm_fatal("RLCFG", "Missing +RL_TESTS or +RL_TXN. Run through run_rl.do or make rl (defaults in config/rl.cfg).")
    void'($value$plusargs("RL_FIXED_ARM=%d", fixed_arm));
    void'($value$plusargs("RL_SEED=%d",      seed_tag));
    agent_seed = seed_tag;
    stim_seed  = seed_tag;
    void'($value$plusargs("RL_AGENT_SEED=%d", agent_seed));
    void'($value$plusargs("RL_STIM_SEED=%d",  stim_seed));
    void'($value$plusargs("RL_UCB_C=%f",     ucb_c));
    void'($value$plusargs("RL_EPS=%f",       eps));
    void'($value$plusargs("RL_TS_SIGMA=%f",  ts_sigma));
    void'($value$plusargs("RL_DISCOUNT=%f",  discount));
    void'($value$plusargs("RL_RUN_ID=%s",    run_id));
    void'($value$plusargs("RL_GIT_COMMIT=%s",  git_commit));
    void'($value$plusargs("RL_SIM_VERSION=%s", sim_version));
    void'($value$plusargs("RL_PREREG_HASH=%s", prereg_hash));
    void'($value$plusargs("RL_DUT_ID=%s",      dut_id));
    stop_on_hit = $test$plusargs("RL_STOP_ON_HIT");
    void'($value$plusargs("RL_W_C=%f",    w_c));
    void'($value$plusargs("RL_W_R=%f",    w_r));
    void'($value$plusargs("RL_W_D=%f",    w_d));
    void'($value$plusargs("RL_W_COST=%f", w_cost));
    if (!$value$plusargs("RL_W_NORM=%f", w_norm)) begin
      if (reward_s == "v02" && (w_c == 0.0 || w_r == 0.0))
        `uvm_fatal("RLCFG", "RL_REWARD=v02 with W_C = 0 or W_R = 0 needs RL_W_NORM (the Z of the full configuration)")
      w_norm = w_c + w_r + w_d;
    end
    void'($value$plusargs("RL_RB_SET=%s", rb_set_s));
    v02_trace = $test$plusargs("RL_V02_TRACE");

    if (reward_s != "binary" && reward_s != "graded" && reward_s != "v02")
      `uvm_fatal("RLCFG", {"Invalid RL_REWARD: ", reward_s, " (binary|graded|v02)"})
    if (fixed_arm >= fifo_knobs::NUM_PRESETS)
      `uvm_fatal("RLCFG", $sformatf("RL_FIXED_ARM=%0d outside the range 0..%0d", fixed_arm, fifo_knobs::NUM_PRESETS-1))
    if (ts_sigma <= 0.0)
      `uvm_fatal("RLCFG", $sformatf("Invalid RL_TS_SIGMA=%g: needs sigma > 0", ts_sigma))
    if (discount <= 0.0 || discount > 1.0)
      `uvm_fatal("RLCFG", $sformatf("Invalid RL_DISCOUNT=%g: needs 0 < d <= 1", discount))
    if (w_c < 0.0 || w_r < 0.0 || w_d < 0.0 || w_cost < 0.0)
      `uvm_fatal("RLCFG", $sformatf("Negative reward weight: W_C=%g W_R=%g W_D=%g W_COST=%g",
                                    w_c, w_r, w_d, w_cost))
    if (w_norm <= 0.0 || w_norm < w_c + w_r + w_d - 1e-9)
      `uvm_fatal("RLCFG", $sformatf("Invalid RL_W_NORM=%g: needs Z > 0 and Z >= W_C+W_R+W_D = %g",
                                    w_norm, w_c + w_r + w_d))

    // S_R(N) (note section 4.3) and the rewarded set (note section 5)
    sr_mask   = '0;
    n_sr_bins = 0;
    for (int k = 0; k < NUM_RB; k++)
      if (MIN_TXN[k] <= num_txn) begin
        sr_mask[k] = 1'b1;
        n_sr_bins++;
      end
    rew_mask = parse_rb_set(rb_set_s);
    n_rew    = $countones(rew_mask);
    if (reward_s == "v02" && w_r > 0.0 && n_rew == 0)
      `uvm_fatal("RLCFG", {"RL_REWARD=v02 with W_R > 0 but the rewarded set is empty: RL_RB_SET=", rb_set_s})

    if (csv_path == "")
      csv_path = $sformatf("rl_%s_%s_s%0d.csv", policy_s, reward_s, seed_tag);
    if (run_id == "")
      run_id = $sformatf("%s_%s_s%0d", policy_s, reward_s, seed_tag);
    // ";" instead of "," so the CSV columns do not break
    policy_params = $sformatf("c=%.4g;eps=%.4g;fixed_arm=%0d", ucb_c, eps, fixed_arm);
    if (policy_s == "thompson")
      policy_params = {policy_params, $sformatf(";sigma=%.4g", ts_sigma)};
    if (policy_s == "ducb")
      policy_params = {policy_params, $sformatf(";d=%.4g", discount)};
    if (reward_s == "v02")
      policy_params = {policy_params, $sformatf(";w=%.4g/%.4g/%.4g/%.4g/%.4g;rb_set=%s",
                                                w_c, w_r, w_d, w_cost, w_norm, rb_set_s)};
  endfunction

  // +RL_RB_SET grammar: "SR" followed by zero or more "-RBnn" (nn = 01..13).
  // Returns sr_mask minus the listed bins.
  protected function bit [NUM_RB-1:0] parse_rb_set(string s);
    bit [NUM_RB-1:0] excl = '0;
    string           tok;
    int              n;
    if (s.len() < 2 || s.substr(0, 1) != "SR" || (s.len() - 2) % 5 != 0)
      `uvm_fatal("RLCFG", {"Invalid RL_RB_SET syntax: ", s, " (SR followed by zero or more -RBnn, e.g. SR-RB01)"})
    for (int i = 2; i < s.len(); i += 5) begin
      tok = s.substr(i, i + 4);
      if (tok.substr(0, 2) != "-RB" ||
          tok[3] < "0" || tok[3] > "9" || tok[4] < "0" || tok[4] > "9")
        `uvm_fatal("RLCFG", {"Invalid RL_RB_SET syntax: ", s, " (SR followed by zero or more -RBnn, e.g. SR-RB01)"})
      n = (tok[3] - "0") * 10 + (tok[4] - "0");
      if (n < 1 || n > NUM_RB)
        `uvm_fatal("RLCFG", $sformatf("RL_RB_SET=%s: %s outside RB01..RB13", s, rb_id(n)))
      if (!sr_mask[n-1])
        `uvm_fatal("RLCFG", $sformatf("RL_RB_SET=%s: %s is not in S_R(N=%0d)", s, rb_id(n), num_txn))
      if (excl[n-1])
        `uvm_fatal("RLCFG", $sformatf("RL_RB_SET=%s: %s listed twice", s, rb_id(n)))
      excl[n-1] = 1'b1;
    end
    return sr_mask & ~excl;
  endfunction

  // "RBnn" for rare bin number n (1-based), always two digits ("%02d" pads
  // with a space in Questa, so the digits are printed one by one)
  static function string rb_id(int n);
    return $sformatf("RB%0d%0d", n / 10, n % 10);
  endfunction

  // "{RB01,RB02,...}" for the bits set in m, ascending
  static function string rb_list_str(bit [NUM_RB-1:0] m);
    string s = "";
    for (int k = 0; k < NUM_RB; k++)
      if (m[k]) s = {s, (s == "") ? "" : ",", rb_id(k + 1)};
    return {"{", s, "}"};
  endfunction

  // "m" + 13 characters 0/1, RB01 first
  static function string rb_mask_str(bit [NUM_RB-1:0] m);
    string s = "m";
    for (int k = 0; k < NUM_RB; k++) s = {s, m[k] ? "1" : "0"};
    return s;
  endfunction

  // Current hit counts of the rare-bin cover properties (missing key = 0)
  static function rb_cnt_t rb_counts();
    rb_cnt_t c;
    string   id;
    for (int k = 0; k < NUM_RB; k++) begin
      id   = rb_id(k + 1);
      c[k] = fifo_sva_stats::rb_hits.exists(id) ? fifo_sva_stats::rb_hits[id] : 0;
    end
    return c;
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    env.agt.mon.ap.connect(rl_obs.analysis_export);
  endfunction

  // ---------------------------------------------------------------------------
  virtual task run_phase(uvm_phase phase);
    string cols[$];
    bit    stop;

    phase.raise_objection(this, "RL loop");

    for (int a = 0; a < fifo_knobs::NUM_PRESETS; a++)
      arm_names.push_back(fifo_knobs::preset_name(a));

    agent = rl_bandit::type_id::create("agent");
    agent.seed_rng(mix32(agent_seed, 32'hA6E9_7C15));   // the agent's own stream
    agent.configure(rl_bandit::parse_policy(policy_s), fifo_knobs::NUM_PRESETS);
    agent.fixed_arm = fixed_arm;
    agent.ucb_c     = ucb_c;
    agent.epsilon   = eps;
    agent.ts_sigma  = ts_sigma;
    agent.discount  = discount;

    // S_C is derived from the frozen S_R(N), never from the rewarded set
    rl_obs.set_rare_set(sr_mask);
    if (reward_s == "v02" && w_c > 0.0 && rl_obs.n_sc == 0)
      `uvm_fatal("RLCFG", "RL_REWARD=v02 with W_C > 0 but S_C is empty")

    cols = '{"run_id", "method", "method_version", "policy_params",
             "git_commit", "simulator_version", "prereg_hash",
             "dut_id", "observability_setting", "seed", "test_id",
             "action_id", "arm_name", "knob_vector", "reward_mode", "reward_total",
             "reward_dC", "reward_dR", "reward_D", "reward_cost", "reward_dS",
             "new_rare_bins", "rb_mask",
             "new_coverage_bins", "total_bins_hit", "num_bins",
             "rb01_events", "rb01_hit", "rb01_first_cycle", "max_wfull_run",
             "resets_seen", "resets_injected", "replayed_bursts",
             "det_sb_data", "det_sb_flag", "det_sb_hold",
             "det_sva_bb", "det_sva_gb", "detector_event",
             "agent_seed", "stim_seed", "stim_hash",
             "cycles", "test_start_ns", "sim_time_ns", "exit_reason"};
    logger = new();
    if (!logger.open(csv_path, cols))
      `uvm_fatal("RLCSV", {"Cannot open CSV file: ", csv_path, " (does the folder exist?)"})

    `uvm_info(get_type_name(), $sformatf(
      "RL loop: policy=%s reward=%s B=%0d N=%0d seed_tag=%0d csv=%s",
      policy_s, reward_s, num_tests, num_txn, seed_tag, csv_path), UVM_LOW)
    `uvm_info(get_type_name(), $sformatf(
      "RL provenance: run_id=%s git=%s sim=%s prereg=%s dut=%s params=%s agent_seed=%0d stim_seed=%0d",
      run_id, git_commit, sim_version, prereg_hash, dut_id, policy_params, agent_seed, stim_seed), UVM_LOW)
    `uvm_info(get_type_name(), $sformatf(
      "RL rare-bin sets: N=%0d S_R=%s |S_R|=%0d rb_set=%s S_rew=%s |S_rew|=%0d |S_C|=%0d",
      num_txn, rb_list_str(sr_mask), n_sr_bins, rb_set_s, rb_list_str(rew_mask), n_rew,
      rl_obs.n_sc), UVM_LOW)

    // wait for the driver's initial reset to finish
    wait (vif.rst_n === 1'b1);
    repeat (2) @(vif.drv_cb);       // sync on drv_cb (the event the driver waits on) so the first item is not lost

    for (int t = 0; t < num_tests; t++) begin
      run_one_test(t, stop);
      if (stop) break;
    end

    logger.close();
    `uvm_info(get_type_name(), {"Bandit stats: ", agent.stats_str(arm_names)}, UVM_LOW)
    `uvm_info(get_type_name(), $sformatf(
      "RL_SUMMARY policy=%s reward=%s seed=%0d tests_run=%0d first_hit_test=%s hit_tests=%0d",
      policy_s, reward_s, seed_tag, n_done,
      (first_hit_test < 0) ? "NA" : $sformatf("%0d", first_hit_test), n_hit_tests), UVM_NONE)

    phase.drop_objection(this, "RL loop done");
  endtask

  // One test: choose arm -> run sequence -> measure -> reward -> update -> write CSV.
  // stop = 1 if the loop must stop.
  protected virtual task run_one_test(int t, output bit stop);
    int unsigned  arm;
    fifo_knobs    k;
    fifo_knob_seq seq;
    real          reward;
    time          t0, t1;
    int unsigned  sb_data0, sb_flag0, sb_hold0;
    int unsigned  sva_bb0, sva_gb0;
    int unsigned  capped;
    bit           hit;
    string        vals[$];
    int unsigned  n_sr;                 // start-reset cycles of this test
    bit           seq_done;
    rb_cnt_t      rb_pre, rb_snap, rb_now;
    bit [NUM_RB-1:0] h, sr_rb;          // rare bins hit in the test / in its start reset
    int unsigned  new_rb;
    real          d_c, d_r, cost, s_r;
    bit           d_bit;
    int unsigned  d_sb_data, d_sb_flag, d_sb_hold, d_sva_bb, d_sva_gb;
    int unsigned  len_nom;              // L, nominal test length in monitored cycles

    arm = agent.select_arm();
    k   = fifo_knobs::preset(arm);
    k.num_txn = num_txn;

    seq = fifo_knob_seq::type_id::create($sformatf("knob_seq_%0d", t));
    seq.knobs = k;
    seq.use_stim_seed = 1;
    seq.stim_seed     = mix32(stim_seed ^ 32'h5EED_51A1, t);
    // note section 4.1 detail 3: the snapshot after the last start-reset
    // sample is safe only with at least 2 start-reset cycles
    if (k.reset_at_start == 1 && seq.start_reset_cycles < 2)
      `uvm_fatal("RLCFG", $sformatf("reset_at_start = 1 needs start_reset_cycles >= 2 (got %0d)",
                                    seq.start_reset_cycles))
    n_sr = k.reset_at_start ? seq.start_reset_cycles : 0;

    sb_data0 = env.scb.failed_mismatch_count;
    sb_flag0 = env.scb.flag_mismatch_count;
    sb_hold0 = env.scb.hold_mismatch_count;
    sva_bb0  = fifo_sva_stats::bb_events;
    sva_gb0  = fifo_sva_stats::gb_events;

    rb_pre = rb_counts();
    rl_obs.start_test(n_sr);
    t0  = $time;
    seq_done = 0;
    fork
      begin
        seq.start(env.agt.sqr);
        seq_done = 1;
      end
      begin
        // rare-bin snapshot once the observer has processed the last
        // start-reset sample (the reward window starts here)
        wait (rl_obs.sr_done || seq_done);
        rb_snap = rb_counts();
      end
    join
    if (!rl_obs.sr_done)
      `uvm_fatal("RLOBS", $sformatf("test %0d: sequence finished before the observer saw its %0d start-reset samples",
                                    t, n_sr))
    repeat (MON_EXTRA) @(vif.drv_cb);   // let the monitor sample the last idle item
    rl_obs.end_test();
    t1  = $time;
    rb_now = rb_counts();

    // rare bins (note section 2.2): per-test hits after the start reset
    new_rb = 0;
    s_r    = 0.0;
    for (int i = 0; i < NUM_RB; i++) begin
      h[i]     = (rb_now[i]  - rb_snap[i]) > 0;
      sr_rb[i] = (rb_snap[i] - rb_pre[i])  > 0;
      if (h[i] && rb_tests[i] == 0) new_rb++;
      if (h[i] && rew_mask[i]) s_r += 1.0 / $sqrt(1.0 + real'(rb_tests[i]));
    end
    d_r = (n_rew == 0) ? 0.0 : s_r / real'(n_rew);
    for (int i = 0; i < NUM_RB; i++) if (h[i]) rb_tests[i]++;
    d_c = rl_obs.t_dC;

    // detectors (note section 2.3): D uses BB detectors only
    d_sb_data = env.scb.failed_mismatch_count - sb_data0;
    d_sb_flag = env.scb.flag_mismatch_count   - sb_flag0;
    d_sb_hold = env.scb.hold_mismatch_count   - sb_hold0;
    d_sva_bb  = fifo_sva_stats::bb_events     - sva_bb0;
    d_sva_gb  = fifo_sva_stats::gb_events     - sva_gb0;
    d_bit     = (d_sb_data + d_sb_flag + d_sb_hold + d_sva_bb) > 0;

    // cost (note section 2.4)
    len_nom = num_txn + n_sr + seq.tail_idle + MON_EXTRA;
    cost    = real'(rl_obs.t_cycles) / real'(len_nom);
    if (cost > 1.0) cost = 1.0;

    hit = (rl_obs.t_rb01_events > 0);
    if (reward_s == "binary") begin
      reward = hit ? 1.0 : 0.0;
    end else if (reward_s == "graded") begin
      capped = (rl_obs.t_max_wfull_run >= fifo_rl_observer::RB01_LEN) ?
               fifo_rl_observer::RB01_LEN : rl_obs.t_max_wfull_run;
      reward = real'(capped) / real'(fifo_rl_observer::RB01_LEN);
    end else begin   // v02 (note section 2.5)
      reward = (w_c * d_c + w_r * d_r + w_d * real'(d_bit)) / w_norm - w_cost * cost;
      if (reward < 0.0) reward = 0.0;
      if (reward > 1.0) reward = 1.0;
    end

    if (v02_trace)
      `uvm_info("RLV02TRACE", $sformatf("test=%0d arm=%0d pre=%0d obs=%s sr_rb=%s dC=%.6f dR=%.6f",
                t, arm, rl_obs.t_pre, rl_obs.hit_mask_str(), rb_mask_str(sr_rb), d_c, d_r), UVM_LOW)

    agent.update(arm, reward);

    if (hit) begin
      n_hit_tests++;
      if (first_hit_test < 0) first_hit_test = t;
    end
    n_done++;

    vals = '{
      run_id,
      policy_s, method_version, policy_params,
      git_commit, sim_version, prereg_hash,
      dut_id,
      "BB",                               // observability_setting
      $sformatf("%0d", seed_tag),
      $sformatf("%0d", t),
      $sformatf("%0d", arm),
      arm_names[arm],
      k.vec2str(),
      reward_s,
      $sformatf("%.6f", reward),
      $sformatf("%.6f", d_c),
      $sformatf("%.6f", d_r),
      $sformatf("%0d", d_bit),
      $sformatf("%.6f", cost),
      "NA",                               // reward_dS
      $sformatf("%0d", new_rb),
      rb_mask_str(h),
      $sformatf("%0d", rl_obs.t_new_bins),
      $sformatf("%0d", rl_obs.total_bins_hit),
      $sformatf("%0d", fifo_rl_observer::NUM_BINS),
      $sformatf("%0d", rl_obs.t_rb01_events),
      $sformatf("%0d", hit),
      (rl_obs.t_rb01_first_cycle < 0) ? "NA" : $sformatf("%0d", rl_obs.t_rb01_first_cycle),
      $sformatf("%0d", rl_obs.t_max_wfull_run),
      $sformatf("%0d", rl_obs.t_resets),
      $sformatf("%0d", seq.n_reset_injected),
      $sformatf("%0d", seq.n_replayed_bursts),
      $sformatf("%0d", d_sb_data),
      $sformatf("%0d", d_sb_flag),
      $sformatf("%0d", d_sb_hold),
      $sformatf("%0d", d_sva_bb),
      $sformatf("%0d", d_sva_gb),
      $sformatf("%0d", d_bit),            // detector_event
      $sformatf("%0d", agent_seed),
      $sformatf("%0d", seq.stim_seed),
      $sformatf("%08h", seq.stim_hash),
      $sformatf("%0d", rl_obs.t_cycles),
      $sformatf("%0d", t0),               // test_start_ns
      $sformatf("%0d", t1 - t0),          // package timeunit = 1ns (-timescale 1ns/1ps)
      (stop_on_hit && hit) ? "stop_on_hit" : "ok"
    };
    logger.write_row(vals);

    `uvm_info(get_type_name(), $sformatf("test %0d arm=%0d(%s) reward=%.3f rb01=%0d new_bins=%0d cycles=%0d",
              t, arm, arm_names[arm], reward, rl_obs.t_rb01_events,
              rl_obs.t_new_bins, rl_obs.t_cycles), UVM_MEDIUM)

    stop = stop_on_hit && hit;
  endtask

  // Mix two 32-bit numbers into one seed (MurmurHash3 finaliser, fmix32).
  // Consecutive inputs (t, t+1) give very different seeds.
  static function int unsigned mix32(int unsigned a, int unsigned b);
    bit [31:0] h;
    h = a ^ (b * 32'h9E37_79B9);
    h = h ^ (h >> 16);
    h = h * 32'h85EB_CA6B;
    h = h ^ (h >> 13);
    h = h * 32'hC2B2_AE35;
    h = h ^ (h >> 16);
    return h;
  endfunction
endclass : fifo_rl_loop_test
