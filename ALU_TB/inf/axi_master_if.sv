/*
 * =====================================================
 * Created on Wed Apr 08 2026
 * University of Information Technology (UIT)
 * Copyright (c) 2026 Cong Nguyen
 * Email: congnguyen1024@gmail.com
 * =====================================================
 */

`timescale 1ns/1ps

interface axi_master_if(input logic clk, input logic rst_n);
  // Write Address Channel
  wire awvalid;
  logic awready;
  wire [31:0] awaddr;
  wire [7:0] awlen;
  wire [2:0] awsize;
  wire [1:0] awburst;
  wire [3:0] awid;

  // Write Data Channel
  wire wvalid;
  logic wready;
  wire [63:0] wdata;
  wire [7:0] wstrb;
  wire wlast;
  wire [3:0] wid;

  // Write Response Channel
  logic bvalid;
  wire bready;
  logic bvalid;
  logic [1:0] bresp;

  // Read Address Channel
  wire arvalid;
  logic arready;
  wire [63:0] araddr; // 63->32: i-mem
  wire [7:0] arlen;
  wire [2:0] arsize;
  wire [1:0] arburst;
  wire [3:0] arid;

  // Read Data Channel
  logic rvalid;
  wire rready;
  logic [511:0] rdata;
  logic [1:0] rresp;
  logic rlast;
  logic [3:0] rid;
endinterface

