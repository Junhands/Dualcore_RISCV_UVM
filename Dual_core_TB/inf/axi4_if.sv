// =============================================================
// axi4_if.sv — AXI4 Bus Observation Interface (Passive)
// Matches dual_top custom signal widths:
//   WDATA  = 256-bit, RDATA  = 512-bit
//   ARADDR = 64-bit,  AWADDR = 32-bit, WSTRB = 32-bit
// =============================================================

interface axi4_if (input logic clk, input logic rst_n);

    timeunit 1ns; timeprecision 1ps;

    // ---- Write Address Channel (AW) ----
    logic         awvalid;
    logic         awready;
    logic [31:0]  awaddr;
    logic [7:0]   awlen;
    logic [2:0]   awsize;
    logic [1:0]   awburst;
    logic [3:0]   awid;

    // ---- Write Data Channel (W) ----
    logic         wvalid;
    logic         wready;
    logic [255:0] wdata;
    logic [31:0]  wstrb;
    logic         wlast;
    logic [3:0]   wid;

    // ---- Write Response Channel (B) ----
    logic         bvalid;
    logic         bready;
    logic [1:0]   bresp;
    logic [3:0]   bid;

    // ---- Read Address Channel (AR) ----
    logic         arvalid;
    logic         arready;
    logic [63:0]  araddr;      // [63:32] = i-mem, [31:0] = d-mem
    logic [7:0]   arlen;
    logic [2:0]   arsize;
    logic [1:0]   arburst;
    logic [3:0]   arid;

    // ---- Read Data Channel (R) ----
    logic         rvalid;
    logic         rready;
    logic [511:0] rdata;       // [511:256] = i-mem, [255:0] = d-mem
    logic [1:0]   rresp;
    logic         rlast;
    logic [3:0]   rid;

    // ==========================================================
    // Clocking block for monitor sampling (posedge clk)
    // ==========================================================
    clocking monitor_cb @(posedge clk);
        // AW
        input awvalid, awready, awaddr, awlen, awsize, awburst, awid;
        // W
        input wvalid, wready, wdata, wstrb, wlast, wid;
        // B
        input bvalid, bready, bresp, bid;
        // AR
        input arvalid, arready, araddr, arlen, arsize, arburst, arid;
        // R
        input rvalid, rready, rdata, rresp, rlast, rid;
    endclocking

    // ==========================================================
    // Modport for passive monitor (all inputs)
    // ==========================================================
    modport monitor_mp (clocking monitor_cb, input rst_n);

    // ==========================================================
    // Protocol Compliance Assertions (SVA)
    // ==========================================================

    // AW: AWVALID must remain asserted until AWREADY handshake
    property p_aw_valid_hold;
        @(posedge clk) disable iff (!rst_n)
        (awvalid && !awready) |=> awvalid;
    endproperty
    assert property (p_aw_valid_hold)
        else $warning("AXI4_PROTOCOL: AWVALID dropped before AWREADY handshake");

    // W: WVALID must remain asserted until WREADY handshake
    property p_w_valid_hold;
        @(posedge clk) disable iff (!rst_n)
        (wvalid && !wready) |=> wvalid;
    endproperty
    assert property (p_w_valid_hold)
        else $warning("AXI4_PROTOCOL: WVALID dropped before WREADY handshake");

    // AR: ARVALID must remain asserted until ARREADY handshake
    property p_ar_valid_hold;
        @(posedge clk) disable iff (!rst_n)
        (arvalid && !arready) |=> arvalid;
    endproperty
    assert property (p_ar_valid_hold)
        else $warning("AXI4_PROTOCOL: ARVALID dropped before ARREADY handshake");

    // B: BVALID must remain asserted until BREADY handshake
    property p_b_valid_hold;
        @(posedge clk) disable iff (!rst_n)
        (bvalid && !bready) |=> bvalid;
    endproperty
    assert property (p_b_valid_hold)
        else $warning("AXI4_PROTOCOL: BVALID dropped before BREADY handshake");

    // R: RVALID must remain asserted until RREADY handshake
    property p_r_valid_hold;
        @(posedge clk) disable iff (!rst_n)
        (rvalid && !rready) |=> rvalid;
    endproperty
    assert property (p_r_valid_hold)
        else $warning("AXI4_PROTOCOL: RVALID dropped before RREADY handshake");

    // B: Write response should be OKAY (2'b00)
    property p_bresp_okay;
        @(posedge clk) disable iff (!rst_n)
        (bvalid && bready) |-> (bresp == 2'b00);
    endproperty
    assert property (p_bresp_okay)
        else $display("AXI4_PROTOCOL", $sformatf("BRESP not OKAY: %0b", bresp));

    // R: Read response should be OKAY (2'b00)
    property p_rresp_okay;
        @(posedge clk) disable iff (!rst_n)
        (rvalid && rready) |-> (rresp == 2'b00);
    endproperty
    assert property (p_rresp_okay)
        else $display("AXI4_PROTOCOL", $sformatf("RRESP not OKAY: %0b", rresp));

endinterface : axi4_if
