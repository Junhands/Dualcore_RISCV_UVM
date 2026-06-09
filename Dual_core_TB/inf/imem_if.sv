// =============================================================
// imem_if.sv — I-Cache Observation Interface
// Passively observes instruction memory fetch activity
// =============================================================

interface imem_if (input logic clk, input logic rst_n);

    timeunit 1ns; timeprecision 1ps;

    // Instruction memory read signals (from if_slave → i_main_memory)
    logic         i_mem_ren;
    logic [31:0]  i_mem_addr;
    logic [255:0] i_mem_rdata;

    // Clocking block for monitor sampling
    clocking monitor_cb @(posedge clk);
        input i_mem_ren;
        input i_mem_addr;
        input i_mem_rdata;
    endclocking

    // Modport for passive monitor
    modport monitor_mp (clocking monitor_cb, input rst_n);

endinterface : imem_if
