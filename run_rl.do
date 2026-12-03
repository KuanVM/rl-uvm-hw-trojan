# =============================================================================
# LỊCH SỬ THAY ĐỔI (mới nhất ở trên)
# 2026-12-03: RL-08/RL-09 (P-4, E-4).
#             - Đọc mặc định từ config/rl.cfg (nguồn cấu hình duy nhất, Makefile
#               gốc đọc cùng file). Tên biến đổi sang RL_*; tên cũ POLICIES,
#               SEEDS, TESTS, TXN, REWARD, WATCHDOG_NS, OUTDIR vẫn nhận.
#             - Truyền provenance vào mỗi dòng CSV: +RL_RUN_ID (duy nhất, có
#               thời điểm chạy), +RL_GIT_COMMIT (thêm "-dirty" nếu rtl/ uvm/
#               scripts/ config/ run_rl.do Makefile có thay đổi chưa commit),
#               +RL_SIM_VERSION (questa-<phiên bản>-<hệ điều hành>),
#               +RL_PREREG_HASH, +RL_DUT_ID, +RL_UCB_C, +RL_EPS, +RL_FIXED_ARM.
#             - Ghi <RL_DIR>/runs.csv: một dòng mỗi lần chạy, có thời gian thực
#               nạp thiết kế (load_wall_s) và chạy (run_wall_s), trạng thái
#               (ok / fatal / no_summary) để đếm riêng lỗi hạ tầng.
#             - RL_DIR, RL_RTL, RL_DEFINES cấu hình được: chạy thử hoặc chạy DUT
#               có lỗi không cần sửa file này, và không ghi đè results/rl.
# 2026-11-25: Dùng top chung tb_top (có bind SVA fifo_assertions) thay cho
#             fifo_top (W-06, ISSUE-014): biên dịch thêm fifo_assertions.sv,
#             vopt work.tb_top -o tb_top_opt. Thêm biến WATCHDOG_NS (mặc định
#             100000000 ns = 100 ms) truyền vào +WATCHDOG_NS, vì tb_top mặc định
#             chỉ 1 ms. Lỗi SVA ($error) hiện là dòng "** Error" trong log;
#             CSV chưa có cột đếm (để W-09).
# 2026-10-24: Tạo mới. Thay cho "make rl" / "make rl_sweep" trên Windows:
#             biên dịch + vopt MỘT lần, rồi chạy fifo_rl_loop_test cho mọi
#             policy x seed; mỗi lần chạy ghi CSV + log vào results/rl/.
# =============================================================================
#
# Chạy từ THƯ MỤC GỐC của repo, chế độ batch. Mặc định lấy từ config/rl.cfg.
#   Mặc định (fixed, random, ucb1  x  seed 1..10, B=200 test, N=40 txn):
#     vsim -c -do run_rl.do
#   Chạy thử 1 lần, ghi ra thư mục riêng (không đè results/rl):
#     vsim -c -do "set RL_POLICIES ucb1; set RL_SEEDS 1; set RL_TESTS 20; set RL_DIR results/smoke; do run_rl.do"
#   DUT có lỗi bơm vào:
#     vsim -c -do "set RL_RTL rtl/sync_fifo.sv; set RL_DEFINES BUG_FULL_EARLY; set RL_DIR results/rl_bug; do run_rl.do"
#   Đổi tham số:
#     vsim -c -do "set RL_POLICIES {random ucb1}; set RL_SEEDS {1 2 3}; set RL_TESTS 500; set RL_REWARD graded; do run_rl.do"
# Kết quả: <RL_DIR>/rl_<policy>_<reward>_s<seed>.csv và .log, <RL_DIR>/runs.csv
# Tổng hợp: python scripts/rl_summary.py <RL_DIR>

# --- tên biến cũ (trước 2026-12-03) vẫn dùng được ---
foreach {old new} {POLICIES RL_POLICIES SEEDS RL_SEEDS TESTS RL_TESTS TXN RL_TXN
                   REWARD RL_REWARD WATCHDOG_NS RL_WATCHDOG_NS OUTDIR RL_DIR} {
  if {[info exists $old] && ![info exists $new]} {set $new [set $old]}
}

# --- mặc định từ config/rl.cfg; biến đã "set" trước "do run_rl.do" được giữ ---
proc rl_read_cfg {path} {
  if {[catch {open $path r} f]} {error "Không mở được $path: $f"}
  fconfigure $f -encoding utf-8
  while {[gets $f line] >= 0} {
    if {[regexp {^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\?=(.*)$} $line -> k v]} {
      upvar #0 $k var
      if {![info exists var]} {set var [string trim $v]}
    }
  }
  close $f
}
rl_read_cfg config/rl.cfg

# --- provenance ---
proc rl_git_commit {} {
  if {[catch {exec -ignorestderr git rev-parse --short=12 HEAD} c]} {
    echo "CẢNH BÁO: không gọi được git (git có trong PATH không?); git_commit = NA"
    return NA
  }
  set dirty ""
  if {![catch {exec -ignorestderr git status --porcelain --untracked-files=no -- \
                 rtl uvm scripts config run_rl.do Makefile} s]} {
    if {[string trim $s] ne ""} {set dirty "-dirty"}
  }
  return "[string trim $c]$dirty"
}
proc rl_sim_version {} {
  global tcl_platform
  set ver NA
  if {![catch {exec vlog -version} v]} {regexp {vlog\s+(\S+)} $v -> ver}
  if {$tcl_platform(platform) eq "windows"} {set os windows} \
  else {set os [string tolower $tcl_platform(os)]}
  return "questa-$ver-$os"
}
# "Đạt" nếu log có báo cáo UVM với UVM_FATAL = 0
proc rl_run_status {logpath} {
  if {[catch {open $logpath r} f]} {return no_log}
  set txt [read $f]
  close $f
  if {![regexp {UVM_FATAL :\s*(\d+)} $txt -> nf]} {return no_summary}
  if {$nf > 0} {return fatal}
  return ok
}

set GIT_COMMIT  [rl_git_commit]
set SIM_VERSION [rl_sim_version]
set DUT_ID      [file rootname [file tail $RL_RTL]]
foreach d $RL_DEFINES {append DUT_ID "+$d"}
set STAMP       [clock format [clock seconds] -format %Y%m%d-%H%M%S]
echo "RL config: policies={$RL_POLICIES} seeds={$RL_SEEDS} B=$RL_TESTS N=$RL_TXN reward=$RL_REWARD c=$RL_UCB_C eps=$RL_EPS dut=$DUT_ID dir=$RL_DIR"
echo "Provenance: git=$GIT_COMMIT sim=$SIM_VERSION prereg=$RL_PREREG_HASH"

# --- biên dịch + tối ưu một lần (không +acc: không cần xem sóng, chạy nhanh hơn) ---
set DEFS {}
foreach d $RL_DEFINES {lappend DEFS +define+$d}
if {[file exists work]} {file delete -force work}
vlib work
vmap work work
vlog -sv -timescale 1ns/1ps +incdir+uvm/fifo_uvm {*}$DEFS \
  $RL_RTL \
  uvm/fifo_uvm/fifo_if.sv \
  uvm/fifo_uvm/fifo_pkg.sv \
  uvm/fifo_uvm/fifo_assertions.sv \
  uvm/fifo_uvm/tb_top.sv
vopt work.tb_top -o tb_top_opt

file mkdir $RL_DIR
set RUNS_CSV $RL_DIR/runs.csv
if {![file exists $RUNS_CSV]} {
  set f [open $RUNS_CSV w]
  puts $f "run_id,git_commit,simulator_version,prereg_hash,dut_id,policy,reward,seed,tests,txn,ucb_c,eps,watchdog_ns,load_wall_s,run_wall_s,status,csv_path"
  close $f
}

# --- vòng lặp policy x seed ---
foreach p $RL_POLICIES {
  foreach s $RL_SEEDS {
    set tag    rl_${p}_${RL_REWARD}_s${s}
    set run_id ${tag}_${STAMP}
    echo "===== RUN $tag ($run_id) ====="
    set t0 [clock milliseconds]
    vsim -c -sv_seed $s -onfinish stop -l $RL_DIR/$tag.log \
      +UVM_TESTNAME=fifo_rl_loop_test +UVM_VERBOSITY=UVM_LOW +UVM_NO_RELNOTES +NODUMP \
      +WATCHDOG_NS=$RL_WATCHDOG_NS \
      +RL_POLICY=$p +RL_REWARD=$RL_REWARD +RL_TESTS=$RL_TESTS +RL_TXN=$RL_TXN +RL_SEED=$s \
      +RL_UCB_C=$RL_UCB_C +RL_EPS=$RL_EPS +RL_FIXED_ARM=$RL_FIXED_ARM \
      +RL_RUN_ID=$run_id +RL_GIT_COMMIT=$GIT_COMMIT +RL_SIM_VERSION=$SIM_VERSION \
      +RL_PREREG_HASH=$RL_PREREG_HASH +RL_DUT_ID=$DUT_ID \
      +RL_CSV=$RL_DIR/$tag.csv \
      work.tb_top_opt
    set t1 [clock milliseconds]
    run -all
    set t2 [clock milliseconds]
    quit -sim
    set status [rl_run_status $RL_DIR/$tag.log]
    set f [open $RUNS_CSV a]
    puts $f [join [list $run_id $GIT_COMMIT $SIM_VERSION $RL_PREREG_HASH $DUT_ID $p $RL_REWARD $s \
                        $RL_TESTS $RL_TXN $RL_UCB_C $RL_EPS $RL_WATCHDOG_NS \
                        [format %.3f [expr {($t1 - $t0) / 1000.0}]] \
                        [format %.3f [expr {($t2 - $t1) / 1000.0}]] \
                        $status $RL_DIR/$tag.csv] ,]
    close $f
    if {$status ne "ok"} {echo "CẢNH BÁO: $run_id kết thúc với trạng thái $status"}
  }
}

echo "===== XONG. Tổng hợp: python scripts/rl_summary.py $RL_DIR ====="
if {[batch_mode]} {quit -f}
