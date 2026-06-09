// =============================================================
// base_test.sv — Base Test Class
// Common test infrastructure: env creation, reset, timing
// =============================================================

class base_test extends uvm_test;
    `uvm_component_utils(base_test)

    dual_top_env env;

    // TB control interface
    virtual tb_ctrl_if tb_ctrl_vif;

    // Test parameters
    string imem_file;
    int    num_lines;
    int    sim_cycles_per_instr;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        env = dual_top_env::type_id::create("env", this);

        // Get parameters from config_db (set by top.sv)
        if (!uvm_config_db #(string)::get(this, "", "imem_file", imem_file)) begin
            // Try getting from scoreboard config
            if (!uvm_config_db #(string)::get(null, "uvm_test_top.env.scoreboard", "imem_file", imem_file))
                imem_file = "../mem/imem.hex";
        end
        if (!uvm_config_db #(int)::get(this, "", "num_lines", num_lines)) begin
            if (!uvm_config_db #(int)::get(null, "uvm_test_top.env.scoreboard", "num_lines", num_lines))
                num_lines = count_lines(imem_file);
        end

        // Get TB control interface
        if (!uvm_config_db #(virtual tb_ctrl_if)::get(this, "", "tb_ctrl_vif", tb_ctrl_vif))
            `uvm_fatal(get_name(), "Failed to get tb_ctrl_vif from config_db")

        sim_cycles_per_instr = 500;  // 500 cycles: D-Cache miss + in-order RS stalls + I-Cache cold misses
    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
        uvm_top.print_topology();
    endfunction

    // ============================================================
    // Run phase: reset + wait for simulation completion
    // ============================================================
    task run_phase(uvm_phase phase);
        phase.raise_objection(this);

        `uvm_info(get_name(), $sformatf(
            "Test: %0d instructions from %s", num_lines, imem_file), UVM_LOW)

        // ---- Reset sequence ----
        `uvm_info(get_name(), "Asserting reset for 5 cycles...", UVM_LOW)
        tb_ctrl_vif.rst_n = 1'b1;
        repeat (1) @(posedge tb_ctrl_vif.clk);
        tb_ctrl_vif.rst_n = 1'b0;
        repeat (3) @(posedge tb_ctrl_vif.clk);
        tb_ctrl_vif.rst_n = 1'b1;

        // ---- Wait for simulation to complete ----
        begin
            int total_cycles = num_lines * sim_cycles_per_instr;
            `uvm_info(get_name(), $sformatf(
                "Waiting %0d cycles for %0d instructions to complete...",
                total_cycles, num_lines), UVM_LOW)
            repeat (total_cycles) @(posedge tb_ctrl_vif.clk);
        end

        // // ---- Deassert reset to stop pipeline ----
        // tb_ctrl_vif.rst_n = 1'b0;
        // repeat (10) @(posedge tb_ctrl_vif.clk);

        `uvm_info(get_name(), "Simulation time complete. Dropping objection.", UVM_LOW)
        phase.drop_objection(this);
    endtask

endclass : base_test
