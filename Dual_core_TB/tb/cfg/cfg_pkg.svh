// =============================================================
// cfg_pkg.svh — Testbench Configuration Objects
// =============================================================

`ifndef CFG_PKG_SVH
`define CFG_PKG_SVH

package cfg_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import tb_udf_pkg::*;

    // ---- Testbench Configuration ----
    class tb_cfg extends uvm_object;
        `uvm_object_utils(tb_cfg)

        // Instruction memory file path
        string imem_file = "../mem/imem.hex";

        // Number of instruction lines (auto-detected)
        int num_lines = 0;

        // Simulation cycles per instruction
        int sim_cycles_per_instr = 36;

        // Enable AXI4 VIP coverage collection
        bit has_axi4_coverage = 1;

        // Enable IMEM fetch monitoring
        bit has_imem_monitor = 1;

        // ULP tolerance for FPU comparison
        int fpu_ulp_tolerance = 4;

        // Report file path
        string report_file = "dual_core_v2_report.txt";

        function new(string name = "tb_cfg");
            super.new(name);
        endfunction

        // Auto-detect number of instruction lines
        function void auto_detect_lines();
            num_lines = count_lines(imem_file);
            if (num_lines < 0) begin
                `uvm_fatal("tb_cfg", $sformatf("Cannot open IMEM file: %s", imem_file))
            end
        endfunction

    endclass : tb_cfg

endpackage : cfg_pkg

`endif
