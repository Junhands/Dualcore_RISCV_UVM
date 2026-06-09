// =============================================================
// tb_ctrl_if.sv — Testbench Control Interface
// Provides access to clock and reset for UVM tests
// without requiring hierarchical paths to top module.
// =============================================================

interface tb_ctrl_if (input logic clk);
    
    timeunit 1ns; timeprecision 1ps;
    
    logic rst_n;

endinterface : tb_ctrl_if
