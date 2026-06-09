// =============================================================
// imem_agt_pkg.svh — IMEM Agent Package
// =============================================================

`ifndef IMEM_AGT_PKG_SVH
`define IMEM_AGT_PKG_SVH

package imem_agt_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import tb_udf_pkg::*;

    `include "imem_tlm.sv"
    `include "imem_monitor.sv"
    `include "instruction_coverage.sv"
    `include "imem_agent.sv"

endpackage : imem_agt_pkg

`endif
