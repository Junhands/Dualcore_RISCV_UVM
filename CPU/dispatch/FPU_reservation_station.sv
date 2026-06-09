module FPU_reservation_station #(parameter NO_RESERV = 5) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        en,
    input  logic        stall,
    input  logic        hold,

    // Common bus
    input  logic [31:0] instr_i,

    input  logic [4:0]  rd_addr_i,
    input  logic        rd_exist_i,
    input  logic [4:0]  rd_ROB_tag_i,

    input  logic [4:0]  rs1_addr_i,
    input  logic [4:0]  rs1_tag_i,
    input  logic        rs1_exist_i,
    input  logic        rs1_busy_i,

    input  logic [4:0]  rs2_addr_i,
    input  logic [4:0]  rs2_tag_i,
    input  logic        rs2_exist_i,
    input  logic        rs2_busy_i,

    input  logic [4:0]  rs3_addr_i,
    input  logic [4:0]  rs3_tag_i,
    input  logic        rs3_exist_i,
    input  logic        rs3_busy_i,

    input  logic [4:0]  rd_addr_clr,
    input  logic [4:0]  rd_ROB_clr,
    input  logic        rd_clr,

    input  logic [4:0]  rd_addr_CPU_clr,
    input  logic [4:0]  rd_ROB_CPU_clr,
    input  logic        rd_CPU_clr,

    output logic [31:0] instr_o,
    output logic [4:0]  wr_addr_tag_o,

    output logic [4:0]  rd_tag_o,
    output logic [4:0]  rd_addr_o,
    output logic [4:0]  rs1_tag_o,
    output logic [4:0]  rs1_addr_o,
    output logic        rs1_exist_o,
    output logic [4:0]  rs2_tag_o,
    output logic [4:0]  rs2_addr_o,
    output logic [4:0]  rs3_tag_o,
    output logic [4:0]  rs3_addr_o,

    output logic        all_busy
);
    timeunit 1ns; timeprecision 1ps;

    `ifdef DEBUG_EN
        logic [4:0]  rd_addr_debug[NO_RESERV];
        logic        rd_exist_debug[NO_RESERV];
        logic [4:0]  rd_ROB_tag_debug[NO_RESERV];
        logic [4:0]  rs1_addr_debug[NO_RESERV];
        logic [4:0]  rs1_tag_debug[NO_RESERV];
        logic        rs1_exist_debug[NO_RESERV];
        logic        rs1_busy_debug[NO_RESERV];
        logic [4:0]  rs2_addr_debug[NO_RESERV];
        logic [4:0]  rs2_tag_debug[NO_RESERV];
        logic        rs2_exist_debug[NO_RESERV];
        logic        rs2_busy_debug[NO_RESERV];
        logic [4:0]  rs3_addr_debug[NO_RESERV];
        logic [4:0]  rs3_tag_debug[NO_RESERV];
        logic        rs3_exist_debug[NO_RESERV];
        logic        rs3_busy_debug[NO_RESERV];
        logic [31:0] instr_debug[NO_RESERV];
        logic        busy_debug[NO_RESERV];
    `endif
    
    typedef struct packed {
        logic [4:0]  rd_addr;
        logic        rd_exist;
        logic [4:0]  rd_ROB_tag;
        logic [4:0]  rs1_addr;
        logic [4:0]  rs1_tag;
        logic        rs1_exist;
        logic        rs1_busy;
        logic [4:0]  rs2_addr;
        logic [4:0]  rs2_tag;
        logic        rs2_exist;
        logic        rs2_busy;
        logic [4:0]  rs3_addr;
        logic [4:0]  rs3_tag;
        logic        rs3_exist;
        logic        rs3_busy;
        logic [31:0] instr;
        logic        busy;
    } reserv_type;
    
    reserv_type                   reserv_arr[NO_RESERV];
    logic [$clog2(NO_RESERV)-1:0] write_idx;
    logic                         write_valid;
    logic [$clog2(NO_RESERV)-1:0] read_idx;
    logic                         read_valid;
    wire  [(NO_RESERV-1):0]       busy_vec;

    logic [$clog2(NO_RESERV)-1:0] read_idx_q;
    logic                         issued_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (~rst_n) begin
            issued_q   <= 1'b0;
            read_idx_q <= '0;
        end
        else begin
            issued_q   <= read_valid & (~stall | all_busy) & ~hold;
            read_idx_q <= read_idx;
        end
    end
    
    `ifdef DEBUG_EN
        genvar i_debug;
        generate
            for (i_debug = 0; i_debug < NO_RESERV; i_debug = i_debug + 1) begin
                assign rd_addr_debug[i_debug] = reserv_arr[i_debug].rd_addr;
                assign rd_exist_debug[i_debug] = reserv_arr[i_debug].rd_exist;
                assign rd_ROB_tag_debug[i_debug] = reserv_arr[i_debug].rd_ROB_tag;
                assign rs1_addr_debug[i_debug] = reserv_arr[i_debug].rs1_addr;
                assign rs1_tag_debug[i_debug] = reserv_arr[i_debug].rs1_tag;
                assign rs1_exist_debug[i_debug] = reserv_arr[i_debug].rs1_exist;
                assign rs1_busy_debug[i_debug] = reserv_arr[i_debug].rs1_busy;
                assign rs2_addr_debug[i_debug] = reserv_arr[i_debug].rs2_addr;
                assign rs2_tag_debug[i_debug] = reserv_arr[i_debug].rs2_tag;
                assign rs2_exist_debug[i_debug] = reserv_arr[i_debug].rs2_exist;
                assign rs2_busy_debug[i_debug] = reserv_arr[i_debug].rs2_busy;
                assign rs3_addr_debug[i_debug] = reserv_arr[i_debug].rs3_addr;
                assign rs3_tag_debug[i_debug] = reserv_arr[i_debug].rs3_tag;
                assign rs3_exist_debug[i_debug] = reserv_arr[i_debug].rs3_exist;
                assign rs3_busy_debug[i_debug] = reserv_arr[i_debug].rs3_busy;
                assign instr_debug[i_debug] = reserv_arr[i_debug].instr;
                assign busy_debug[i_debug] = reserv_arr[i_debug].busy;
            end
        endgenerate
    `endif
    
    generate
        genvar i_busy;
        for (i_busy = 0; i_busy < NO_RESERV; i_busy++) begin
            assign busy_vec[i_busy] = reserv_arr[i_busy].busy;
        end
    endgenerate
    
    assign all_busy = &busy_vec;

    always_comb begin
        write_idx   = '0;
        write_valid = 1'b0;
    
        for (int i = (NO_RESERV-1); i >= 0; i--) begin
            if (!reserv_arr[i].busy) begin
                if (i == 0) begin
                    write_idx   = 0;
                    write_valid = 1'b1;
                    break;
                end
                else if (reserv_arr[i-1].busy) begin
                    write_idx   = i;
                    write_valid = 1'b1;
                    break;
                end
            end
        end
    end

    always_ff @(negedge clk, negedge rst_n) begin
        if (~rst_n) begin
            reserv_arr <= '{default: '0};
        end
        else begin
            // 1) WRITE NEW ENTRY (ưu tiên index lớn nhất) ----
            if (en & write_valid) begin
                // khi ghi, nếu rd_clr cùng cycle và addr trùng, clear rs?_busy ngay
                reserv_arr[write_idx].rd_addr    <= rd_addr_i;
                reserv_arr[write_idx].rd_exist   <= rd_exist_i;
                reserv_arr[write_idx].rd_ROB_tag <= rd_ROB_tag_i;
    
                reserv_arr[write_idx].rs1_addr   <= rs1_addr_i;
                reserv_arr[write_idx].rs1_tag    <= rs1_tag_i;
                reserv_arr[write_idx].rs1_exist  <= rs1_exist_i;
                reserv_arr[write_idx].rs1_busy   <= (rs1_busy_i 
                                                   & !(rd_clr      & rs1_exist_i & (rs1_addr_i == rd_addr_clr) & (rs1_tag_i == rd_ROB_clr))
                                                   & !(rd_CPU_clr  & ~rs1_exist_i & (instr_i[6:0] != 7'b0100111) & (rs1_addr_i == rd_addr_CPU_clr) & (rs1_tag_i == rd_ROB_CPU_clr)));
    
                reserv_arr[write_idx].rs2_addr   <= rs2_addr_i;
                reserv_arr[write_idx].rs2_tag    <= rs2_tag_i;
                reserv_arr[write_idx].rs2_exist  <= rs2_exist_i;
                reserv_arr[write_idx].rs2_busy   <= rs2_busy_i & rs2_exist_i & !(rd_clr & (rs2_addr_i == rd_addr_clr) & (rs2_tag_i == rd_ROB_clr));

                reserv_arr[write_idx].rs3_addr   <= rs3_addr_i;
                reserv_arr[write_idx].rs3_tag    <= rs3_tag_i;
                reserv_arr[write_idx].rs3_exist  <= rs3_exist_i;
                reserv_arr[write_idx].rs3_busy   <= rs3_busy_i & rs3_exist_i & !(rd_clr & (rs3_addr_i == rd_addr_clr) & (rs3_tag_i == rd_ROB_clr));
    
                reserv_arr[write_idx].instr      <= instr_i;
                reserv_arr[write_idx].busy       <= 1'b1;
            end
    
            // 2) WAKE-UP (CDB clear) cho các entry hiện có (không ghi) ----
            if (rd_clr) begin
                for (int i = 0; i < NO_RESERV; i++) begin
                    if (reserv_arr[i].busy) begin
                        if (reserv_arr[i].rs1_busy & (reserv_arr[i].rs1_addr == rd_addr_clr) & (reserv_arr[i].rs1_tag == rd_ROB_clr)) begin
                            reserv_arr[i].rs1_busy <= 1'b0;
                        end
    
                        if (reserv_arr[i].rs2_exist & reserv_arr[i].rs2_busy & (reserv_arr[i].rs2_addr == rd_addr_clr) & (reserv_arr[i].rs2_tag == rd_ROB_clr)) begin
                            reserv_arr[i].rs2_busy <= 1'b0;
                        end
    
                        if (reserv_arr[i].rs3_exist & reserv_arr[i].rs3_busy & (reserv_arr[i].rs3_addr == rd_addr_clr) & (reserv_arr[i].rs3_tag == rd_ROB_clr)) begin
                            reserv_arr[i].rs3_busy <= 1'b0;
                        end
                    end
                end
            end
            
            if (rd_CPU_clr) begin
                for (int i = 0; i < NO_RESERV; i++) begin
                    if (reserv_arr[i].busy) begin
                        if (~reserv_arr[i].rs1_exist & reserv_arr[i].rs1_busy & (reserv_arr[i].instr[6:0] != 7'b0100111) & (reserv_arr[i].rs1_addr == rd_addr_CPU_clr) & (reserv_arr[i].rs1_tag == rd_ROB_CPU_clr)) begin
                            reserv_arr[i].rs1_busy <= 1'b0;
                        end
                    end
                end
            end
    
            // 3) ISSUE CLEAR (clear entry that was issued last cycle)
            if (issued_q) begin
                reserv_arr[read_idx_q] <= '0;
            end
        end
    end

    always @(negedge clk) begin
        if (rst_n) begin
            $display("[DEBUG_FPU_RS_TICK] Time=%0t clk=%0b rst_n=%0b stall=%0b hold=%0b read_valid=%0b read_idx=%0d busy=%0b instr=0x%08h", 
                $time, clk, rst_n, stall, hold, read_valid, read_idx, reserv_arr[read_idx].busy, reserv_arr[read_idx].instr);
        end
    end

    always_comb begin
        instr_o       = '0;
        read_idx      = 3'd0;
        read_valid    = 1'b0;
        wr_addr_tag_o = '0;
        rd_tag_o      = '0;
        rd_addr_o     = '0;
        rs1_tag_o     = '0;
        rs1_addr_o    = '0;
        rs1_exist_o   = '0;
        rs2_tag_o     = '0;
        rs2_addr_o    = '0;
        rs3_tag_o     = '0;
        rs3_addr_o    = '0;

        for (int i = 0; i < NO_RESERV; i++) begin
            if (reserv_arr[i].busy & ~reserv_arr[i].rs1_busy & ~reserv_arr[i].rs2_busy & ~reserv_arr[i].rs3_busy) begin
                instr_o       = reserv_arr[i].instr;
                wr_addr_tag_o = (reserv_arr[i].instr[6:0] != 7'b0100111) ? reserv_arr[i].rd_ROB_tag : 5'd0;
                rd_tag_o      = (reserv_arr[i].rd_exist == 1'b1) ? reserv_arr[i].rd_ROB_tag : 5'd0;
                rd_addr_o     = (reserv_arr[i].rd_exist == 1'b1) ? reserv_arr[i].rd_addr : 5'd0;
                rs1_tag_o     = reserv_arr[i].rs1_tag;
                rs1_addr_o    = reserv_arr[i].rs1_addr;
                rs1_exist_o   = reserv_arr[i].rs1_exist;
                rs2_tag_o     = (reserv_arr[i].rs2_exist == 1'b1) ? reserv_arr[i].rs2_tag : 5'd0;
                rs2_addr_o    = (reserv_arr[i].rs2_exist == 1'b1) ? reserv_arr[i].rs2_addr : 5'd0;
                rs3_tag_o     = (reserv_arr[i].rs3_exist == 1'b1) ? reserv_arr[i].rs3_tag : 5'd0;
                rs3_addr_o    = (reserv_arr[i].rs3_exist == 1'b1) ? reserv_arr[i].rs3_addr : 5'd0;
                read_idx      = i;
                read_valid    = 1'b1;
                break;
            end
        end
    end

endmodule: FPU_reservation_station