// =============================================================================
// CHANGE LOG (newest first)
// 2026-12-23: RL-04/05: policies POL_THOMPSON (Gaussian Thompson sampling,
//             ts_sigma) and POL_DUCB (discounted UCB, discount; uses ucb_c).
//             Draws and arithmetic of fixed, random, ucb1, egreedy unchanged.
// 2026-12-04: Comments and messages translated to English. No change in
//             behaviour.
// 2026-12-03: RL-11 (E-1). The agent has its own random number stream:
//             seed_rng(s) creates a separate RNG state; select_arm() and
//             configure() (shuffle of the start-up order) run on that state and
//             then restore the RNG state of the calling thread. So the number
//             of draws made by the agent no longer shifts the stimulus of later
//             tests. Without seed_rng the calling thread's RNG is used as
//             before.
// 2026-10-13: Created. K-armed bandit in pure SystemVerilog (no DPI/Python):
//             policies FIXED (B0), RANDOM (B1), UCB1, EPSILON-GREEDY (backup).
//             Random tie-break; a start-up round plays every arm once in a
//             shuffled order. Independent of the FIFO: reusable for other DUTs
//             and for per-knob bandits (one instance per knob).
// =============================================================================
//
// UCB1 (Auer et al., 2002): choose a = argmax  mean(a) + c * sqrt(2 ln t / n(a)),
// with c = 1 being the original formula. Rewards must lie in [0, 1].
//
// Gaussian Thompson sampling (Agrawal and Goyal, AISTATS 2013; extended here
// with a known sigma, which is a tuning parameter): choose
//   a = argmax  mean(a) + ts_sigma / sqrt(n(a)) * z(a),   z(a) ~ N(0, 1),
// i.e. one draw per arm from N(mean(a), ts_sigma^2 / n(a)), in arm order, on
// every selection. ts_sigma = standard deviation of one reward.
//
// Discounted UCB (Garivier and Moulines, ALT 2011): after every test all d_n
// and d_s are multiplied by d = discount, then the played arm gets d_n += 1 and
// d_s += reward. Choose
//   a = argmax  d_s(a)/d_n(a) + c * sqrt(2 ln(n_tot) / d_n(a)),
//   n_tot = max(1, sum of all d_n).
// c multiplies the same term as in UCB1, so d = 1 is exactly UCB1.
//
// UCB1, epsilon-greedy, Thompson and discounted UCB share the start-up round
// (every arm once, shuffled) and the random tie-break.
// Random numbers: after seed_rng(s), every draw (tie-break, epsilon,
// POL_RANDOM, start-up shuffle, Thompson normals) comes from the agent's own
// stream, fully determined by s. The calling thread's RNG is not changed, so stimulus
// generated afterwards does not depend on how many draws the agent made
// (common random numbers, scope §16.4 E-1).

typedef enum int {POL_FIXED, POL_RANDOM, POL_UCB1, POL_EGREEDY,
                          POL_THOMPSON, POL_DUCB} rl_policy_e;

class rl_bandit extends uvm_object;
  `uvm_object_utils(rl_bandit)

  rl_policy_e  policy    = POL_UCB1;
  int unsigned num_arms  = 1;
  int unsigned fixed_arm = 0;      // used by POL_FIXED
  real         ucb_c     = 1.0;    // exploration coefficient of UCB1 and discounted UCB
  real         epsilon   = 0.1;    // exploration probability of epsilon-greedy
  real         ts_sigma  = 0.01;   // Thompson: standard deviation of one reward
  real         discount  = 0.99;   // discounted UCB: factor per test, 0 < d <= 1

  int unsigned pulls[];
  real         sum_r[];
  int unsigned t_total;            // total number of updates
  real         d_n[];              // discounted UCB: discounted number of pulls
  real         d_s[];              // discounted UCB: discounted sum of rewards
  protected int unsigned init_order[$];  // start-up round (all policies except fixed, random)

  // the agent's own RNG stream (empty = use the calling thread's RNG)
  protected string rng_state  = "";
  protected string rng_caller = "";

  function new(string name = "rl_bandit");
    super.new(name);
  endfunction

  // Create the agent's own RNG stream from seed s. Call before configure().
  function void seed_rng(int unsigned s);
    process p = process::self();
    string  saved = p.get_randstate();
    p.srandom(int'(s));
    rng_state = p.get_randstate();
    p.set_randstate(saved);
  endfunction

  // Switch the calling thread to the agent's RNG stream / give the caller's stream back
  protected function void rng_enter();
    process p;
    if (rng_state == "") return;
    p = process::self();
    rng_caller = p.get_randstate();
    p.set_randstate(rng_state);
  endfunction

  protected function void rng_leave();
    process p;
    if (rng_state == "") return;
    p = process::self();
    rng_state = p.get_randstate();
    p.set_randstate(rng_caller);
  endfunction

  // Call in run_phase (so the RNG is stable per seed); call seed_rng() first
  function void configure(rl_policy_e p, int unsigned k);
    if (k == 0) `uvm_fatal("BANDIT", "num_arms must be > 0")
    policy   = p;
    num_arms = k;
    pulls    = new[k];
    sum_r    = new[k];
    d_n      = new[k];
    d_s      = new[k];
    foreach (pulls[i]) begin
      pulls[i] = 0; sum_r[i] = 0.0;
      d_n[i] = 0.0; d_s[i] = 0.0;
    end
    t_total  = 0;
    init_order.delete();
    for (int i = 0; i < k; i++) init_order.push_back(i);
    rng_enter();
    init_order.shuffle();
    rng_leave();
  endfunction

  static function rl_policy_e parse_policy(string s);
    case (s)
      "fixed"  , "B0" : return POL_FIXED;
      "random" , "B1" : return POL_RANDOM;
      "ucb1"          : return POL_UCB1;
      "egreedy", "eps": return POL_EGREEDY;
      "thompson"      : return POL_THOMPSON;
      "ducb"          : return POL_DUCB;
      default: begin
        `uvm_fatal("BANDIT", {"Invalid RL_POLICY: ", s, " (fixed|random|ucb1|egreedy|thompson|ducb)"})
        return POL_UCB1;
      end
    endcase
  endfunction

  function real mean(int unsigned a);
    return (pulls[a] == 0) ? 0.0 : sum_r[a] / pulls[a];
  endfunction

  function real ucb_index(int unsigned a);
    if (pulls[a] == 0) return 1.0e30;
    return mean(a) + ucb_c * $sqrt(2.0 * $ln(real'(t_total)) / pulls[a]);
  endfunction

  // Discounted UCB index. The division by d_n is safe: >= 1e-9 here.
  function real ducb_index(int unsigned a);
    real n_tot;
    if (d_n[a] < 1.0e-9) return 1.0e30;
    n_tot = 0.0;
    foreach (d_n[i]) n_tot += d_n[i];
    if (n_tot < 1.0) n_tot = 1.0;
    return d_s[a] / d_n[a] + ucb_c * $sqrt(2.0 * $ln(n_tot) / d_n[a]);
  endfunction

  // One uniform draw from the open interval (0, 1), so $ln() of it is finite
  protected function real draw_uniform();
    return (real'($urandom) + 0.5) / 4294967296.0;
  endfunction

  // One N(0, 1) draw (Box-Muller). The second normal is not cached, so every
  // call makes exactly two $urandom draws, u1 before u2.
  protected function real draw_normal();
    real u1, u2;
    u1 = draw_uniform();
    u2 = draw_uniform();
    return $sqrt(-2.0 * $ln(u1)) * $cos(2.0 * 3.14159265358979323846 * u2);
  endfunction

  // Thompson index: one draw from N(mean(a), ts_sigma^2 / n(a)). Draws random
  // numbers: call only between rng_enter() and rng_leave().
  protected function real thompson_index(int unsigned a);
    if (pulls[a] == 0) return 1.0e30;
    return mean(a) + ts_sigma / $sqrt(real'(pulls[a])) * draw_normal();
  endfunction

  // Index maximised by the current policy
  protected function real policy_index(int unsigned a);
    case (policy)
      POL_THOMPSON: return thompson_index(a);
      POL_DUCB    : return ducb_index(a);
      default     : return ucb_index(a);
    endcase
  endfunction

  // ---------------------------------------------------------------------------
  function int unsigned select_arm();
    int unsigned a;
    rng_enter();
    a = select_arm_i();
    rng_leave();
    return a;
  endfunction

  protected function int unsigned select_arm_i();
    case (policy)
      POL_FIXED : return fixed_arm;
      POL_RANDOM: return $urandom_range(num_arms-1, 0);
      default: begin
        // start-up: play every arm once (shuffled order)
        while (init_order.size() > 0) begin
          int unsigned a;
          a = init_order.pop_front();
          if (pulls[a] == 0) return a;
        end
        if (policy == POL_EGREEDY) begin
          if ($urandom_range(999_999, 0) < int'(epsilon * 1_000_000.0))
            return $urandom_range(num_arms-1, 0);
          return argmax(0);
        end
        return argmax(1);
      end
    endcase
  endfunction

  // use_index = 1: argmax of the policy's index (evaluated once per arm, in arm
  // order); 0: argmax of the mean. Ties -> random choice.
  protected function int unsigned argmax(bit use_index);
    int unsigned ties[$];
    real best;
    real v;
    best = -1.0e30;
    for (int a = 0; a < num_arms; a++) begin
      v = use_index ? policy_index(a) : mean(a);
      if (v > best + 1.0e-12) begin
        best = v; ties.delete(); ties.push_back(a);
      end else if (v > best - 1.0e-12) begin
        ties.push_back(a);
      end
    end
    return ties[$urandom_range(ties.size()-1, 0)];
  endfunction

  function void update(int unsigned arm, real reward);
    if (arm >= num_arms) `uvm_fatal("BANDIT", $sformatf("arm %0d out of range", arm))
    pulls[arm]++;
    sum_r[arm] += reward;
    t_total++;
    if (policy == POL_DUCB) begin
      foreach (d_n[i]) begin
        d_n[i] *= discount;
        d_s[i] *= discount;
      end
      d_n[arm] += 1.0;
      d_s[arm] += reward;
    end
  endfunction

  function string stats_str(string arm_names[$]);
    string s;
    s = $sformatf("policy=%s t=%0d", policy.name(), t_total);
    for (int a = 0; a < num_arms; a++) begin
      s = {s, $sformatf("\n  arm %2d %-18s pulls=%4d mean=%.4f", a,
                        (a < arm_names.size()) ? arm_names[a] : "", pulls[a], mean(a))};
      if (policy == POL_DUCB) s = {s, $sformatf(" disc_n=%.2f", d_n[a])};
    end
    return s;
  endfunction
endclass : rl_bandit
