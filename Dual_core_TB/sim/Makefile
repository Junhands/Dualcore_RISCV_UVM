
# =================================================================
# Makefile — Dualcore UVM Testbench with AXI4 VIP Passive Monitor
# =================================================================
# Prerequisites:
#   source ../env.sh   (sets UVM_TB_DIR)
#
# Usage:
#   make compile                          # Compile all
#   make run test_name=demo_test          # Run demo test
#   make all test_name=demo_test          # Compile + Run
#   make gen && make run                  # Generate + Run
#   make clean                            # Clean outputs
#
# Coverage:
#   make coverage                         # Compile + 1 run → top.ucdb
#   make coverage runs=10 num=50          # Compile + N runs, merge → top.ucdb
#   make coverage_accumulate runs=5       # Cộng dồn vào top.ucdb cũ (không xóa)
#   make coverage_report                  # Xuất báo cáo text + HTML
#   make coverage_clean                   # Xóa ucdb + run_*.ucdb
#   vsim -viewcov top.ucdb                # Xem GUI (chạy tay sau make coverage)
# =================================================================

# ---- Test configuration ----
test_name ?= demo_test
tool      ?= DEFAULT
runs      ?= 1
num       ?= 50
TOP        = top
VOPT_TOP   = vopt_top
UCDB       = top.ucdb
VSIM_CMD   = vsim -voptargs="+acc"
VOPT_CMD   = vopt +acc ${TOP} -o ${VOPT_TOP} +designfile

# ---- Tool selection ----
ifeq (${tool},DEFAULT)
	VLOG_CMD = vlog
else
	VLOG_CMD = xrun -c -uvm
endif

# ---- Directory structure ----
DUT_DIR   = $(UVM_TB_DIR)/dut
IF_DIR    = $(UVM_TB_DIR)/inf
TB_DIR    = $(UVM_TB_DIR)/tb
UDF_DIR   = $(TB_DIR)/udf
CFG_DIR   = $(TB_DIR)/cfg
AGT_DIR   = $(TB_DIR)/agt
IMEM_DIR  = $(AGT_DIR)/imem_agt
AXI4_DIR  = $(AGT_DIR)/axi4_agt
CHK_DIR   = $(TB_DIR)/chk
ENV_DIR   = $(TB_DIR)/env
TST_DIR   = $(TB_DIR)/tst

# =================================================================
# Compilation targets (dependency order)
# =================================================================
ifeq (${tool},DEFAULT)
compile: udf dut inf cfg agt_imem agt_axi4 chk env tst top vopt
else
compile: udf dut inf cfg agt_imem agt_axi4 chk env tst top
endif

# 1. Shared types/utilities
udf:
	${VLOG_CMD} +incdir+$(UDF_DIR) $(UDF_DIR)/tb_udf_pkg.svh

# 2. DUT RTL
dut:
	${VLOG_CMD} +incdir+$(DUT_DIR) $(DUT_DIR)/header.svh

# 3. SV Interfaces
inf:
	${VLOG_CMD} +incdir+$(UDF_DIR) $(IF_DIR)/imem_if.sv $(IF_DIR)/axi4_if.sv $(IF_DIR)/dut_probe_if.sv $(IF_DIR)/tb_ctrl_if.sv

# 4. Configuration
cfg:
	${VLOG_CMD} +incdir+$(CFG_DIR) +incdir+$(UDF_DIR) $(CFG_DIR)/cfg_pkg.svh

# 5a. IMEM Agent
agt_imem:
	${VLOG_CMD} +incdir+$(IMEM_DIR) +incdir+$(UDF_DIR) $(IMEM_DIR)/imem_agt_pkg.svh

# 5b. AXI4 Passive VIP Agent
agt_axi4:
	${VLOG_CMD} +incdir+$(AXI4_DIR) +incdir+$(UDF_DIR) $(AXI4_DIR)/axi4_agt_pkg.svh

# 6. Checker (Scoreboard + Reference Model)
chk:
	${VLOG_CMD} +incdir+$(CHK_DIR) +incdir+$(UDF_DIR) $(CHK_DIR)/chk_pkg.svh

# 7. Environment
env:
	${VLOG_CMD} +incdir+$(ENV_DIR) +incdir+$(UDF_DIR) $(ENV_DIR)/env_pkg.svh

# 8. Tests
tst:
	${VLOG_CMD} +incdir+$(TST_DIR) +incdir+$(UDF_DIR) +incdir+$(ENV_DIR) $(TST_DIR)/test_pkg.svh

# 9. Top module
ifeq (${tool},DEFAULT)
top:
	${VLOG_CMD} -sv +incdir+$(UDF_DIR) $(ENV_DIR)/top.sv
else
top:
	${VLOG_CMD} +incdir+$(UDF_DIR) $(ENV_DIR)/top.sv
endif

# 10. Optimization (QuestaSim) — thêm +cover để instrument coverage
vopt:
	${VOPT_CMD}

# =================================================================
# Simulation targets
# =================================================================

# Run in batch mode
ifeq (${tool},DEFAULT)
run:
	${VSIM_CMD} -c ${TOP} -do sim.do +UVM_TESTNAME=${test_name}

# Run with GUI
gui:
	${VSIM_CMD} ${TOP} -do sim.do +UVM_TESTNAME=${test_name}
else
run:
	xrun -uvm -top worklib.top +UVM_TESTNAME=${test_name}

# Run with GUI
gui:
	xrun -uvm -top worklib.top -gui +UVM_TESTNAME=${test_name}
endif

# Run with vopt (optimized)
vopt_run:
	${VSIM_CMD} -c ${VOPT_TOP} -do sim.do +UVM_TESTNAME=${test_name}

# Run with GUI
vopt_gui:
	${VSIM_CMD} ${VOPT_TOP} +UVM_TESTNAME=${test_name}

wave:
	${VSIM_CMD} -view vsim.wlf

# Compile + Run
all: compile run

# =================================================================
# Random test generation helpers
# =================================================================
gen:
	py ../gen/riscv_gen.py --num 50 --output ../mem/imem.hex

gen_seed:
	py ../gen/riscv_gen.py --num 50 --seed $(seed) --output ../mem/imem.hex

gen_stress:
	py ../gen/riscv_gen.py --num 100 --hazard --output ../mem/imem.hex

gen_branch:
	py ../gen/riscv_gen.py --num 80 --branch --output ../mem/imem.hex

gen_regression:
	py ../gen/regression.py --runs 20 --num 50

asm:
	py ../gen/riscv_asm.py --input ../gen/$(asm_file) --output ../mem/imem.hex

bisect:
	py ../gen/bisect_instr.py

bisect_fast:
	py ../gen/bisect_instr.py --stop-on-fail

regressive_bisect:
	py ../gen/regressive_bisect.py --runs $(runs) --num $(num)

regressive_bisect_full:
	py ../gen/regressive_bisect.py --runs $(runs) --num $(num) --full

# =================================================================
# Coverage targets
# =================================================================
# Cách hoạt động:
#   1. compile_cov  : biên dịch lại với +cover bật trên toàn bộ DUT RTL
#   2. _cov_runs    : chạy $(runs) lần vsim, mỗi lần random seed khác nhau,
#                     mỗi lần lưu run_<i>.ucdb
#   3. _cov_merge   : gộp tất cả run_*.ucdb thành top.ucdb
#   Kết quả: vsim -viewcov top.ucdb để xem GUI
#
# Trả lời câu hỏi "cộng dồn hay tính lại?":
#   - make coverage          : TÍNH LẠI (xóa ucdb cũ trước, chạy mới)
#   - make coverage_accumulate: CỘNG DỒN (merge vào top.ucdb đã có sẵn)
# =================================================================

# ---- compile lại với coverage instrumentation trên RTL ----
compile_cov: udf dut_cov inf cfg agt_imem agt_axi4 chk env tst top_cov vopt_cov

# DUT compile với +cover (chỉ instrument RTL, không instrument TB)
dut_cov:
	${VLOG_CMD} +cover=bcesf +incdir+$(DUT_DIR) $(DUT_DIR)/header.svh

# Top compile bình thường (TB không cần cover)
top_cov:
	${VLOG_CMD} -sv +incdir+$(UDF_DIR) $(ENV_DIR)/top.sv

# vopt với +cover để giữ coverage instrumentation sau optimisation
vopt_cov:
	vopt +acc +cover=bcesf ${TOP} -o ${VOPT_TOP} +designfile

# ---- target chính: coverage ----
# Xóa ucdb cũ, compile với cover, chạy N runs, merge → top.ucdb
.PHONY: coverage
coverage: coverage_clean compile_cov _cov_runs _cov_merge
	@echo ""
	@echo "============================================================"
	@echo " Coverage complete. Merged $(runs) run(s) → $(UCDB)"
	@echo " View:  vsim -viewcov $(UCDB)"
	@echo "============================================================"

# ---- chạy N lần simulation, mỗi lần random seed, lưu run_<i>.ucdb ----
.PHONY: _cov_runs
_cov_runs:
	py ../gen/cov_runner.py --runs $(runs) --num $(num) \
	    --vsim "$(VSIM_CMD)" --top $(VOPT_TOP) \
	    --test $(test_name) --do sim.do

# ---- merge tất cả run_*.ucdb → top.ucdb ----
.PHONY: _cov_merge
_cov_merge:
	vcover merge $(UCDB) $(wildcard run_*.ucdb)

# ---- cộng dồn: chạy thêm runs mới, merge vào top.ucdb cũ ----
# Dùng khi muốn tăng coverage mà không bỏ kết quả cũ
.PHONY: coverage_accumulate
coverage_accumulate: _cov_runs
	@if exist $(UCDB) ( \
	    vcover merge $(UCDB) $(UCDB) $(wildcard run_*.ucdb) \
	) else ( \
	    vcover merge $(UCDB) $(wildcard run_*.ucdb) \
	)
	@echo "Accumulated $(runs) run(s) into $(UCDB)"
	@echo "View: vsim -viewcov $(UCDB)"

# ---- xuất báo cáo text + HTML ----
.PHONY: coverage_report
coverage_report:
	vcover report -details         $(UCDB) -output coverage_report.txt
	vcover report -details -html   $(UCDB) -htmldir coverage_html
	@echo "Text : coverage_report.txt"
	@echo "HTML : coverage_html/index.html"

# ---- mở GUI (shortcut, thay thế cho gõ tay) ----
.PHONY: coverage_view
coverage_view:
	vsim -viewcov $(UCDB)

# ---- xóa toàn bộ file coverage ----
.PHONY: coverage_clean
coverage_clean:
	py -c "import glob,os; [os.remove(f) for f in glob.glob('run_*.ucdb') if os.path.exists(f)]"
	-rm -f $(UCDB)
	@echo "Coverage files cleaned."

# =================================================================
# Cleanup
# =================================================================
clean:
	rm -rf *.wlf *.ucdb transcript work design.* xrun.* xcelium.d
	rm -rf log_pipe.txt log_dispatch.txt dual_core_v2_report.txt
	rm -rf regression_*.log bisect_*.log run_*.ucdb coverage_html coverage_report.txt

.PHONY: compile udf dut inf cfg agt_imem agt_axi4 chk env tst top vopt
.PHONY: compile_cov dut_cov top_cov vopt_cov
.PHONY: run gui vopt_run vopt_gui all
.PHONY: gen gen_seed gen_stress gen_branch gen_regression bisect bisect_fast
.PHONY: regressive_bisect regressive_bisect_full
.PHONY: coverage coverage_accumulate coverage_report coverage_view coverage_clean
.PHONY: clean





