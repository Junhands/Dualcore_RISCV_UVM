// =============================================================
// axi4_agt_pkg.svh — AXI4 Passive VIP Agent Package
// =============================================================

`ifndef AXI4_AGT_PKG_SVH
`define AXI4_AGT_PKG_SVH

package axi4_agt_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import tb_udf_pkg::*;

    `include "axi4_tlm.sv"
    `include "axi4_monitor.sv"
    `include "axi4_coverage.sv"
    `include "axi4_agent.sv"

endpackage : axi4_agt_pkg

`endif
