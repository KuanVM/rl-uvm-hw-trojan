# =============================================================================
# CHANGE LOG (newest first)
# 2026-12-23: RL-04/05: pass RL_TS_SIGMA and RL_DISCOUNT (policies thompson,
#             ducb) from config/rl.cfg.
# 2026-12-23: Pass the reward v0.2 weights and RL_RB_SET from config/rl.cfg.
# 2026-12-11: RL_PREREG_HASH = auto tries python3, then python (in Git Bash
#             on Windows python3 is the Microsoft Store stub), and keeps the
#             output only if it is 16 hex digits (review #21).
# 2026-12-10: G0 (protocol §15, §18). RL_PREREG_HASH = auto (default in
#             config/rl.cfg) is replaced by the output of
#             scripts/prereg_hash.py (NA if python3 is missing). RL_DUT_ID,
#             if set, overrides the DUT id derived from RL_RTL. "-dirty" also
#             checks tools/. Oracle options (RL_EXTRA_SRC, RL_EXTRA_TOPS,
#             RL_ORACLE_DIR) are supported by run_rl.do only, the campaign
#             flow (G0 draft §4).
# 2026-12-04: Comments and printed messages translated to English. No change
#             in targets, variables or behaviour.
# 2026-12-03: RL-08/RL-09 (P-4, E-4). RL loop defaults are read from
#             config/rl.cfg (include; run_rl.do reads the same file); the
#             separate defaults (B=100, N=200) that differed from run_rl.do are
#             removed. Old names SEEDS, POLICIES, WATCHDOG_NS still work.
#             RTL_SRC = $(RL_RTL), plus +define+ from RL_DEFINES. rl_run passes
#             provenance (+RL_RUN_ID, +RL_GIT_COMMIT with "-dirty",
#             +RL_SIM_VERSION, +RL_PREREG_HASH, +RL_DUT_ID, +RL_UCB_C, +RL_EPS,
#             +RL_FIXED_ARM), runs with -onfinish stop, measures load/run time
#             and appends one row to $(RL_DIR)/runs.csv (same format as
#             run_rl.do).
# 2026-11-25: TOP = tb_top (shared top with SVA, W-06, ISSUE-014) instead of
#             fifo_top. Compile fifo_assertions.sv (bound to the DUT in tb_top)
#             instead of fifo_sva.sv (which was compiled but never bound, so
#             the RL flow ran without any assertion, ISSUE-008).
#             rl_run passes +WATCHDOG_NS=$(WATCHDOG_NS) (default 100 ms)
#             because tb_top defaults to 1 ms only.
# 2026-10-13: Fix plusargs with a space/tab before "=" (Questa read them as two
#             separate arguments). Seed uses -sv_seed (Questa) instead of
#             +ntb_random_seed (VCS syntax, ignored by Questa); SEED defaults
#             to 1. Add free-form PLUSARGS. Add targets rl / rl_run (RL loop,
#             one seed) and rl_sweep (several policies x several seeds),
#             writing CSV + log into results/rl/, VCD off.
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
GIT_DIRTY   := $(shell git status --porcelain --untracked-files=no -- rtl uvm scripts config tools run_rl.do Makefile 2>/dev/null)
GIT_REV     := $(GIT_COMMIT)$(if $(GIT_DIRTY),-dirty)
VLOG_VER    := $(or $(shell $(VLOG) -version 2>/dev/null | awk '{for(i=1;i<NF;i++) if($$i=="vlog"){print $$(i+1); exit}}'),NA)
SIM_VERSION := questa-$(VLOG_VER)-$(shell uname -s | tr A-Z a-z)
DUT_ID      := $(or $(RL_DUT_ID),$(basename $(notdir $(RL_RTL)))$(subst $(space),,$(foreach d,$(RL_DEFINES),+$(d))))
ifeq ($(strip $(RL_PREREG_HASH)),auto)
PREREG_HASH_PY = $(shell $(1) scripts/prereg_hash.py 2>/dev/null | grep -E '^[0-9a-f]{16}$$')
override RL_PREREG_HASH := $(or $(call PREREG_HASH_PY,python3),$(call PREREG_HASH_PY,python),NA)
endif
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

# RL loop: B tests in ONE simulation, one seed
#   make rl RL_POLICY=ucb1 SEED=3 RL_TESTS=1000
#   make rl RL_RTL=rtl/sync_fifo.sv RL_DEFINES=BUG_FULL_EARLY RL_DIR=results/rl_bug
rl: compile rl_run

# run without recompiling (used by rl_sweep). Load/run time is measured with
# Tcl inside vsim (as in run_rl.do); appends one row to $(RL_DIR)/runs.csv.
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
	  +RL_TS_SIGMA=$(RL_TS_SIGMA) +RL_DISCOUNT=$(RL_DISCOUNT) \
	  +RL_W_C=$(RL_W_C) +RL_W_R=$(RL_W_R) +RL_W_D=$(RL_W_D) +RL_W_COST=$(RL_W_COST) \
	  $(if $(strip $(RL_W_NORM)),+RL_W_NORM=$(RL_W_NORM)) +RL_RB_SET=$(RL_RB_SET) \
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
	[ "$$st" = ok ] || echo "WARNING: $(RL_RUN_ID) ended with status $$st"; \
	exit $$rc

# several policies x several seeds, compiled once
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
