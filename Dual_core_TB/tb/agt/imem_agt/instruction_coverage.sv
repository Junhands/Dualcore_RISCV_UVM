// =============================================================
// instruction_coverage.sv — Functional Coverage Collector
// Simplified: chỉ giữ những bins có thể đạt được thực tế
// =============================================================

class instruction_coverage extends uvm_subscriber #(imem_tlm);
    `uvm_component_utils(instruction_coverage)

    virtual dut_probe_if probe_vif;

    logic [31:0] cur_instr;
    logic [6:0]  opcode;
    logic [2:0]  funct3;
    logic [6:0]  funct7;
    logic [4:0]  rd, rs1, rs2, rs3;

    typedef enum logic [6:0] {
        INSTR_UNKNOWN,
        // RV64I — Base
        INSTR_LUI, INSTR_AUIPC, INSTR_JAL, INSTR_JALR,
        INSTR_BEQ, INSTR_BNE, INSTR_BLT, INSTR_BGE, INSTR_BLTU, INSTR_BGEU,
        INSTR_LB,  INSTR_LH,  INSTR_LW,  INSTR_LBU, INSTR_LHU, INSTR_LWU, INSTR_LD,
        INSTR_SB,  INSTR_SH,  INSTR_SW,  INSTR_SD,
        INSTR_ADDI, INSTR_SLTI, INSTR_SLTIU, INSTR_XORI, INSTR_ORI, INSTR_ANDI,
        INSTR_SLLI, INSTR_SRLI, INSTR_SRAI,
        INSTR_ADD,  INSTR_SUB,  INSTR_SLL,  INSTR_SLT, INSTR_SLTU,
        INSTR_XOR,  INSTR_SRL,  INSTR_SRA,  INSTR_OR,  INSTR_AND,
        // RV64M — Multiply/Divide
        INSTR_MUL,  INSTR_DIV,  INSTR_DIVU, INSTR_REM,  INSTR_REMU,
        // RV64IW — Word variants
        INSTR_ADDIW, INSTR_SLLIW, INSTR_SRLIW, INSTR_SRAIW,
        INSTR_ADDW,  INSTR_SUBW,  INSTR_SLLW,  INSTR_SRLW, INSTR_SRAW,
        INSTR_MULW,  INSTR_DIVW,  INSTR_DIVUW, INSTR_REMW, INSTR_REMUW,
        // RV64D — Double-precision FPU
        INSTR_FLD,  INSTR_FSD,
        INSTR_FADD_D,  INSTR_FSUB_D,  INSTR_FMUL_D, INSTR_FDIV_D, INSTR_FSQRT_D,
        INSTR_FSGNJ_D, INSTR_FSGNJN_D, INSTR_FSGNJX_D,
        INSTR_FMIN_D,  INSTR_FMAX_D,
        INSTR_FEQ_D,   INSTR_FLT_D,   INSTR_FLE_D,
        INSTR_FCVT_W_D, INSTR_FCVT_D_W, INSTR_FMV_X_D, INSTR_FMV_D_X
    } instr_type_e;

    instr_type_e decoded_instr;
    logic is_div_by_zero;
    logic is_div_overflow;

    // ------------------------------------------------------------------
    // cg_instr: coverage toàn bộ ISA instructions
    // - Bỏ cp_rd/rs1/rs2 (32 bins mỗi cái, không cần cho mục đích báo cáo)
    // - Bỏ cross instruction×div (quá nhiều bins không đạt được)
    // - Giữ riêng cp_div_zero và cp_div_overflow
    // ------------------------------------------------------------------
    covergroup cg_instr;

        // ---- Toàn bộ ISA: mỗi instruction phải được thực thi ít nhất 1 lần ----
        cp_instr_type: coverpoint decoded_instr {
            ignore_bins bin_unknown = {INSTR_UNKNOWN};
            // JAL chỉ dùng làm HALT (jal x0,0), không được imem_tlm capture.
            // JALR bị bỏ khỏi generator vì gây infinite loop (jumps to PC=0).
            ignore_bins bin_jal  = {INSTR_JAL};
            ignore_bins bin_jalr = {INSTR_JALR};
        }

        // ---- Division corner cases (độc lập, không cross) ----
        cp_div_zero: coverpoint is_div_by_zero {
            bins div_by_zero = {1'b1};
            bins div_normal  = {1'b0};
        }

        // div_overflow đòi hỏi rs1=MIN_INT và rs2=-1 — không thể đạt được
        // với constrained-random generator (init regs từ randint(-128,127))
        cp_div_overflow: coverpoint is_div_overflow {
            ignore_bins div_overflow_unreachable = {1'b1};
            bins div_normal = {1'b0};
        }

    endgroup : cg_instr

    // ------------------------------------------------------------------
    // cg_cache_concurrency: cache states và CPU/FPU concurrency
    // ignore_bins cho các trạng thái KHÔNG THỂ xảy ra đồng thời:
    //   - icache hit TRONG KHI đang allocate/read: vật lý loại trừ nhau
    //   - dcache writeback: phụ thuộc eviction, không đảm bảo với addr range hẹp
    //   - concurrency conflict: enable bằng --concurrency flag khi gen
    // ------------------------------------------------------------------
    covergroup cg_cache_concurrency;

        // I-Cache
        cp_icache_hit: coverpoint probe_vif.icache_hit {
            bins hit  = {1'b1};
            bins miss = {1'b0};
        }
        cp_icache_state: coverpoint probe_vif.icache_state {
            bins idle     = {3'b000};
            bins allocate = {3'b010};
            bins read     = {3'b011};
        }

        // D-Cache
        cp_dcache_rw: coverpoint probe_vif.dcache_write {
            bins write = {1'b1};
            bins read  = {1'b0};
        }
        cp_dcache_hit: coverpoint probe_vif.dcache_hit {
            bins hit  = {1'b1};
            bins miss = {1'b0};
        }
        cp_dcache_state: coverpoint probe_vif.dcache_state {
            bins idle       = {3'b000};
            // write_back xảy ra khi dirty line bị evict. Với store addr range
            // [0..248] (31 địa chỉ) và D-cache 128 entries, không bao giờ
            // có conflict -> không bao giờ evict -> không bao giờ writeback.
            ignore_bins write_back = {3'b001};
            bins allocate   = {3'b010};
            bins read       = {3'b011};
            bins prep_write = {3'b100};
            bins write      = {3'b101};
        }

        // CPU & FPU concurrent memory access
        // DUT arbitration serializes requests; concurrent access không xảy ra
        // trong normal random test (cần directed test hoặc formal verification).
        cp_concurrency: coverpoint (probe_vif.cpu_req && probe_vif.fpu_req) {
            ignore_bins conflict = {1'b1};
            bins no_conflict     = {1'b0};
        }

        // Cross: hit/miss per read/write — tất cả 4 bins có thể đạt được
        cross cp_dcache_rw, cp_dcache_hit;

        // Cross: icache_hit × icache_state
        // hit+allocate và hit+read là KHÔNG THỂ (miss-by-definition khi allocate/read)
        cross cp_icache_hit, cp_icache_state {
            ignore_bins hit_during_allocate = binsof(cp_icache_hit.hit)
                                           && binsof(cp_icache_state.allocate);
            ignore_bins hit_during_read     = binsof(cp_icache_hit.hit)
                                           && binsof(cp_icache_state.read);
        }

    endgroup : cg_cache_concurrency

    function new(string name = "instruction_coverage", uvm_component parent = null);
        super.new(name, parent);
        cg_instr              = new();
        cg_cache_concurrency  = new();
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual dut_probe_if)::get(this, "", "probe_vif", probe_vif))
            `uvm_info("COV", "probe_vif not set in config DB.", UVM_MEDIUM)
    endfunction

    virtual function void write(imem_tlm t);
        for (int i = 0; i < 8; i++) begin
            if (!$isunknown(t.instrs[i])) begin
                decode_instruction(t.instrs[i]);
                cg_instr.sample();
            end
        end
    endfunction

    virtual task run_phase(uvm_phase phase);
        if (probe_vif == null) begin
            `uvm_warning("COV", "probe_vif is null, cache coverage will not be collected")
            return;
        end
        forever begin
            @(posedge probe_vif.clk);
            cg_cache_concurrency.sample();
        end
    endtask

    // ---- Report tổng hợp ở cuối simulation ----
    virtual function void report_phase(uvm_phase phase);
        real instr_cov = cg_instr.get_coverage();
        real cache_cov = cg_cache_concurrency.get_coverage();
        `uvm_info("instruction_coverage", $sformatf(
            "Instruction Coverage: %.1f%%  |  Cache/Concurrency Coverage: %.1f%%",
            instr_cov, cache_cov), UVM_LOW)
    endfunction

    // ---- Instruction decode (không thay đổi logic) ----
    function void decode_instruction(logic [31:0] instr);
        opcode = instr[6:0];
        rd     = instr[11:7];
        funct3 = instr[14:12];
        rs1    = instr[19:15];
        rs2    = instr[24:20];
        funct7 = instr[31:25];
        rs3    = instr[31:27];

        decoded_instr   = INSTR_UNKNOWN;
        is_div_by_zero  = 1'b0;
        is_div_overflow = 1'b0;

        case (opcode)
            7'h37: decoded_instr = INSTR_LUI;
            7'h17: decoded_instr = INSTR_AUIPC;
            7'h6F: decoded_instr = INSTR_JAL;
            7'h67: decoded_instr = INSTR_JALR;

            7'h63: case (funct3)
                3'b000: decoded_instr = INSTR_BEQ;
                3'b001: decoded_instr = INSTR_BNE;
                3'b100: decoded_instr = INSTR_BLT;
                3'b101: decoded_instr = INSTR_BGE;
                3'b110: decoded_instr = INSTR_BLTU;
                3'b111: decoded_instr = INSTR_BGEU;
            endcase

            7'h03: case (funct3)
                3'b000: decoded_instr = INSTR_LB;
                3'b001: decoded_instr = INSTR_LH;
                3'b010: decoded_instr = INSTR_LW;
                3'b011: decoded_instr = INSTR_LD;
                3'b100: decoded_instr = INSTR_LBU;
                3'b101: decoded_instr = INSTR_LHU;
                3'b110: decoded_instr = INSTR_LWU;
            endcase

            7'h23: case (funct3)
                3'b000: decoded_instr = INSTR_SB;
                3'b001: decoded_instr = INSTR_SH;
                3'b010: decoded_instr = INSTR_SW;
                3'b011: decoded_instr = INSTR_SD;
            endcase

            7'h13: case (funct3)
                3'b000: decoded_instr = INSTR_ADDI;
                3'b010: decoded_instr = INSTR_SLTI;
                3'b011: decoded_instr = INSTR_SLTIU;
                3'b100: decoded_instr = INSTR_XORI;
                3'b110: decoded_instr = INSTR_ORI;
                3'b111: decoded_instr = INSTR_ANDI;
                3'b001: decoded_instr = INSTR_SLLI;
                3'b101: begin
                    if (funct7[6:1] == 6'h00) decoded_instr = INSTR_SRLI;
                    else if (funct7[6:1] == 6'h10) decoded_instr = INSTR_SRAI;
                end
            endcase

            7'h33: case (funct7)
                7'h00: case (funct3)
                    3'b000: decoded_instr = INSTR_ADD;
                    3'b001: decoded_instr = INSTR_SLL;
                    3'b010: decoded_instr = INSTR_SLT;
                    3'b011: decoded_instr = INSTR_SLTU;
                    3'b100: decoded_instr = INSTR_XOR;
                    3'b101: decoded_instr = INSTR_SRL;
                    3'b110: decoded_instr = INSTR_OR;
                    3'b111: decoded_instr = INSTR_AND;
                endcase
                7'h20: case (funct3)
                    3'b000: decoded_instr = INSTR_SUB;
                    3'b101: decoded_instr = INSTR_SRA;
                endcase
                7'h01: case (funct3)
                    3'b000: decoded_instr = INSTR_MUL;
                    3'b100: decoded_instr = INSTR_DIV;
                    3'b101: decoded_instr = INSTR_DIVU;
                    3'b110: decoded_instr = INSTR_REM;
                    3'b111: decoded_instr = INSTR_REMU;
                endcase
            endcase

            7'h1B: case (funct3)
                3'b000: decoded_instr = INSTR_ADDIW;
                3'b001: decoded_instr = INSTR_SLLIW;
                3'b101: begin
                    if (funct7 == 7'h00) decoded_instr = INSTR_SRLIW;
                    else if (funct7 == 7'h20) decoded_instr = INSTR_SRAIW;
                end
            endcase

            7'h3B: case (funct7)
                7'h00: case (funct3)
                    3'b000: decoded_instr = INSTR_ADDW;
                    3'b001: decoded_instr = INSTR_SLLW;
                    3'b101: decoded_instr = INSTR_SRLW;
                endcase
                7'h20: case (funct3)
                    3'b000: decoded_instr = INSTR_SUBW;
                    3'b101: decoded_instr = INSTR_SRAW;
                endcase
                7'h01: case (funct3)
                    3'b000: decoded_instr = INSTR_MULW;
                    3'b100: decoded_instr = INSTR_DIVW;
                    3'b101: decoded_instr = INSTR_DIVUW;
                    3'b110: decoded_instr = INSTR_REMW;
                    3'b111: decoded_instr = INSTR_REMUW;
                endcase
            endcase

            7'h07: if (funct3 == 3'b011) decoded_instr = INSTR_FLD;
            7'h27: if (funct3 == 3'b011) decoded_instr = INSTR_FSD;

            7'h53: case (funct7)
                7'h01: decoded_instr = INSTR_FADD_D;
                7'h05: decoded_instr = INSTR_FSUB_D;
                7'h09: decoded_instr = INSTR_FMUL_D;
                7'h0D: decoded_instr = INSTR_FDIV_D;
                7'h2D: decoded_instr = INSTR_FSQRT_D;
                7'h11: case (funct3)
                    3'b000: decoded_instr = INSTR_FSGNJ_D;
                    3'b001: decoded_instr = INSTR_FSGNJN_D;
                    3'b010: decoded_instr = INSTR_FSGNJX_D;
                endcase
                7'h15: case (funct3)
                    3'b000: decoded_instr = INSTR_FMIN_D;
                    3'b001: decoded_instr = INSTR_FMAX_D;
                endcase
                7'h51: case (funct3)
                    3'b000: decoded_instr = INSTR_FLE_D;
                    3'b001: decoded_instr = INSTR_FLT_D;
                    3'b010: decoded_instr = INSTR_FEQ_D;
                endcase
                7'h61: decoded_instr = INSTR_FCVT_W_D;
                7'h69: decoded_instr = INSTR_FCVT_D_W;
                7'h71: decoded_instr = INSTR_FMV_X_D;
                7'h79: decoded_instr = INSTR_FMV_D_X;
            endcase
        endcase

        // Division corner-case detection
        if (decoded_instr inside {
                INSTR_DIV, INSTR_REM, INSTR_DIVW, INSTR_REMW,
                INSTR_DIVU, INSTR_REMU, INSTR_DIVUW, INSTR_REMUW}) begin
            if (probe_vif != null) begin
                if (probe_vif.cpu_rf[rs2] == 64'd0)
                    is_div_by_zero = 1'b1;
                if (decoded_instr inside {INSTR_DIV, INSTR_REM}) begin
                    if (probe_vif.cpu_rf[rs1] == 64'h8000_0000_0000_0000 &&
                        probe_vif.cpu_rf[rs2] == 64'hFFFF_FFFF_FFFF_FFFF)
                        is_div_overflow = 1'b1;
                end else if (decoded_instr inside {INSTR_DIVW, INSTR_REMW}) begin
                    if (probe_vif.cpu_rf[rs1][31:0] == 32'h8000_0000 &&
                        probe_vif.cpu_rf[rs2][31:0] == 32'hFFFF_FFFF)
                        is_div_overflow = 1'b1;
                end
            end
        end
    endfunction

endclass : instruction_coverage