// =============================================================
// tb_udf_pkg.svh — Shared typedefs, macros, and utilities
// =============================================================

`ifndef TB_UDF_PKG_SVH
`define TB_UDF_PKG_SVH

package tb_udf_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    // ---- Clock parameters ----
    parameter CLK_PERIOD = 4;  // ns

    // ---- AXI4 Transaction Types ----
    typedef enum bit {
        AXI_WRITE = 1'b0,
        AXI_READ  = 1'b1
    } axi4_tlm_type_e;

    // ---- AXI4 Burst Types ----
    typedef enum bit [1:0] {
        AXI_BURST_FIXED = 2'b00,
        AXI_BURST_INCR  = 2'b01,
        AXI_BURST_WRAP  = 2'b10
    } axi4_burst_type_e;

    // ---- AXI4 Response Codes ----
    typedef enum bit [1:0] {
        AXI_RESP_OKAY   = 2'b00,
        AXI_RESP_EXOKAY = 2'b01,
        AXI_RESP_SLVERR = 2'b10,
        AXI_RESP_DECERR = 2'b11
    } axi4_resp_e;

    // ---- Address region identifiers ----
    typedef enum bit {
        ADDR_REGION_DMEM = 1'b0,
        ADDR_REGION_IMEM = 1'b1
    } addr_region_e;

    // ---- ULP comparison for FPU (same as original testbench) ----
    function automatic longint ulp_diff(logic [63:0] a, logic [63:0] b);
        longint ia, ib;
        ia = longint'(a);
        ib = longint'(b);
        if (ia < 0) ia = 64'h8000_0000_0000_0000 - ia;
        if (ib < 0) ib = 64'h8000_0000_0000_0000 - ib;
        ulp_diff = (ia > ib) ? (ia - ib) : (ib - ia);
    endfunction

    // ---- Count lines in a file (for instruction count) ----
    function automatic int count_lines(string filename);
        int fd;
        int line_count;
        string line;
        line_count = 0;
        fd = $fopen(filename, "r");
        if (fd == 0) begin
            return -1;
        end
        while (!$feof(fd)) begin
            if ($fgets(line, fd)) begin
                // Check if line contains any non-whitespace characters
                int has_content = 0;
                for (int i = 0; i < line.len(); i++) begin
                    if (line[i] != " " && line[i] != "\t" && line[i] != "\n" && line[i] != "\r") begin
                        has_content = 1;
                        break;
                    end
                end
                if (has_content)
                    line_count++;
            end
        end
        $fclose(fd);
        return line_count;
    endfunction

endpackage : tb_udf_pkg

`endif
