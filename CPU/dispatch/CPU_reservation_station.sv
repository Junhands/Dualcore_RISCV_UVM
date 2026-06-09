module CPU_reservation_station #(parameter NO_RESERV = 5) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        en,
    input  logic        stall,
    input  logic        hold,

    // Common bus
    input  logic [31:0] instr_i,
    input  logic [12:0] pc_i,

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

    input  logic [4:0]  rd_addr_clr,
    input  logic [4:0]  rd_ROB_clr,
    input  logic        rd_clr,

    input  logic [4:0]  rd_addr_FPU_clr,
    input  logic [4:0]  rd_ROB_FPU_clr,
    input  logic        rd_FPU_clr,

    output logic [31:0] instr_o,
    output logic [12:0] pc_o,
    output logic [4:0]  wr_addr_tag_o,

    output logic [4:0]  rd_addr_o,
    output logic [4:0]  rs1_tag_o,
    output logic [4:0]  rs1_addr_o,
    output logic [4:0]  rs2_tag_o,
    output logic [4:0]  rs2_addr_o,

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
        logic [31:0] instr;
        logic [12:0] pc;
        logic        busy;
        logic [7:0]  seq;  // insertion sequence number for in-order issue
    } reserv_type;

    logic [7:0] seq_counter;  // global insertion counter

    // Module-level temporaries for always_comb min-seq search
    logic [7:0] ms_min_seq;
    int         ms_min_idx;
    logic       ms_found;
    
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
            seq_counter <= 8'd1;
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
                reserv_arr[write_idx].rs1_busy   <= rs1_busy_i & rs1_exist_i
                                                   & !(rd_clr     & (rs1_addr_i == rd_addr_clr) & (rs1_tag_i == rd_ROB_clr))
                                                   & !(rd_FPU_clr & (rs1_addr_i == rd_addr_FPU_clr) & (rs1_tag_i == rd_ROB_FPU_clr));
    
                reserv_arr[write_idx].rs2_addr   <= rs2_addr_i;
                reserv_arr[write_idx].rs2_tag    <= rs2_tag_i;
                reserv_arr[write_idx].rs2_exist  <= rs2_exist_i;
                reserv_arr[write_idx].rs2_busy   <= rs2_busy_i & rs2_exist_i
                                                   & !(rd_clr     & (rs2_addr_i == rd_addr_clr) & (rs2_tag_i == rd_ROB_clr))
                                                   & !(rd_FPU_clr & (rs2_addr_i == rd_addr_FPU_clr) & (rs2_tag_i == rd_ROB_FPU_clr));
    
                reserv_arr[write_idx].instr      <= instr_i;
                reserv_arr[write_idx].pc         <= pc_i;
                reserv_arr[write_idx].busy       <= 1'b1;
                reserv_arr[write_idx].seq        <= seq_counter;
                seq_counter                      <= seq_counter + 8'd1;
            end

            // 2) WAKE-UP (CDB clear) cho các entry hiện có (không ghi) ----
            if (rd_clr) begin
                for (int i = 0; i < NO_RESERV; i++) begin
                    if (reserv_arr[i].busy) begin
                        if (reserv_arr[i].rs1_exist & reserv_arr[i].rs1_busy & (reserv_arr[i].rs1_addr == rd_addr_clr) & (reserv_arr[i].rs1_tag == rd_ROB_clr)) begin
                            reserv_arr[i].rs1_busy <= 1'b0;
                        end
    
                        if (reserv_arr[i].rs2_exist & reserv_arr[i].rs2_busy & (reserv_arr[i].rs2_addr == rd_addr_clr) & (reserv_arr[i].rs2_tag == rd_ROB_clr)) begin
                            reserv_arr[i].rs2_busy <= 1'b0;
                        end
                    end
                end
            end

            if (rd_FPU_clr) begin
                for (int i = 0; i < NO_RESERV; i++) begin
                    if (reserv_arr[i].busy) begin
                        if (reserv_arr[i].rs1_busy & reserv_arr[i].rs1_exist & (reserv_arr[i].rs1_addr == rd_addr_FPU_clr) & (reserv_arr[i].rs1_tag == rd_ROB_FPU_clr)) begin
                            reserv_arr[i].rs1_busy <= 1'b0;
                        end

                        if (reserv_arr[i].rs2_busy & reserv_arr[i].rs2_exist & (reserv_arr[i].rs2_addr == rd_addr_FPU_clr) & (reserv_arr[i].rs2_tag == rd_ROB_FPU_clr)) begin
                            reserv_arr[i].rs2_busy <= 1'b0;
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

    always_comb begin
        instr_o       = '0;
        pc_o          = '0;
        read_idx      = '0;
        read_valid    = 1'b0;
        wr_addr_tag_o = '0;
        rd_addr_o     = '0;
        rs1_tag_o     = '0;
        rs1_addr_o    = '0;
        rs2_tag_o     = '0;
        rs2_addr_o    = '0;
        ms_min_seq    = 8'hFF;
        ms_min_idx    = 0;
        ms_found      = 1'b0;

        // Step 1: Find busy entry with minimum sequence number (oldest instruction)
        for (int i = 0; i < NO_RESERV; i++) begin
            if (reserv_arr[i].busy) begin
                if (!ms_found || reserv_arr[i].seq < ms_min_seq) begin
                    ms_min_seq = reserv_arr[i].seq;
                    ms_min_idx = i;
                    ms_found   = 1'b1;
                end
            end
        end

        // Step 2: Issue only if the oldest entry has all sources ready
        if (ms_found) begin
            if (~reserv_arr[ms_min_idx].rs1_busy & ~reserv_arr[ms_min_idx].rs2_busy) begin
                instr_o       = reserv_arr[ms_min_idx].instr;
                pc_o          = reserv_arr[ms_min_idx].pc;
                wr_addr_tag_o = (reserv_arr[ms_min_idx].rd_exist) ? reserv_arr[ms_min_idx].rd_ROB_tag : 5'd0;
                rd_addr_o     = (reserv_arr[ms_min_idx].rd_exist) ? reserv_arr[ms_min_idx].rd_addr    : 5'd0;
                rs1_tag_o     = (reserv_arr[ms_min_idx].rs1_exist) ? reserv_arr[ms_min_idx].rs1_tag   : 5'd0;
                rs1_addr_o    = (reserv_arr[ms_min_idx].rs1_exist) ? reserv_arr[ms_min_idx].rs1_addr  : 5'd0;
                rs2_tag_o     = (reserv_arr[ms_min_idx].rs2_exist) ? reserv_arr[ms_min_idx].rs2_tag   : 5'd0;
                rs2_addr_o    = (reserv_arr[ms_min_idx].rs2_exist) ? reserv_arr[ms_min_idx].rs2_addr  : 5'd0;
                read_idx      = ms_min_idx;
                read_valid    = 1'b1;
            end
            // Oldest not ready → stall (do not skip to younger instruction)
        end
    end

    always @(negedge clk) begin
        if (rst_n) begin
            $display("[DEBUG_CPU_RS_TICK] Time=%0t clk=0 rst_n=%0b en=%0b write_valid=%0b write_idx=%0d busy=%b ms_found=%0b ms_min_idx=%0d read_valid=%0b read_idx=%0d instr_o=0x%08h", 
                $time, rst_n, en, write_valid, write_idx, busy_vec, ms_found, ms_min_idx, read_valid, read_idx, instr_o);
            for (int i=0; i<NO_RESERV; i++) begin
                if (reserv_arr[i].busy) begin
                    $display("    arr[%0d]: instr=0x%08h pc=%0h seq=%0d rs1_busy=%0b rs2_busy=%0b rd_addr=%0d rd_tag=%0d", 
                        i, reserv_arr[i].instr, reserv_arr[i].pc, reserv_arr[i].seq, reserv_arr[i].rs1_busy, reserv_arr[i].rs2_busy, reserv_arr[i].rd_addr, reserv_arr[i].rd_ROB_tag);
                end
            end
        end
    end

endmodule: CPU_reservation_station
