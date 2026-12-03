# =============================================================================
# LỊCH SỬ THAY ĐỔI (mới nhất ở trên)
# 2026-12-03: RL-08/RL-09 (P-4, E-4). Mặc định của vòng lặp RL đọc từ
#             config/rl.cfg (include; run_rl.do đọc cùng file), bỏ các mặc
#             định riêng (B=100, N=200) khác run_rl.do. Tên cũ SEEDS, POLICIES,
#             WATCHDOG_NS vẫn dùng được. RTL_SRC = $(RL_RTL), thêm
#             +define+ từ RL_DEFINES. rl_run truyền provenance (+RL_RUN_ID,
#             +RL_GIT_COMMIT có "-dirty", +RL_SIM_VERSION, +RL_PREREG_HASH,
#             +RL_DUT_ID, +RL_UCB_C, +RL_EPS, +RL_FIXED_ARM), chạy với
#             -onfinish stop, đo thời gian nạp/chạy và ghi một dòng vào
#             $(RL_DIR)/runs.csv (cùng định dạng với run_rl.do).
# 2026-11-25: TOP = tb_top (top chung có SVA, W-06, ISSUE-014) thay cho fifo_top.
#             Biên dịch fifo_assertions.sv (bind vào DUT trong tb_top) thay cho
#             fifo_sva.sv (trước đây được biên dịch nhưng không bind ở đâu, nên
#             luồng RL không có assertion nào chạy, ISSUE-008).
#             rl_run truyền +WATCHDOG_NS=$(WATCHDOG_NS) (mặc định 100 ms) vì
#             tb_top mặc định chỉ 1 ms.
# 2026-10-13: Sửa plusarg có khoảng trắng/tab trước dấu "=" (Questa nhận thành
#             2 đối số riêng). Seed dùng -sv_seed (Questa) thay +ntb_random_seed
#             (cú pháp VCS, Questa bỏ qua); SEED mặc định 1. Thêm PLUSARGS tự do.
#             Thêm target rl / rl_run (vòng lặp RL một seed) và rl_sweep (nhiều
#             policy x nhiều seed), ghi CSV + log vào results/rl/, tắt VCD.
# =============================================================================
# FIFO UVM TESTBENCH - Makefile
# Tool: Questa

# -- PATHS --
RTL_DIR   = ./rtl
UVM_DIR   = ./uvm/fifo_uvm
TOP       = tb_top

# -- RL loop defaults: config/rl.cfg is the single source (run_rl.do reads it too) --
include config/rl.cfg

# -- Src files --
RTL_SRC   = $(RL_RTL)
UVM_SRC   = $(UVM_DIR)/fifo_if.sv \
            $(UVM_DIR)/fifo_pkg.sv \
            $(UVM_DIR)/fifo_assertions.sv \
            $(UVM_DIR)/$(TOP).sv

# -- Sim settings --
VLOG      = vlog
VSIM      = vsim
VLOG_OPTS = -sv +acc -timescale 1ns/1ps +incdir+$(UVM_DIR) $(addprefix +define+,$(RL_DEFINES))
VSIM_OPTS = -c -do "run -all; quit -f"

# -- Default test --
TEST      ?= fifo_test_random
SEED      ?= 1
VERBOSITY ?= UVM_MEDIUM
PLUSARGS  ?=

# -- RL loop (values from config/rl.cfg; old names kept as aliases) --
SEEDS       ?= $(RL_SEEDS)
POLICIES    ?= $(RL_POLICIES)
WATCHDOG_NS ?= $(RL_WATCHDOG_NS)
RL_POLICY   ?= $(RL_SINGLE_POLICY)
RL_TAG       = rl_$(RL_POLICY)_$(RL_REWARD)_s$(SEED)

# -- RL provenance (P-4) --
empty       :=
space       := $(empty) $(empty)
STAMP       ?= $(shell date +%Y%m%d-%H%M%S)
GIT_COMMIT  := $(or $(shell git rev-parse --short=12 HEAD 2>/dev/null),NA)
GIT_DIRTY   := $(shell git status --porcelain --untracked-files=no -- rtl uvm scripts config run_rl.do Makefile 2>/dev/null)
GIT_REV     := $(GIT_COMMIT)$(if $(GIT_DIRTY),-dirty)
VLOG_VER    := $(or $(shell $(VLOG) -version 2>/dev/null | awk '{for(i=1;i<NF;i++) if($$i=="vlog"){print $$(i+1); exit}}'),NA)
SIM_VERSION := questa-$(VLOG_VER)-$(shell uname -s | tr A-Z a-z)
DUT_ID      := $(basename $(notdir $(RL_RTL)))$(subst $(space),,$(foreach d,$(RL_DEFINES),+$(d)))
RL_RUN_ID    = $(RL_TAG)_$(STAMP)
RUNS_HDR     = run_id,git_commit,simulator_version,prereg_hash,dut_id,policy,reward,seed,tests,txn,ucb_c,eps,watchdog_ns,load_wall_s,run_wall_s,status,csv_path

#_____________________________________
# -- Targets --
# compile only
compile:
	vlib work
	vmap work work
	$(VLOG) $(VLOG_OPTS) $(RTL_SRC) $(UVM_SRC)

# compile + simulate
sim: compile
	$(VSIM) $(VSIM_OPTS) -sv_seed $(SEED) \
	  +UVM_TESTNAME=$(TEST) \
	  +UVM_VERBOSITY=$(VERBOSITY) \
	  $(PLUSARGS) \
	  work.$(TOP)

wave: compile
	$(VSIM) -sv_seed $(SEED) -do "add wave -r /*; run -all" \
	  +UVM_TESTNAME=$(TEST) \
	  +UVM_VERBOSITY=$(VERBOSITY) \
	  $(PLUSARGS) \
	  work.$(TOP)

# quick smoke test
smoke: TEST = fifo_test_random
smoke: sim

# RL loop: B test trong MỘT lần mô phỏng, một seed
#   make rl RL_POLICY=ucb1 SEED=3 RL_TESTS=1000
#   make rl RL_RTL=rtl/sync_fifo.sv RL_DEFINES=BUG_FULL_EARLY RL_DIR=results/rl_bug
rl: compile rl_run

# chạy không biên dịch lại (dùng trong rl_sweep). Thời gian nạp/chạy đo bằng
# Tcl trong vsim (giống run_rl.do), ghi một dòng vào $(RL_DIR)/runs.csv.
rl_run:
	@mkdir -p $(RL_DIR)
	@[ -f $(RL_DIR)/runs.csv ] || echo "$(RUNS_HDR)" > $(RL_DIR)/runs.csv
	@echo "===== RUN $(RL_RUN_ID) (git=$(GIT_REV) sim=$(SIM_VERSION) dut=$(DUT_ID)) ====="
	@t0=$$(date +%s%3N); \
	$(VSIM) -c -onfinish stop -sv_seed $(SEED) -l $(RL_DIR)/$(RL_TAG).log \
	  -do 'set t1 [clock milliseconds]; run -all; set t2 [clock milliseconds]; echo "RL_WALL t1=$$t1 t2=$$t2"; quit -f' \
	  +UVM_TESTNAME=fifo_rl_loop_test \
	  +UVM_VERBOSITY=UVM_LOW \
	  +NODUMP \
	  +WATCHDOG_NS=$(WATCHDOG_NS) \
	  +RL_POLICY=$(RL_POLICY) +RL_REWARD=$(RL_REWARD) \
	  +RL_TESTS=$(RL_TESTS) +RL_TXN=$(RL_TXN) +RL_SEED=$(SEED) \
	  +RL_UCB_C=$(RL_UCB_C) +RL_EPS=$(RL_EPS) +RL_FIXED_ARM=$(RL_FIXED_ARM) \
	  +RL_RUN_ID=$(RL_RUN_ID) +RL_GIT_COMMIT=$(GIT_REV) +RL_SIM_VERSION=$(SIM_VERSION) \
	  +RL_PREREG_HASH=$(RL_PREREG_HASH) +RL_DUT_ID=$(DUT_ID) \
	  +RL_CSV=$(RL_DIR)/$(RL_TAG).csv \
	  $(PLUSARGS) \
	  work.$(TOP); rc=$$?; \
	log=$(RL_DIR)/$(RL_TAG).log; \
	t1=$$(sed -n 's/.*RL_WALL t1=\([0-9]*\) t2=\([0-9]*\).*/\1/p' $$log | tail -1); \
	t2=$$(sed -n 's/.*RL_WALL t1=\([0-9]*\) t2=\([0-9]*\).*/\2/p' $$log | tail -1); \
	if [ -n "$$t1" ]; then \
	  lw=$$(awk -v a=$$t0 -v b=$$t1 'BEGIN{printf "%.3f", (b-a)/1000}'); \
	  rw=$$(awk -v a=$$t1 -v b=$$t2 'BEGIN{printf "%.3f", (b-a)/1000}'); \
	else lw=NA; rw=NA; fi; \
	if grep -qE 'UVM_FATAL :[[:space:]]*0([^0-9]|$$)' $$log 2>/dev/null; then st=ok; \
	elif grep -q 'UVM_FATAL :' $$log 2>/dev/null; then st=fatal; \
	elif [ -f $$log ]; then st=no_summary; else st=no_log; fi; \
	echo "$(RL_RUN_ID),$(GIT_REV),$(SIM_VERSION),$(RL_PREREG_HASH),$(DUT_ID),$(RL_POLICY),$(RL_REWARD),$(SEED),$(RL_TESTS),$(RL_TXN),$(RL_UCB_C),$(RL_EPS),$(WATCHDOG_NS),$$lw,$$rw,$$st,$(RL_DIR)/$(RL_TAG).csv" >> $(RL_DIR)/runs.csv; \
	[ "$$st" = ok ] || echo "CẢNH BÁO: $(RL_RUN_ID) kết thúc với trạng thái $$st"; \
	exit $$rc

# nhiều policy x nhiều seed, biên dịch một lần
#   make rl_sweep POLICIES="random ucb1" SEEDS="1 2 3" RL_REWARD=graded
rl_sweep: compile
	@for p in $(POLICIES); do for s in $(SEEDS); do \
	  $(MAKE) --no-print-directory rl_run RL_POLICY=$$p SEED=$$s STAMP=$(STAMP) || exit 1; \
	done; done
	@grep -h "RL_SUMMARY" $(RL_DIR)/*.log | sed 's/.*RL_SUMMARY/RL_SUMMARY/'

# clean build artifacts
clean:
	rm -rf work transcript vsim.wlf *.vcd *.log

.PHONY: compile sim wave smoke rl rl_run rl_sweep clean
