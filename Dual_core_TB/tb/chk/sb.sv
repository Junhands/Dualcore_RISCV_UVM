// =============================================================
// sb.sv — Dual Core Scoreboard
// Reference model comparison + AXI4 transaction analysis
// Uses dut_probe_if via config_db for DUT internal access
// =============================================================

class scoreboard extends uvm_scoreboard;
    `uvm_component_utils(scoreboard)

    // ---- Analysis imports ----
    uvm_analysis_imp_imem #(imem_tlm, scoreboard) imem_imp;
    uvm_analysis_imp_axi4 #(axi4_tlm, scoreboard) axi4_imp;

    // ---- DUT probe virtual interface ----
    virtual dut_probe_if.sb_mp probe_vif;

    // ---- Reference model ----
    dual_core_model ref_model;

    // ---- Configuration ----
    string imem_file;
    int    num_lines;
    int    fpu_ulp_tolerance;
    string report_file;

    // ---- Counters ----
    int imem_fetch_count;   // cache-line level fetches
    int imem_instr_count;   // individual valid instructions
    int axi4_write_count;
    int axi4_read_count;

    // ---- AXI4 transaction log ----
    axi4_tlm axi4_tlm_log[$];

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        imem_imp = new("imem_imp", this);
        axi4_imp = new("axi4_imp", this);

        imem_fetch_count = 0;
        imem_instr_count = 0;
        axi4_write_count = 0;
        axi4_read_count  = 0;

        // Get DUT probe interface
        if (!uvm_config_db #(virtual dut_probe_if.sb_mp)::get(this, "", "dut_probe_vif", probe_vif))
            `uvm_fatal("scoreboard", "Failed to get dut_probe_vif from config_db")

        // Get config
        if (!uvm_config_db #(string)::get(this, "", "imem_file", imem_file))
            imem_file = "../mem/imem.hex";
        if (!uvm_config_db #(int)::get(this, "", "num_lines", num_lines))
            num_lines = 0;
        if (!uvm_config_db #(int)::get(this, "", "fpu_ulp_tolerance", fpu_ulp_tolerance))
            fpu_ulp_tolerance = 4;
        if (!uvm_config_db #(string)::get(this, "", "report_file", report_file))
            report_file = "dual_core_v2_report.txt";

        // Create reference model
        ref_model = new(num_lines, imem_file);

        `uvm_info("scoreboard", $sformatf(
            "Scoreboard built: %0d lines from %s", num_lines, imem_file), UVM_LOW)
    endfunction

    // ---- IMEM fetch handler ----
    function void write_imem(imem_tlm t);
        imem_fetch_count++;
        imem_instr_count += t.valid_count;
        `uvm_info("scoreboard", $sformatf(
            "IMEM fetch #%0d: addr=0x%08h (%0d valid instrs, total=%0d)",
            imem_fetch_count, t.addr, t.valid_count, imem_instr_count), UVM_HIGH)
    endfunction

    // ---- AXI4 transaction handler ----
    function void write_axi4(axi4_tlm t);
        axi4_tlm_log.push_back(t);

        if (t.tlm_type == AXI_WRITE) begin
            axi4_write_count++;
            `uvm_info("scoreboard", $sformatf(
                "AXI4 WRITE #%0d: addr=0x%08h data=0x%064h resp=%s",
                axi4_write_count, t.awaddr, t.wdata, t.bresp.name()), UVM_MEDIUM)
        end
        else begin
            axi4_read_count++;
            `uvm_info("scoreboard", $sformatf(
                "AXI4 READ #%0d: araddr=0x%016h resp=%s",
                axi4_read_count, t.araddr, t.rresp.name()), UVM_MEDIUM)
        end
    endfunction

    // ============================================================
    // Check phase — run reference model + compare
    // ============================================================
    function void check_phase(uvm_phase phase);
        int cpu_pass, cpu_fail;
        int fpu_pass, fpu_fail;
        int mem_pass, mem_fail;
        int report_handle;

        // Run reference model
        `uvm_info("scoreboard", $sformatf(
            "Running reference model: %s (%0d instructions)", imem_file, num_lines), UVM_LOW)
        ref_model.main_phase();
        `uvm_info("scoreboard", "Reference model done", UVM_LOW)

        // Open report file
        report_handle = $fopen(report_file, "w");
        $fdisplay(report_handle, "======== DUAL CORE V2 SIMULATION REPORT ========");
        $fdisplay(report_handle, "IMEM file: %s  |  Lines: %0d", imem_file, num_lines);
        $fdisplay(report_handle, "=================================================");
        $fdisplay(report_handle, "");

        // ---- CPU Register File Compare ----
        cpu_pass = 0; cpu_fail = 0;
        `uvm_info("scoreboard", "=== CPU Register File Compare ===", UVM_LOW)
        $fdisplay(report_handle, "--- CPU RF ---");
        compare_cpu_rf(ref_model.cpu_rf, cpu_pass, cpu_fail, report_handle);

        // ---- FPU Register File Compare ----
        fpu_pass = 0; fpu_fail = 0;
        `uvm_info("scoreboard", "=== FPU Register File Compare ===", UVM_LOW)
        $fdisplay(report_handle, "");
        $fdisplay(report_handle, "--- FPU RF ---");
        compare_fpu_rf(ref_model.fpu_rf, fpu_pass, fpu_fail, report_handle);

        // ---- D-Cache Data Compare ----
        mem_pass = 0; mem_fail = 0;
        `uvm_info("scoreboard", "=== D-Cache Memory Compare ===", UVM_LOW)
        $fdisplay(report_handle, "");
        $fdisplay(report_handle, "--- D-Cache Data ---");
        compare_dcache(ref_model.data_mem, mem_pass, mem_fail, report_handle);

        // ---- Summary ----
        $fdisplay(report_handle, "");
        $fdisplay(report_handle, "=== SUMMARY ===");
        $fdisplay(report_handle, "IMEM    FETCHED=%0d EXPECTED=%0d (cache lines=%0d)",
                 imem_instr_count, num_lines, imem_fetch_count);
        $fdisplay(report_handle, "CPU RF  PASS=%0d FAIL=%0d", cpu_pass, cpu_fail);
        $fdisplay(report_handle, "FPU RF  PASS=%0d FAIL=%0d", fpu_pass, fpu_fail);
        $fdisplay(report_handle, "D-Cache PASS=%0d FAIL=%0d", mem_pass, mem_fail);
        $fdisplay(report_handle, "AXI4    Writes=%0d Reads=%0d", axi4_write_count, axi4_read_count);
        $fclose(report_handle);

        `uvm_info("scoreboard", $sformatf({"\n",
            "================================================================\n",
            "  SCOREBOARD SUMMARY\n",
            "  CPU RF  : PASS=%0d / 32 | FAIL=%0d\n",
            "  FPU RF  : PASS=%0d / 32 | FAIL=%0d\n",
            "  D-Cache : PASS=%0d /%0d | FAIL=%0d\n",
            "  IMEM    : Fetched %0d / %0d instructions (%0d cache lines)\n",
            "  AXI4    : %0d writes, %0d reads\n",
            "================================================================"},
            cpu_pass, cpu_fail,
            fpu_pass, fpu_fail,
            mem_pass, mem_pass+mem_fail, mem_fail,
            imem_instr_count, num_lines, imem_fetch_count,
            axi4_write_count, axi4_read_count), UVM_LOW)
    endfunction

    // ============================================================
    // CPU RF comparison — reads from dut_probe_if
    // ============================================================
    function void compare_cpu_rf(
        logic [63:0] exp_rf[32],
        ref int pass_count, ref int fail_count,
        int report_handle
    );
        logic [63:0] dut_val;

        for (int i = 0; i < 32; i++) begin
            dut_val = probe_vif.cpu_rf[i];
            if (dut_val !== exp_rf[i]) begin
                `uvm_error("scoreboard", $sformatf(
                    "  FAIL x%0d | DUT=0x%016h | EXP=0x%016h",
                    i, dut_val, exp_rf[i]))
                $fdisplay(report_handle,
                    "CPU FAIL | x%0d | DUT=0x%016h | EXP=0x%016h",
                    i, dut_val, exp_rf[i]);
                fail_count++;
            end
            else begin
                pass_count++;
            end
        end
    endfunction

    // ============================================================
    // FPU RF comparison (ULP tolerance) — reads from dut_probe_if
    // ============================================================
    function void compare_fpu_rf(
        logic [63:0] exp_rf[32],
        ref int pass_count, ref int fail_count,
        int report_handle
    );
        logic [63:0] dut_val;
        int unsigned ulp;

        for (int i = 0; i < 32; i++) begin
            dut_val = probe_vif.fpu_rf[i];
            ulp = ulp_diff(dut_val, exp_rf[i]);
            if (ulp > fpu_ulp_tolerance) begin
                `uvm_error("scoreboard", $sformatf(
                    "  FAIL f%0d | DUT=0x%016h | EXP=0x%016h | ULP=%0d",
                    i, dut_val, exp_rf[i], ulp))
                $fdisplay(report_handle,
                    "FPU FAIL | f%0d | DUT=0x%016h | EXP=0x%016h | ULP=%0d",
                    i, dut_val, exp_rf[i], ulp);
                fail_count++;
            end
            else begin
                pass_count++;
            end
        end
    endfunction

    // ============================================================
    // D-Cache comparison (ULP tolerance) — reads from dut_probe_if
    // ============================================================
    function void compare_dcache(
        logic [63:0] exp_mem[128],
        ref int pass_count, ref int fail_count,
        int report_handle
    );
        logic [255:0] dut_line;
        logic [63:0]  dut_word;
        int unsigned  ulp;
        int idx;

        for (int line = 0; line < 32; line++) begin
            dut_line = probe_vif.dcache_data[line];
            begin
                int i = 0;
                for (int w = 3; w >= 0; w--) begin
                    idx = line*4 + i;
                    dut_word = dut_line[w*64 +: 64];
                    ulp = ulp_diff(dut_word, exp_mem[idx]);

                    if (ulp > fpu_ulp_tolerance) begin
                        `uvm_error("scoreboard", $sformatf(
                            "  FAIL mem[%0d] | DUT=0x%016h | EXP=0x%016h | ULP=%0d",
                            idx, dut_word, exp_mem[idx], ulp))
                        $fdisplay(report_handle,
                            "MEM FAIL | [%0d] | DUT=0x%016h | EXP=0x%016h",
                            idx, dut_word, exp_mem[idx]);
                        fail_count++;
                    end
                    else begin
                        pass_count++;
                    end
                    i++;
                end
            end
        end
    endfunction

endclass : scoreboard
