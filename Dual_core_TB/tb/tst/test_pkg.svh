// =============================================================
// test_pkg.svh — Test Package
// =============================================================

`ifndef TEST_PKG_SVH
`define TEST_PKG_SVH

package test_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    import tb_udf_pkg::*;
    import cfg_pkg::*;
    import imem_agt_pkg::*;
    import axi4_agt_pkg::*;
    import chk_pkg::*;
    import env_pkg::*;

    `include "base_test.sv"
    `include "demo_test.sv"

endpackage : test_pkg

`endif
