`timescale 1ns/1ps

module fp_top_tb;

  // =========================
  // Clock / Reset
  // =========================
  logic clk;
  logic rst_n;

  initial begin
    clk = 1'b0;
    forever #5 clk = ~clk; // 100MHz
  end

  initial begin
    rst_n = 1'b0;
    repeat (10) @(posedge clk);
    rst_n = 1'b1;
  end

  // =========================
  // DUT I/O
  // =========================
  logic [31:0] instr_i;
  logic [4:0]  bridge_fpu_wr_addr_tag_i;
  logic        stall_i;

  // Memory
  logic        mem_ld_sel;
  logic        mem_wren;
  logic [11:0] mem_addr;
  logic [63:0] mem_din;
  logic [63:0] mem_dout;

  // Bridge from CPU (rd path into FPU)
  logic [63:0] bridge_rd_data_i;

  // Bridge outputs to CPU
  logic        bridge_wren_o;
  logic [4:0]  bridge_wr_addr_o;
  logic [4:0]  bridge_wr_addr_tag_o;
  logic [63:0] bridge_wr_data_o;

  logic        bridge_rden_o;
  logic        bridge_rd_sel_o;
  logic [4:0]  bridge_rd_addr_o;

  logic        bridge_CPU_dest_clr_o;
  logic        bridge_FPU_dest_clr_o;
  logic [4:0]  bridge_dest_addr_clr_o;
  logic [4:0]  bridge_dest_ROB_clr_o;

  logic [4:0]  bridge_current_wr_addr_tag_i;
  logic        bridge_rs1_rf_sel_i;
  logic        bridge_rs2_rf_sel_i;
  logic        bridge_rs3_rf_sel_i;

  logic        bridge_cpu_busy_i;
  logic        bridge_cpu_br_flush_i;

  // =========================
  // Instantiate DUT
  // =========================
  fp_top dut (
    .clk(clk),
    .rst_n(rst_n),
    .instr_i(instr_i),
    .bridge_fpu_wr_addr_tag_i(bridge_fpu_wr_addr_tag_i),
    .stall_i(stall_i),

    .mem_ld_sel(mem_ld_sel),
    .mem_wren(mem_wren),
    .mem_addr(mem_addr),
    .mem_din(mem_din),
    .mem_dout(mem_dout),

    .bridge_rd_data_i(bridge_rd_data_i),
    .bridge_wren_o(bridge_wren_o),
    .bridge_wr_addr_o(bridge_wr_addr_o),
    .bridge_wr_addr_tag_o(bridge_wr_addr_tag_o),
    .bridge_wr_data_o(bridge_wr_data_o),

    .bridge_rden_o(bridge_rden_o),
    .bridge_rd_sel_o(bridge_rd_sel_o),
    .bridge_rd_addr_o(bridge_rd_addr_o),

    .bridge_CPU_dest_clr_o(bridge_CPU_dest_clr_o),
    .bridge_FPU_dest_clr_o(bridge_FPU_dest_clr_o),
    .bridge_dest_addr_clr_o(bridge_dest_addr_clr_o),
    .bridge_dest_ROB_clr_o(bridge_dest_ROB_clr_o),

    .bridge_current_wr_addr_tag_i(bridge_current_wr_addr_tag_i),
    .bridge_rs1_rf_sel_i(bridge_rs1_rf_sel_i),
    .bridge_rs2_rf_sel_i(bridge_rs2_rf_sel_i),
    .bridge_rs3_rf_sel_i(bridge_rs3_rf_sel_i),

    .bridge_cpu_busy_i(bridge_cpu_busy_i),
    .bridge_cpu_br_flush_i(bridge_cpu_br_flush_i)
  );

  // =========================
  // Simple Memory Model
  // =========================
  localparam int DMEM_WORDS = 4096;
  logic [63:0] dmem [0:DMEM_WORDS-1];

  initial begin : INIT_DMEM
    integer i;
    for (i = 0; i < DMEM_WORDS; i++) dmem[i] = 64'h0;

    // preload example data
    dmem[12'h010] = 64'h3FF0000000000000; // 1.0 double
    dmem[12'h011] = 64'h4000000000000000; // 2.0 double
  end

  // combinational read
  always_comb begin
    mem_dout = dmem[mem_addr];
  end

  // synchronous write
  always_ff @(posedge clk) begin
    if (rst_n && mem_wren) begin
      dmem[mem_addr] <= mem_din;
    end
  end
    initial begin
  // ví dụ đường hierarchical (bạn phải chỉnh đúng path theo instance name)
  force dut.fp_regfile.regs[2] = 64'h3ff0000000000000; // 1.0
  force dut.fp_regfile.regs[3] = 64'h4000000000000000; // 2.0
  #1;
  release dut.fp_regfile.regs[2];
  release dut.fp_regfile.regs[3];
end

  // =========================
  // CPU Bridge Stub
  // =========================
  // Giả lập "CPU regfile read" trả về dữ liệu cho rs1 (khi FPU yêu cầu)
  // Ở đây mình đơn giản: rd_addr nào cũng trả về một giá trị dựa trên addr.
  always_comb begin
    if (bridge_rden_o) begin
      unique case (bridge_rd_addr_o)
        5'd0:  bridge_rd_data_i = 64'h0;
        5'd1:  bridge_rd_data_i = 64'h3FF0000000000000; // 1.0
        5'd2:  bridge_rd_data_i = 64'h4000000000000000; // 2.0
        5'd3:  bridge_rd_data_i = 64'h4008000000000000; // 3.0
        default: bridge_rd_data_i = {59'd0, bridge_rd_addr_o}; // marker
      endcase
    end else begin
      bridge_rd_data_i = 64'h0;
    end
  end

  // CPU state inputs
  initial begin
    bridge_cpu_busy_i          = 1'b0;
    bridge_cpu_br_flush_i      = 1'b0;

    // chọn nguồn đọc reg cho FPU (tùy design bạn: rs*_rf_sel_i)
    bridge_rs1_rf_sel_i        = 1'b0;
    bridge_rs2_rf_sel_i        = 1'b0;
    bridge_rs3_rf_sel_i        = 1'b0;

    bridge_current_wr_addr_tag_i = 5'd0;
    bridge_fpu_wr_addr_tag_i     = 5'd0;
  end

  // =========================
  // Instruction Driver
  // =========================
  // Bạn thay program[] bằng instruction đúng encoding của bạn
  localparam int PROG_LEN = 16;
  logic [31:0] instr_mem [0:PROG_LEN-1];

  initial begin : INIT_PROG
    integer k;
    for (k = 0; k < PROG_LEN; k++) instr_mem[k] = 32'h0000007F; // NOP default

    // Ví dụ placeholder (NOPs). Bạn thay bằng:
    // - FLD / FSD / FADD / FMUL / FCVT... theo encoding CPU bạn dùng
    instr_mem[0] = 32'h0000007F;
    instr_mem[1] = 32'h0000007F;
    instr_mem[2] = 32'h0000007F;
  end

  int ip;

  // Gửi instr từng cycle nếu không stall; nếu stall thì giữ instr
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      ip      <= 0;
      instr_i <= 32'h0000007F;
    end else begin
      if (!stall_i) begin
        if (ip < PROG_LEN) begin
          instr_i <= instr_mem[ip];
          ip      <= ip + 1;
        end else begin
          instr_i <= 32'h0000007F; // NOP when done
        end
      end
    end
  end

  // update tags (giả lập ROB tag tăng dần)
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      bridge_fpu_wr_addr_tag_i     <= 5'd0;
      bridge_current_wr_addr_tag_i <= 5'd0;
    end else begin
      // mỗi lệnh mới phát vào -> tag++
      if (!stall_i) bridge_fpu_wr_addr_tag_i <= bridge_fpu_wr_addr_tag_i + 5'd1;

      // giả lập commit tag chạy chậm hơn 2 chu kỳ
      bridge_current_wr_addr_tag_i <= bridge_current_wr_addr_tag_i + 5'd1;
    end
  end

  // =========================
  // Monitors / Debug prints
  // =========================
  always_ff @(posedge clk) begin
    if (rst_n) begin
      $display("[%0t] instr=%08h stall=%0b mem_wren=%0b mem_ld_sel=%0b addr=%03h din=%016h dout=%016h | br_rden=%0b rd_addr=%0d rd_sel=%0b rd_data_i=%016h | br_wren_o=%0b wr_addr=%0d wr_tag=%0d wr_data=%016h",
        $time, instr_i, stall_i,
        mem_wren, mem_ld_sel, mem_addr, mem_din, mem_dout,
        bridge_rden_o, bridge_rd_addr_o, bridge_rd_sel_o, bridge_rd_data_i,
        bridge_wren_o, bridge_wr_addr_o, bridge_wr_addr_tag_o, bridge_wr_data_o
      );

      if (bridge_CPU_dest_clr_o || bridge_FPU_dest_clr_o) begin
        $display("   DEST_CLR: CPU=%0b FPU=%0b addr=%0d tag=%0d",
          bridge_CPU_dest_clr_o, bridge_FPU_dest_clr_o,
          bridge_dest_addr_clr_o, bridge_dest_ROB_clr_o
        );
      end
    end
  end

  // Stop sim
  initial begin
    repeat (300) @(posedge clk);
    $display("TB finished.");
    $finish;
  end

endmodule
