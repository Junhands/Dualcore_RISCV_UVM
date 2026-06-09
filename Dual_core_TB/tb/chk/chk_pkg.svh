// =============================================================
// chk_pkg.svh — Checker Package (Scoreboard + Reference Model)
// =============================================================

`ifndef CHK_PKG_SVH
`define CHK_PKG_SVH

package chk_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import tb_udf_pkg::*;
    import imem_agt_pkg::*;
    import axi4_agt_pkg::*;
    // import en
    // Analysis imp macros for multiple ports (must be inside package)
    `uvm_analysis_imp_decl(_imem)
    `uvm_analysis_imp_decl(_axi4)

    `include "reference_model.sv"
    `include "sb.sv"

endpackage : chk_pkg

`endif
