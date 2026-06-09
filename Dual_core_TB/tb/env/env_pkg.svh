// =============================================================
// env_pkg.svh — UVM Environment Package
// =============================================================

`ifndef ENV_PKG_SVH
`define ENV_PKG_SVH

package env_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import tb_udf_pkg::*;
    import cfg_pkg::*;
    import imem_agt_pkg::*;
    import axi4_agt_pkg::*;
    import chk_pkg::*;

    // ============================================================
    // dual_top_env — UVM Environment
    // ============================================================
    class dual_top_env extends uvm_env;
        `uvm_component_utils(dual_top_env)

        // Sub-components
        imem_agent   imem_agt_inst;
        axi4_agent   axi4_agt_inst;
        scoreboard   sb;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            // Create passive agents
            imem_agt_inst = imem_agent::type_id::create("imem_agt_inst", this);
            axi4_agt_inst = axi4_agent::type_id::create("axi4_agt_inst", this);

            // Create scoreboard
            sb = scoreboard::type_id::create("scoreboard", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);

            // Connect IMEM monitor → scoreboard
            imem_agt_inst.monitor.ap.connect(sb.imem_imp);

            // Connect AXI4 monitor → scoreboard
            axi4_agt_inst.monitor.ap.connect(sb.axi4_imp);

            // Fallback config db assignment for coverage virtual interface
            if (imem_agt_inst.coverage.probe_vif == null) begin
                virtual dut_probe_if tmp_vif;
                if (uvm_config_db #(virtual dut_probe_if)::get(this, "", "probe_vif", tmp_vif)) begin
                    imem_agt_inst.coverage.probe_vif = tmp_vif;
                end
            end
        endfunction

    endclass : dual_top_env

endpackage : env_pkg

`endif
