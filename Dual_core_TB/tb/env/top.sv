// =============================================================
// top.sv — Top-level Testbench Module
// DUT instantiation, clock/reset, interface connections
// =============================================================

`include "uvm_macros.svh"
`timescale 1ns/1ps
import uvm_pkg::*;
import tb_udf_pkg::*;
import test_pkg::*;

module top;
    // ---- Clock and Reset ----
    localparam CLK_PERIOD_NS = 4;
    logic sys_clk;

    initial begin
        sys_clk = 1'b0;
        forever #(CLK_PERIOD_NS/2) sys_clk = ~sys_clk;
    end

    // ---- TB Control Interface ----
    tb_ctrl_if tb_ctrl(.clk(sys_clk));

    // ---- DUT Instantiation ----
    dual_top #(.NO_RESERV(16)) DUT (
        .clk    (sys_clk),
        .rst_n  (tb_ctrl.rst_n)
    );

    // ---- IMEM Observation Interface ----
    imem_if imem_if_inst (.clk(sys_clk), .rst_n(tb_ctrl.rst_n));

    // Connect IMEM interface to DUT's SDRAM wrapper signals
    assign imem_if_inst.i_mem_ren   = DUT.sdram_inst.axi_wrapper_inst.i_mem_ren;
    assign imem_if_inst.i_mem_addr  = DUT.sdram_inst.axi_wrapper_inst.i_mem_addr;
    assign imem_if_inst.i_mem_rdata = DUT.sdram_inst.i_mem_inst.rdata;

    // ---- AXI4 Bus Observation Interface ----
    axi4_if axi4_if_inst (.clk(sys_clk), .rst_n(tb_ctrl.rst_n));

    // Connect AXI4 interface to DUT's internal AXI bus wires
    // Write Address Channel
    assign axi4_if_inst.awvalid = DUT.awvalid;
    assign axi4_if_inst.awready = DUT.awready;
    assign axi4_if_inst.awaddr  = DUT.awaddr;
    assign axi4_if_inst.awlen   = DUT.awlen;
    assign axi4_if_inst.awsize  = DUT.awsize;
    assign axi4_if_inst.awburst = DUT.awburst;
    assign axi4_if_inst.awid    = DUT.awid;

    // Write Data Channel
    assign axi4_if_inst.wvalid  = DUT.wvalid;
    assign axi4_if_inst.wready  = DUT.wready;
    assign axi4_if_inst.wdata   = DUT.wdata;
    assign axi4_if_inst.wstrb   = DUT.wstrb;
    assign axi4_if_inst.wlast   = DUT.wlast;
    assign axi4_if_inst.wid     = DUT.wid;

    // Write Response Channel
    assign axi4_if_inst.bvalid  = DUT.bvalid;
    assign axi4_if_inst.bready  = DUT.bready;
    assign axi4_if_inst.bresp   = DUT.bresp;
    assign axi4_if_inst.bid     = DUT.bid;

    // Read Address Channel
    assign axi4_if_inst.arvalid = DUT.arvalid;
    assign axi4_if_inst.arready = DUT.arready;
    assign axi4_if_inst.araddr  = DUT.araddr;
    assign axi4_if_inst.arlen   = DUT.arlen;
    assign axi4_if_inst.arsize  = DUT.arsize;
    assign axi4_if_inst.arburst = DUT.arburst;
    assign axi4_if_inst.arid    = DUT.arid;

    // Read Data Channel
    assign axi4_if_inst.rvalid  = DUT.rvalid;
    assign axi4_if_inst.rready  = DUT.rready;
    assign axi4_if_inst.rdata   = DUT.rdata;
    assign axi4_if_inst.rresp   = DUT.rresp;
    assign axi4_if_inst.rlast   = DUT.rlast;
    assign axi4_if_inst.rid     = DUT.rid;

    // ---- DUT Probe Interface (for scoreboard access) ----
    dut_probe_if dut_probe_inst (.clk(sys_clk));

    // Connect DUT internals to probe interface using always @(*)
    // NOTE: Using always @(*) instead of generate+assign to work around
    //       QuestaSim 10.2c limitation with continuous assign into
    //       unpacked array elements inside interfaces through generate blocks.
    always @(*) begin
        for (int i = 0; i < 32; i++) begin
            dut_probe_inst.cpu_rf[i]      = DUT.dual_core_inst.dual_core.CPU.rf.registers[0][i];
            dut_probe_inst.fpu_rf[i]      = DUT.dual_core_inst.dual_core.FPU.fp_regfile.regs[0][i];
            dut_probe_inst.dcache_data[i] = DUT.dual_core_inst.dual_core.MMU.D_Cache.d_data_array.data[i][0];
        end

        // Connect Cache signals
        dut_probe_inst.icache_read  = DUT.dual_core_inst.dual_core.MMU.I_Cache.cpu_read;
        dut_probe_inst.icache_hit   = DUT.dual_core_inst.dual_core.MMU.I_Cache.comp_hit;
        dut_probe_inst.icache_miss  = DUT.dual_core_inst.dual_core.MMU.I_Cache.comp_miss;
        dut_probe_inst.icache_ready = DUT.dual_core_inst.dual_core.MMU.I_Cache.cpu_ready;
        dut_probe_inst.icache_state = DUT.dual_core_inst.dual_core.MMU.I_Cache.i_cache_ctrl.state;

        dut_probe_inst.dcache_read  = DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_read;
        dut_probe_inst.dcache_write = DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_write;
        dut_probe_inst.dcache_hit   = DUT.dual_core_inst.dual_core.MMU.D_Cache.comp_hit;
        dut_probe_inst.dcache_miss  = DUT.dual_core_inst.dual_core.MMU.D_Cache.comp_miss;
        dut_probe_inst.dcache_ready = DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_ready;
        dut_probe_inst.dcache_state = DUT.dual_core_inst.dual_core.MMU.D_Cache.d_cache_ctrl.state;
        dut_probe_inst.dcache_writeback = (DUT.dual_core_inst.dual_core.MMU.D_Cache.d_cache_ctrl.state == 3'b001);

        // Connect Concurrency/LSU signals
        dut_probe_inst.cpu_req      = DUT.dual_core_inst.dual_core.MMU.lsu_ctrl.cpu_mem_st_en | DUT.dual_core_inst.dual_core.MMU.lsu_ctrl.cpu_mem_ld_en;
        dut_probe_inst.fpu_req      = DUT.dual_core_inst.dual_core.MMU.lsu_ctrl.fpu_mem_wren | DUT.dual_core_inst.dual_core.MMU.lsu_ctrl.fpu_mem_ld_sel;
        dut_probe_inst.cpu_req_addr = DUT.dual_core_inst.dual_core.MMU.lsu_ctrl.cpu_mem_addr;
        dut_probe_inst.fpu_req_addr = DUT.dual_core_inst.dual_core.MMU.lsu_ctrl.fpu_mem_addr;
    end

    // ---- Load Instruction Memory ----
    string imem_file = "../mem/imem.hex";
    int    num_lines;

    initial begin
        // Count lines for configuration
        num_lines = count_lines(imem_file);
        if (num_lines < 0) begin
            $fatal(1, "[TOP] Cannot open IMEM file: %s", imem_file);
        end

        // Load IMEM into SDRAM
        $readmemh(imem_file, DUT.sdram_inst.i_mem_inst.mem);
        $display("[TOP] Loaded IMEM: %s (%0d instructions)", imem_file, num_lines);

        // Set virtual interfaces in config_db
        uvm_config_db #(virtual imem_if.monitor_mp)::set(
            null, "uvm_test_top.env.imem_agt_inst.monitor", "imem_vif", imem_if_inst.monitor_mp);

        uvm_config_db #(virtual axi4_if.monitor_mp)::set(
            null, "uvm_test_top.env.axi4_agt_inst.monitor", "axi4_vif", axi4_if_inst.monitor_mp);

        // Set scoreboard config
        uvm_config_db #(string)::set(
            null, "uvm_test_top.env.scoreboard", "imem_file", imem_file);
        uvm_config_db #(int)::set(
            null, "uvm_test_top.env.scoreboard", "num_lines", num_lines);

        // Set DUT probe interface for scoreboard
        uvm_config_db #(virtual dut_probe_if.sb_mp)::set(
            null, "uvm_test_top.env.scoreboard", "dut_probe_vif", dut_probe_inst.sb_mp);

        // Set DUT probe interface for coverage collector
        uvm_config_db #(virtual dut_probe_if)::set(
            null, "*", "probe_vif", dut_probe_inst);

        // Set TB control interface for base_test
        uvm_config_db #(virtual tb_ctrl_if)::set(
            null, "uvm_test_top", "tb_ctrl_vif", tb_ctrl);

        // Run UVM test
        run_test();
    end

    // ---- Debug: Pipeline and Dispatch monitoring ----
    always @(posedge DUT.dual_core_inst.dual_core.core_clk) begin
        if (DUT.dual_core_inst.dual_core.CPU.rf.rd_wren) begin
            $display("[DEBUG_RF_WRITE] Time=%0t rd=%0d data=0x%016h", $time, DUT.dual_core_inst.dual_core.CPU.rf.rd_addr, DUT.dual_core_inst.dual_core.CPU.rf.rd_data);
        end
    end

    always @(posedge DUT.dual_core_inst.dual_core.core_clk) begin
        if (DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_write && DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_ready) begin
            $display("[DEBUG_CACHE_WRITE] Time=%0t addr=0x%08h wdata=0x%016h", $time, DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_addr, DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_wdata);
        end
        if (DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_read && DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_ready) begin
            $display("[DEBUG_CACHE_READ] Time=%0t addr=0x%08h rdata=0x%016h", $time, DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_addr, DUT.dual_core_inst.dual_core.MMU.D_Cache.cpu_rdata);
        end
    end

    `ifdef DEBUG_EN
        integer log_pipe_h, log_dispatch_h;

        initial begin
            log_pipe_h     = $fopen("log_pipe.txt", "w");
            log_dispatch_h = $fopen("log_dispatch.txt", "w");
        end

        always @(posedge DUT.dual_core_inst.dual_core.core_clk) begin
            $fdisplay(log_pipe_h,
                "# [TIME %0t] PIPELINE rd_wren: D=%0b E=%0b M=%0b W=%0b C=%0b | Flush: flushE=%0b",
                $time,
                DUT.dual_core_inst.dual_core.CPU.reg_fd.rd_wren_out,
                DUT.dual_core_inst.dual_core.CPU.reg_de.rd_wren_out,
                DUT.dual_core_inst.dual_core.CPU.reg_em.rd_wren_out,
                DUT.dual_core_inst.dual_core.CPU.reg_mw.rd_wren_out,
                DUT.dual_core_inst.dual_core.CPU.reg_wc.rd_wren_out,
                DUT.dual_core_inst.dual_core.CPU.hazard.flushE);
        end

        always @(posedge DUT.dual_core_inst.dual_core.core_clk) begin
            if (DUT.dual_core_inst.dual_core.CPU.dispatch_inst.issue_valid) begin
                $fdisplay(log_dispatch_h,
                    "# [TIME %0t] rv64im dispatch->fetch_decode: issue_to_CPU=0x%08h | instrD=0x%08h | rd_wrenD=%0b flushD=%0b stallD=%0b",
                    $time,
                    DUT.dual_core_inst.dual_core.CPU.dispatch_inst.issue_instr,
                    DUT.dual_core_inst.dual_core.CPU.reg_fd.instr_out,
                    DUT.dual_core_inst.dual_core.CPU.reg_fd.rd_wren_out,
                    DUT.dual_core_inst.dual_core.CPU.hazard.flushD,
                    DUT.dual_core_inst.dual_core.CPU.hazard.stallD);
            end
        end

        final begin
            $fclose(log_pipe_h);
            $fclose(log_dispatch_h);
        end
    `endif

endmodule : top
