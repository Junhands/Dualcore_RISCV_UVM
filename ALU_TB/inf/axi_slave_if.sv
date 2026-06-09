/*
 * =====================================================
 * Created on Fri Mar 27 2026
 * University of Information Technology (UIT)
 * Copyright (c) 2026 Cong Nguyen
 * Email: congnguyen1024@gmail.com
 * =====================================================
 */
`timescale 1ns/1ps
interface axi_slave_if(input logic clk, input logic rst_n);
    // Write Address Channel
    logic awvalid;
    wire awready;
    logic [31:0] awaddr;
    logic [7:0] awlen;
    logic [2:0] awsize;
    logic [1:0] awburst;
    logic [3:0] awid;
    logic AWPROT;
    logic [3:0] AWCACHE;
    logic AWLOCK;
    logic [3:0] AWQOS;
    logic [3:0] AWREGION;

    // Write Data Channel
    logic wvalid;
    wire wready;
    logic [255:0] wdata;
    logic [31:0] wstrb;
    logic wlast;
    logic [3:0] wid;

    // Write Response Channel
    wire bvalid;
    logic bready;
    wire [1:0] bresp;
    wire [3:0] bid;

    // Read Address Channel
    logic arvalid;
    wire arready;
    logic [63:0] araddr;
    logic [7:0] arlen;
    logic [2:0] arsize;
    logic [1:0] arburst;
    logic [3:0] arid;
    logic [2:0] ARPROT;
    logic [3:0] ARCACHE;
    logic ARLOCK;
    logic [3:0] ARQOS;
    logic [3:0] ARREGION;

    // Read Data Channel
    wire rvalid;
    logic rready;
    wire [511:0] rdata;
    wire [1:0] rresp;
    wire rlast;
    wire [3:0] rid;
endinterface
