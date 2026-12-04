// =============================================================================
// LỊCH SỬ THAY ĐỔI (mới nhất ở trên)
// 2026-12-03: Gộp W-09 (PR #11) với RL-11: thứ tự cột CSV là ... det_sb_hold,
//             det_sva_bb, det_sva_gb, agent_seed, stim_seed, stim_hash, cycles ...
// 2026-12-03: W-09: thêm cột det_sva_bb, det_sva_gb (số SỰ KIỆN lỗi SVA trong test,
//             nhóm interface và nhóm nội bộ, từ fifo_sva_stats) sau det_sb_hold.
// 2026-12-03: RL-11 (E-1, common random numbers). Hai luồng số ngẫu nhiên
//             tách nhau: agent (rl_bandit.seed_rng) và stimulus (mỗi test t
//             một seed riêng stim_seed_t = mix(stim_seed, t), gán vào
//             fifo_knob_seq). Hai policy chạy cùng seed nhận CÙNG stimulus ở
//             test t nếu chọn cùng tay. +RL_AGENT_SEED, +RL_STIM_SEED (mặc định
//             = +RL_SEED). Cột mới: agent_seed, stim_seed, stim_hash.
//             method_version rl-loop-v0.3 (chuỗi số ngẫu nhiên khác v0.2, nên
//             kết quả RB-01 khác các lần chạy trước).
// 2026-12-03: RL-08/RL-09 (P-4). Cột provenance trong mỗi dòng CSV:
//             git_commit, simulator_version, prereg_hash (lấy từ plusarg do
//             run_rl.do / Makefile truyền vào, NA nếu thiếu), policy_params
//             (c, eps, tay cố định thực sự dùng). run_id lấy từ +RL_RUN_ID (duy
//             nhất mỗi lần chạy); dut_id lấy từ +RL_DUT_ID (trước đây ghi cứng
//             "sync_fifo_clean" kể cả khi chạy DUT có lỗi). +RL_TESTS và
//             +RL_TXN bắt buộc: giá trị mặc định nằm ở config/rl.cfg, không
//             còn mặc định riêng trong file này. method_version rl-loop-v0.2.
// 2026-11-25: Scoreboard của PR #1 được dùng lại: det_sb_data/flag/hold lấy từ
//             env.scb.failed/flag/hold_mismatch_count (không còn NA).
// 2026-11-16: Theo testbench viết tay mới: env.agt.sqr / env.scb; rl_obs và vif
//             do test này tự tạo/lấy (fifo_env và fifo_base_test không còn giữ).
// 2026-10-13: Tạo mới. fifo_rl_loop_test: chạy B test liên tiếp trong MỘT lần
//             mô phỏng; giữa các test agent (rl_bandit) chọn preset knob A0..A9,
//             nhận reward giả từ RB-01, ghi một dòng CSV mỗi test.
//             Chính sách: fixed (B0 = A0), random (B1), ucb1, egreedy.
// =============================================================================
//
// Plusarg (mặc định trong ngoặc):
//   +RL_POLICY=fixed|random|ucb1|egreedy   (ucb1)
//   +RL_TESTS=<B>                          (bắt buộc) số test trong lần mô phỏng
//   +RL_TXN=<N>                            (bắt buộc) giao dịch mỗi test
//        B, N và các tham số dưới đây mặc định ở config/rl.cfg; run_rl.do và
//        Makefile gốc truyền vào. Chạy vsim tay mà thiếu B hoặc N thì dừng.
//   +RL_REWARD=binary|graded               (binary)
//        binary : 1 nếu test có >=1 sự kiện RB-01, ngược lại 0
//        graded : min(max_chuoi_ghi_khi_day, 3) / 3   (cùng định nghĩa RB-01,
//                 không có trọng số nào để chỉnh)
//   +RL_FIXED_ARM=<k>                      (0)     tay dùng cho policy=fixed
//   +RL_UCB_C=<real>                       (1.0)
//   +RL_EPS=<real>                         (0.1)
//   +RL_SEED=<int>                         (0)     seed gốc; ghi vào CSV
//   +RL_AGENT_SEED=<int>                   (RL_SEED) luồng RNG của agent
//   +RL_STIM_SEED=<int>                    (RL_SEED) luồng RNG của stimulus;
//        test t dùng seed mix(RL_STIM_SEED, t) (cột stim_seed), nên chạy lại
//        đúng một test được. Item A0 (legacy) vẫn qua UVM reseed theo -sv_seed
//        trước khi bị srandom lại từ luồng stimulus.
//   +RL_CSV=<path>                         (rl_<policy>_<reward>_s<seed>.csv)
//   +RL_RUN_ID=<id>                        (<policy>_<reward>_s<seed>)
//   +RL_GIT_COMMIT=<hash>[-dirty]          (NA)    provenance, chỉ để ghi CSV
//   +RL_SIM_VERSION=<questa-ver-os>        (NA)
//   +RL_PREREG_HASH=<hash>                 (NA)    có sau G0
//   +RL_DUT_ID=<id>                        (sync_fifo_clean)
//   +RL_STOP_ON_HIT                        dừng ở test đầu tiên chạm RB-01
//
// Cuối mô phỏng in một dòng "RL_SUMMARY ..." để script grep nhanh.

class fifo_rl_loop_test extends fifo_base_test;
  `uvm_component_utils(fifo_rl_loop_test)

  // cấu hình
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
  bit          stop_on_hit = 0;

  string       method_version = "rl-loop-v0.3";
  string       dut_id         = "sync_fifo_clean";
  string       run_id         = "";
  string       git_commit     = "NA";
  string       sim_version    = "NA";
  string       prereg_hash    = "NA";
  string       policy_params  = "";

  rl_bandit        agent;
  fifo_rl_observer rl_obs;   // thống kê theo từng test cho vòng lặp RL
  virtual fifo_if  vif;
  rl_csv_logger logger;
  string        arm_names[$];

  // kết quả tổng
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
      `uvm_fatal("RLCFG", "Thiếu +RL_TESTS hoặc +RL_TXN. Chạy qua run_rl.do hoặc make rl (mặc định ở config/rl.cfg).")
    void'($value$plusargs("RL_FIXED_ARM=%d", fixed_arm));
    void'($value$plusargs("RL_SEED=%d",      seed_tag));
    agent_seed = seed_tag;
    stim_seed  = seed_tag;
    void'($value$plusargs("RL_AGENT_SEED=%d", agent_seed));
    void'($value$plusargs("RL_STIM_SEED=%d",  stim_seed));
    void'($value$plusargs("RL_UCB_C=%f",     ucb_c));
    void'($value$plusargs("RL_EPS=%f",       eps));
    void'($value$plusargs("RL_RUN_ID=%s",    run_id));
    void'($value$plusargs("RL_GIT_COMMIT=%s",  git_commit));
    void'($value$plusargs("RL_SIM_VERSION=%s", sim_version));
    void'($value$plusargs("RL_PREREG_HASH=%s", prereg_hash));
    void'($value$plusargs("RL_DUT_ID=%s",      dut_id));
    stop_on_hit = $test$plusargs("RL_STOP_ON_HIT");

    if (reward_s != "binary" && reward_s != "graded")
      `uvm_fatal("RLCFG", {"RL_REWARD không hợp lệ: ", reward_s, " (binary|graded)"})
    if (fixed_arm >= fifo_knobs::NUM_PRESETS)
      `uvm_fatal("RLCFG", $sformatf("RL_FIXED_ARM=%0d ngoài khoảng 0..%0d", fixed_arm, fifo_knobs::NUM_PRESETS-1))
    if (csv_path == "")
      csv_path = $sformatf("rl_%s_%s_s%0d.csv", policy_s, reward_s, seed_tag);
    if (run_id == "")
      run_id = $sformatf("%s_%s_s%0d", policy_s, reward_s, seed_tag);
    // dấu ";" thay dấu "," để không vỡ cột CSV
    policy_params = $sformatf("c=%.4g;eps=%.4g;fixed_arm=%0d", ucb_c, eps, fixed_arm);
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
    agent.seed_rng(mix32(agent_seed, 32'hA6E9_7C15));   // luồng riêng của agent
    agent.configure(rl_bandit::parse_policy(policy_s), fifo_knobs::NUM_PRESETS);
    agent.fixed_arm = fixed_arm;
    agent.ucb_c     = ucb_c;
    agent.epsilon   = eps;

    cols = '{"run_id", "method", "method_version", "policy_params",
             "git_commit", "simulator_version", "prereg_hash",
             "dut_id", "seed", "test_id",
             "action_id", "arm_name", "knob_vector", "reward_mode", "reward_total",
             "new_coverage_bins", "total_bins_hit", "num_bins",
             "detector_event", "rb01_hit", "rb01_first_cycle", "max_wfull_run",
             "resets_seen", "resets_injected", "replayed_bursts",
             "det_sb_data", "det_sb_flag", "det_sb_hold",
             "det_sva_bb", "det_sva_gb",
             "agent_seed", "stim_seed", "stim_hash",
             "cycles", "sim_time_ns", "exit_reason"};
    logger = new();
    if (!logger.open(csv_path, cols))
      `uvm_fatal("RLCSV", {"Không mở được file CSV: ", csv_path, " (thư mục có tồn tại không?)"})

    `uvm_info(get_type_name(), $sformatf(
      "RL loop: policy=%s reward=%s B=%0d N=%0d seed_tag=%0d csv=%s",
      policy_s, reward_s, num_tests, num_txn, seed_tag, csv_path), UVM_LOW)
    `uvm_info(get_type_name(), $sformatf(
      "RL provenance: run_id=%s git=%s sim=%s prereg=%s dut=%s params=%s agent_seed=%0d stim_seed=%0d",
      run_id, git_commit, sim_version, prereg_hash, dut_id, policy_params, agent_seed, stim_seed), UVM_LOW)

    // chờ reset ban đầu của driver xong
    wait (vif.rst_n === 1'b1);
    repeat (2) @(vif.drv_cb);       // đồng bộ theo drv_cb (cùng sự kiện driver chờ), tránh mất item đầu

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

  // Một test: chọn tay -> chạy sequence -> đo -> reward -> update -> ghi CSV.
  // stop = 1 nếu cần dừng vòng lặp.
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

    arm = agent.select_arm();
    k   = fifo_knobs::preset(arm);
    k.num_txn = num_txn;

    sb_data0 = env.scb.failed_mismatch_count;
    sb_flag0 = env.scb.flag_mismatch_count;
    sb_hold0 = env.scb.hold_mismatch_count;
    sva_bb0  = fifo_sva_stats::bb_events;
    sva_gb0  = fifo_sva_stats::gb_events;

    rl_obs.start_test();
    t0  = $time;
    seq = fifo_knob_seq::type_id::create($sformatf("knob_seq_%0d", t));
    seq.knobs = k;
    seq.use_stim_seed = 1;
    seq.stim_seed     = mix32(stim_seed ^ 32'h5EED_51A1, t);
    seq.start(env.agt.sqr);
    repeat (2) @(vif.drv_cb);       // monitor lấy mẫu xong item idle cuối
    rl_obs.end_test();
    t1  = $time;

    hit = (rl_obs.t_rb01_events > 0);
    if (reward_s == "binary") begin
      reward = hit ? 1.0 : 0.0;
    end else begin
      capped = (rl_obs.t_max_wfull_run >= fifo_rl_observer::RB01_LEN) ?
               fifo_rl_observer::RB01_LEN : rl_obs.t_max_wfull_run;
      reward = real'(capped) / real'(fifo_rl_observer::RB01_LEN);
    end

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
      $sformatf("%0d", seed_tag),
      $sformatf("%0d", t),
      $sformatf("%0d", arm),
      arm_names[arm],
      k.vec2str(),
      reward_s,
      $sformatf("%.4f", reward),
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
      $sformatf("%0d", env.scb.failed_mismatch_count - sb_data0),
      $sformatf("%0d", env.scb.flag_mismatch_count   - sb_flag0),
      $sformatf("%0d", env.scb.hold_mismatch_count   - sb_hold0),
      $sformatf("%0d", fifo_sva_stats::bb_events     - sva_bb0),
      $sformatf("%0d", fifo_sva_stats::gb_events     - sva_gb0),
      $sformatf("%0d", agent_seed),
      $sformatf("%0d", seq.stim_seed),
      $sformatf("%08h", seq.stim_hash),
      $sformatf("%0d", rl_obs.t_cycles),
      $sformatf("%0d", t1 - t0),          // timeunit của package = 1ns (-timescale 1ns/1ps)
      (stop_on_hit && hit) ? "stop_on_hit" : "ok"
    };
    logger.write_row(vals);

    `uvm_info(get_type_name(), $sformatf("test %0d arm=%0d(%s) reward=%.3f rb01=%0d new_bins=%0d cycles=%0d",
              t, arm, arm_names[arm], reward, rl_obs.t_rb01_events,
              rl_obs.t_new_bins, rl_obs.t_cycles), UVM_MEDIUM)

    stop = stop_on_hit && hit;
  endtask

  // Trộn 2 số 32 bit thành một seed (bộ trộn cuối của MurmurHash3, fmix32).
  // Seed liền nhau (t, t+1) cho seed khác hẳn nhau.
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
