// =============================================================
// dut_probe_if.sv — DUT Internal Observation Interface
// Provides scoreboard access to CPU RF, FPU RF, D-Cache data
// without requiring hierarchical paths from within packages.
// =============================================================

interface dut_probe_if (input logic clk);

    timeunit 1ns; timeprecision 1ps;

    // ---- CPU Register File (32 x 64-bit) ----
    logic [63:0] cpu_rf [32];

    // ---- FPU Register File (32 x 64-bit) ----
    logic [63:0] fpu_rf [32];

    // ---- D-Cache Data Array (32 lines x 256-bit, way 0) ----
    logic [255:0] dcache_data [32];

    // ---- I-Cache Probes ----
    logic icache_read;
    logic icache_hit;
    logic icache_miss;
    logic icache_ready;
    logic [2:0] icache_state;

    // ---- D-Cache Probes ----
    logic dcache_read;
    logic dcache_write;
    logic dcache_hit;
    logic dcache_miss;
    logic dcache_ready;
    logic [2:0] dcache_state;
    logic dcache_writeback;

    // ---- Concurrency & LSU Probes ----
    logic cpu_req;
    logic fpu_req;
    logic [11:0] cpu_req_addr;
    logic [11:0] fpu_req_addr;

    // ---- Modport for scoreboard (read-only) ----
    modport sb_mp (
        input cpu_rf,
        input fpu_rf,
        input dcache_data
    );

    // ---- Modport for coverage (read-only, clocked) ----
    modport cov_mp (
        input clk,
        input icache_read,
        input icache_hit,
        input icache_miss,
        input icache_ready,
        input icache_state,
        input dcache_read,
        input dcache_write,
        input dcache_hit,
        input dcache_miss,
        input dcache_ready,
        input dcache_state,
        input dcache_writeback,
        input cpu_req,
        input fpu_req,
        input cpu_req_addr,
        input fpu_req_addr
    );

endinterface : dut_probe_if
