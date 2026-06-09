// =============================================================
// reference_model.sv — RV64IMD Software Reference Model
// Copied from Dual_core/test/reference_model.sv
// Used by scoreboard for golden comparison
// =============================================================

class dual_core_model;
    logic [31:0] instr_mem[512];
    logic [63:0] data_mem[128];
    logic [63:0] cpu_rf[32];
    logic [63:0] fpu_rf[32];
    int pc;
    int end_pc;
    int lines;
    string filename;
    bit no_cpu, no_fpu;

    function new(int lines=0, string filename="../mem/imem.hex");
        this.lines    = lines;
        this.filename = filename;
        instr_mem     = '{default: '0};
        data_mem      = '{default: '0};
        cpu_rf        = '{default: '0};
        fpu_rf        = '{default: '0};
    endfunction: new
    
    function void main_phase();
        end_pc = lines*4;
        $readmemh(filename, instr_mem);
        
        while (pc < end_pc) begin
            logic [31:0] instr;
            int old_pc;
            pc    = {pc[31:1], 1'b0};
            old_pc = pc;
            instr = instr_mem[pc[12:2]];
            
            exec_int(instr);
            exec_float(instr);

            if (no_cpu & no_fpu) begin
                pc += 4;
            end

            // Detect infinite loop (e.g. jal x0, 0)
            if (pc == old_pc) begin
                `uvm_info("scoreboard", "HALT instruction (infinite loop) detected. Stopping reference model.", UVM_LOW)
                break;
            end
        end
    endfunction: main_phase

    function void exec_int(
        input logic [31:0] instr
    );
        logic [6:0] opcode, funct7;
        logic [2:0] funct3;
        logic [63:0] result;
        logic [63:0] rs1;
        logic [63:0] rs2;
        bit [63:0] imm;
        bit [5:0] rd_addr, rs1_addr, rs2_addr;
        bit rd_wren;

        opcode   = instr[6:0];
        funct3   = instr[14:12];
        funct7   = instr[31:25];
        rd_addr  = instr[11:7];
        rs1_addr = instr[19:15];
        rs2_addr = instr[24:20];
        rs1      = cpu_rf[rs1_addr];
        rs2      = cpu_rf[rs2_addr];
        imm      = imm_decode(instr, opcode, funct3);

        result = 64'b0;
        no_cpu = 0;

        case (opcode)
            // ----------- OP -----------
            7'b0110011: begin
                rd_wren = 1'b1;
                pc += 4;
                case ({funct7,funct3})
                    {7'b0000000,3'b000}: result = rs1 + rs2;
                    {7'b0100000,3'b000}: result = rs1 - rs2;
                    {7'b0000000,3'b111}: result = rs1 & rs2;
                    {7'b0000000,3'b110}: result = rs1 | rs2;
                    {7'b0000000,3'b100}: result = rs1 ^ rs2;
                    {7'b0000000,3'b001}: result = rs1 << rs2[5:0];
                    {7'b0000000,3'b101}: result = rs1 >> rs2[5:0];
                    {7'b0100000,3'b101}: result = $signed(rs1) >>> rs2[5:0];
                    {7'b0000000,3'b010}: result = ($signed(rs1) < $signed(rs2)) ? 64'd1 : 64'd0;
                    {7'b0000000,3'b011}: result = ($unsigned(rs1) < $unsigned(rs2)) ? 64'd1 : 64'd0;
                    {7'b0000001,3'b000}: result = rs1 * rs2;
                    {7'b0000001,3'b001}: begin
                        logic signed [127:0] prod;
                        prod = $signed(rs1) * $signed(rs2);
                        result = prod[127:64];
                    end
                    {7'b0000001,3'b010}: begin
                        logic signed [127:0] prod;
                        prod = $signed(rs1) * $unsigned(rs2);
                        result = prod[127:64];
                    end
                    {7'b0000001,3'b011}: begin
                        logic unsigned [127:0] prod;
                        prod = $unsigned(rs1) * $unsigned(rs2);
                        result = prod[127:64];
                    end
                    {7'b0000001,3'b100}: begin
                        if (rs2 == 64'd0) begin
                            result = 64'hFFFF_FFFF_FFFF_FFFF;
                        end else if (rs1 == 64'h8000_0000_0000_0000 && rs2 == 64'hFFFF_FFFF_FFFF_FFFF) begin
                            result = rs1;
                        end else begin
                            result = $signed(rs1) / $signed(rs2);
                        end
                    end
                    {7'b0000001,3'b101}: begin
                        if (rs2 == 64'd0) begin
                            result = 64'hFFFF_FFFF_FFFF_FFFF;
                        end else begin
                            result = rs1 / rs2;
                        end
                    end
                    {7'b0000001,3'b110}: begin
                        if (rs2 == 64'd0) begin
                            result = rs1;
                        end else if (rs1 == 64'h8000_0000_0000_0000 && rs2 == 64'hFFFF_FFFF_FFFF_FFFF) begin
                            result = 64'd0;
                        end else begin
                            result = $signed(rs1) % $signed(rs2);
                        end
                    end
                    {7'b0000001,3'b111}: begin
                        if (rs2 == 64'd0) begin
                            result = rs1;
                        end else begin
                            result = rs1 % rs2;
                        end
                    end
                endcase
            end

            // ---------- OP-W ----------
            7'b0111011: begin
                logic signed [31:0] a, b;
                a = rs1[31:0];
                b = rs2[31:0];
                rd_wren = 1'b1;
                pc += 4;
                case ({funct7,funct3})
                    {7'b0000000,3'b000}: begin
                        logic [31:0] r;
                        r = a+b;
                        result = {{32{r[31]}}, r};
                    end
                    {7'b0100000,3'b000}: begin
                        logic [31:0] r;
                        r = a-b;
                        result = {{32{r[31]}}, r};
                    end
                    {7'b0000000,3'b001}: begin
                        logic [31:0] sh, r;
                        sh = rs2[4:0];
                        r = rs1[31:0] << sh;
                        result = {{32{r[31]}},r};
                    end
                    {7'b0000000,3'b101}: begin
                        logic [31:0] sh, r;
                        sh = rs2[4:0];
                        r  = rs1[31:0] >> sh;
                        result = {{32{r[31]}}, r};
                    end
                    {7'b0100000,3'b101}: begin
                        logic [31:0] sh;
                        logic signed [31:0] r;
                        sh = rs2[4:0];
                        r  = $signed(rs1[31:0]) >>> sh;
                        result = {{32{r[31]}}, r};
                    end
                    {7'b0000001,3'b000}: begin
                        logic signed [31:0] r;
                        r = a*b;
                        result = {{32{r[31]}}, r};
                    end
                    {7'b0000001,3'b100}: begin
                        if (b == 32'd0) begin
                            result = 64'hFFFF_FFFF_FFFF_FFFF;
                        end else if (a == 32'h8000_0000 && b == 32'hFFFF_FFFF) begin
                            result = {{32{a[31]}}, a};
                        end else begin
                            logic [31:0] r;
                            r = a / b;
                            result = {{32{r[31]}}, r};
                        end
                    end
                    {7'b0000001,3'b101}: begin
                        logic [31:0] ua, ub;
                        ua = rs1[31:0];
                        ub = rs2[31:0];
                        if (ub == 32'd0) begin
                            result = 64'hFFFF_FFFF_FFFF_FFFF;
                        end else begin
                            logic [31:0] q;
                            q  = ua / ub;
                            result = {{32{q[31]}}, q};
                        end
                    end
                    {7'b0000001,3'b110}: begin
                        if (b == 32'd0) begin
                            result = {{32{a[31]}}, a};
                        end else if (a == 32'h8000_0000 && b == 32'hFFFF_FFFF) begin
                            result = 64'd0;
                        end else begin
                            logic [31:0] r;
                            r = a % b;
                            result = {{32{r[31]}}, r};
                        end
                    end
                    {7'b0000001,3'b111}: begin
                        logic [31:0] ua, ub;
                        ua = rs1[31:0];
                        ub = rs2[31:0];
                        if (ub == 32'd0) begin
                            result = {{32{ua[31]}}, ua};
                        end else begin
                            logic [31:0] r;
                            r  = ua % ub;
                            result = {{32{r[31]}}, r};
                        end
                    end
                endcase
            end

            // ---------- OP-I ----------
            7'b0010011: begin
                rd_wren = 1'b1;
                pc += 4;
                case (funct3)
                    3'b000: result = rs1 + imm;
                    3'b010: result = ($signed(rs1) < $signed(imm)) ? 64'd1 : 64'd0;
                    3'b011: result = ($unsigned(rs1) < $unsigned(imm)) ? 64'd1 : 64'd0;
                    3'b100: result = rs1 ^ imm;
                    3'b110: result = rs1 | imm;
                    3'b111: result = rs1 & imm;
                    3'b001: begin
                        if (instr[31:26] == 6'b000000) begin
                            logic [5:0] sh;
                            sh = instr[25:20];
                            result = rs1 << sh;
                        end
                    end
                    3'b101: begin
                        logic [5:0] sh;
                        sh = instr[25:20];
                        if (instr[31:26] == 6'b000000)
                            result = rs1 >> sh;
                        else if (instr[31:26] == 6'b010000)
                            result = $signed(rs1) >>> sh;
                    end
                endcase
            end

            // ---------- OP-IW ---------
            7'b0011011: begin
                rd_wren = 1'b1;
                pc += 4;
                case (funct3)
                    3'b000: begin
                        logic signed [31:0] r;
                        r = rs1[31:0] + imm[31:0];
                        result = {{32{r[31]}}, r};
                    end
                    3'b001: begin
                        if (funct7 == 7'b0000000) begin
                            logic [4:0] sh;
                            logic signed [31:0] r;
                            sh = instr[24:20];
                            r  = rs1[31:0] << sh;
                            result = {{32{r[31]}}, r};
                        end
                    end
                    3'b101: begin
                        logic [4:0] sh;
                        sh = instr[24:20];
                        if (funct7 == 7'b0000000) begin
                            logic [31:0] r;
                            r = rs1[31:0] >> sh;
                            result = {{32{r[31]}}, r};
                        end
                        else if (funct7 == 7'b0100000) begin
                            logic signed [31:0] r;
                            r = $signed(rs1[31:0]) >>> sh;
                            result = {{32{r[31]}}, r};
                        end
                    end
                endcase
            end

            // -------- OP-Load --------
            7'b0000011: begin
                logic [63:0] addr;
                logic [63:0] ld_word;
                rd_wren = 1'b1;
                pc += 4;
                addr    = rs1 + imm;
                ld_word = data_mem[addr[9:3]];
                case (funct3)
                    3'b000: result = {{56{ld_word[7]}}, ld_word[7:0]};
                    3'b001: result = {{48{ld_word[15]}}, ld_word[15:0]};
                    3'b010: result = {{32{ld_word[31]}}, ld_word[31:0]};
                    3'b011: result = ld_word;
                    3'b100: result = {56'b0, ld_word[7:0]};
                    3'b101: result = {48'b0, ld_word[15:0]};
                    3'b110: result = {32'b0, ld_word[31:0]};
                endcase
            end

            // -------- OP-Store -------
            7'b0100011: begin
                logic [63:0] addr;
                rd_wren = 1'b0;
                addr = rs1 + imm;
                pc += 4;
                case (funct3)
                    3'b000: data_mem[addr[9:3]][7:0]   = rs2[7:0];
                    3'b001: data_mem[addr[9:3]][15:0]  = rs2[15:0];
                    3'b010: data_mem[addr[9:3]][31:0]  = rs2[31:0];
                    3'b011: data_mem[addr[9:3]]        = rs2;
                endcase
            end

            // ------- OP-Branch -------
            7'b1100011: begin
                rd_wren = 1'b0;
                case (funct3)
                    3'b000: if (rs1 == rs2) pc = pc + imm; else pc += 4;
                    3'b001: if (rs1 != rs2) pc = pc + imm; else pc += 4;
                    3'b100: if ($signed(rs1) < $signed(rs2)) pc = pc + imm; else pc += 4;
                    3'b101: if ($signed(rs1) >= $signed(rs2)) pc = pc + imm; else pc += 4;
                    3'b110: if ($unsigned(rs1) < $unsigned(rs2)) pc = pc + imm; else pc += 4;
                    3'b111: if ($unsigned(rs1) >= $unsigned(rs2)) pc = pc + imm; else pc += 4;
                    default: pc += 4;
                endcase
            end

            // LUI
            7'b0110111: begin
                rd_wren = 1'b1;
                result  = imm;
                pc     += 4;
            end

            // AUIPC
            7'b0010111: begin
                rd_wren = 1'b1;
                result  = pc + imm;
                pc     += 4;
            end

            // JAL
            7'b1101111: begin
                rd_wren = 1'b1;
                result  = pc + 4;
                pc      = pc + imm;
            end

            // JALR
            7'b1100111: begin
                if (funct3 != 3'b000) begin
                    pc += 4;
                end 
                else begin
                    rd_wren = 1'b1;
                    result  = pc + 4;
                    pc      = (rs1 + imm) & ~64'd1;
                end
            end

            // NOP
            7'b1111111: begin
                pc += 4;
            end

            default: begin
                no_cpu = 1;
            end
        endcase

        if (rd_wren && rd_addr != 0) begin
            cpu_rf[rd_addr] = result;
        end

    endfunction: exec_int

    function void exec_float(
        input logic [31:0] instr
    );
        logic [6:0] opcode, funct7;
        logic [2:0] funct3;
        logic [4:0] rd, rs1, rs2, rs3;
        logic [63:0] addr;
        logic signed [63:0] imm;
        real f_rs1, f_rs2, f_rs3, f_res;

        opcode = instr[6:0];
        funct3 = instr[14:12];
        funct7 = instr[31:25];
        rd     = instr[11:7];
        rs1    = instr[19:15];
        rs2    = instr[24:20];
        rs3    = instr[31:27];
        
        if (opcode == 7'b0000111)
            imm = {{52{instr[31]}}, instr[31:20]};
        else
            imm = {{52{instr[31]}}, funct7, rd};

        no_fpu = 0;

        case (opcode)
            7'b0000111: begin
                if (funct3 != 3'b011) no_fpu = 1;
                else begin
                    addr = cpu_rf[rs1] + imm;
                    fpu_rf[rd] = data_mem[addr[9:3]];
                    pc += 4;
                end
            end

            7'b0100111: begin
                if (funct3 != 3'b011) no_fpu = 1;
                else begin
                    addr = cpu_rf[rs1] + imm;
                    data_mem[addr[9:3]] = fpu_rf[rs2];
                    pc += 4;
                end
            end

            7'b1000011, 7'b1000111, 7'b1001011, 7'b1001111: begin
                f_rs1 = $bitstoreal(fpu_rf[rs1]);
                f_rs2 = $bitstoreal(fpu_rf[rs2]);
                f_rs3 = $bitstoreal(fpu_rf[rs3]);
                case (opcode)
                    7'b1000011: f_res =  (f_rs1 * f_rs2) + f_rs3;
                    7'b1000111: f_res =  (f_rs1 * f_rs2) - f_rs3;
                    7'b1001011: f_res = -(f_rs1 * f_rs2) + f_rs3;
                    7'b1001111: f_res = -(f_rs1 * f_rs2) - f_rs3;
                endcase
                fpu_rf[rd] = $realtobits(f_res);
                pc += 4;
            end

            7'b1010011: begin
                f_rs1 = $bitstoreal(fpu_rf[rs1]);
                f_rs2 = $bitstoreal(fpu_rf[rs2]);
                pc += 4;
                case (funct7)
                    7'b0000001: begin f_res = f_rs1 + f_rs2; fpu_rf[rd] = $realtobits(f_res); end
                    7'b0000101: begin f_res = f_rs1 - f_rs2; fpu_rf[rd] = $realtobits(f_res); end
                    7'b0001001: begin f_res = f_rs1 * f_rs2; fpu_rf[rd] = $realtobits(f_res); end
                    7'b0001101: begin f_res = f_rs1 / f_rs2; fpu_rf[rd] = $realtobits(f_res); end
                    7'b0101101: begin f_res = $sqrt(f_rs1); fpu_rf[rd] = $realtobits(f_res); end
                    7'b0010001: begin
                        case (funct3)
                            3'b000: fpu_rf[rd] = {fpu_rf[rs2][63], fpu_rf[rs1][62:0]};
                            3'b001: fpu_rf[rd] = {~fpu_rf[rs2][63], fpu_rf[rs1][62:0]};
                            3'b010: fpu_rf[rd] = {fpu_rf[rs1][63] ^ fpu_rf[rs2][63], fpu_rf[rs1][62:0]};
                            default: no_fpu = 1;
                        endcase
                    end
                    7'b0010101: begin
                        case (funct3)
                            3'b000: fpu_rf[rd] = ($bitstoreal(fpu_rf[rs1]) < $bitstoreal(fpu_rf[rs2])) ? fpu_rf[rs1] : fpu_rf[rs2];
                            3'b001: fpu_rf[rd] = ($bitstoreal(fpu_rf[rs1]) > $bitstoreal(fpu_rf[rs2])) ? fpu_rf[rs1] : fpu_rf[rs2];
                            default: no_fpu = 1;
                        endcase
                    end
                    7'b1010001: begin
                        case (funct3)
                            3'b010: cpu_rf[rd] = (f_rs1 == f_rs2);
                            3'b001: cpu_rf[rd] = (f_rs1 <  f_rs2);
                            3'b000: cpu_rf[rd] = (f_rs1 <= f_rs2);
                            default: no_fpu = 1;
                        endcase
                    end
                    7'b1100001: begin
                        case (instr[24:20])
                            5'b00000: begin longint signed tmp; tmp = $rtoi(f_rs1); cpu_rf[rd] = tmp; end
                            5'b00001: begin int unsigned tmp; tmp = $rtoi(f_rs1); cpu_rf[rd] = longint'(tmp); end
                            5'b00010: begin longint signed tmp; tmp = $rtoi(f_rs1); cpu_rf[rd] = tmp; end
                            5'b00011: begin longint unsigned tmp; tmp = $rtoi(f_rs1); cpu_rf[rd] = tmp; end
                            default: no_fpu = 1;
                        endcase
                    end
                    7'b1101001: begin
                        case (instr[24:20])
                            5'b00000: fpu_rf[rd] = $realtobits($itor($signed(cpu_rf[rs1])));
                            5'b00001: fpu_rf[rd] = $realtobits($itor($unsigned(cpu_rf[rs1])));
                            5'b00010: fpu_rf[rd] = $realtobits($itor($signed(cpu_rf[rs1])));
                            5'b00011: fpu_rf[rd] = $realtobits($itor($unsigned(cpu_rf[rs1])));
                            default: no_fpu = 1;
                        endcase
                    end
                    7'b1110001: begin
                        if (funct3 == 3'b000) cpu_rf[rd] = fpu_rf[rs1];
                        else if (funct3 == 3'b001) begin
                            logic sign;
                            logic [10:0] exp;
                            logic [51:0] frac;
                            logic [63:0] v, cls;
                            v    = fpu_rf[rs1];
                            sign = v[63]; exp = v[62:52]; frac = v[51:0];
                            cls  = 64'b0;
                            if (exp == 11'h7FF) begin
                                if (frac == 0) cls[sign ? 0 : 7] = 1'b1;
                                else cls[frac[51] ? 9 : 8] = 1'b1;
                            end
                            else if (exp == 0) begin
                                if (frac == 0) cls[sign ? 3 : 4] = 1'b1;
                                else cls[sign ? 2 : 5] = 1'b1;
                            end
                            else cls[sign ? 1 : 6] = 1'b1;
                            cpu_rf[rd] = cls;
                        end
                        else no_fpu = 1;
                    end
                    7'b1111001: fpu_rf[rd] = cpu_rf[rs1];
                    7'b0100000: begin
                        if (instr[24:20] == 5'b00001) begin
                            shortreal f32; real f64;
                            f64 = $bitstoreal(fpu_rf[rs1]);
                            f32 = f64;
                            fpu_rf[rd] = {32'b0, $shortrealtobits(f32)};
                        end else no_fpu = 1;
                    end
                    7'b0100001: begin
                        if (instr[24:20] == 5'b00000) begin
                            shortreal f32; real f64;
                            f32 = $bitstoshortreal(fpu_rf[rs1][31:0]);
                            f64 = f32;
                            fpu_rf[rd] = $realtobits(f64);
                        end else no_fpu = 1;
                    end
                    default: no_fpu = 1;
                endcase
            end
            
            default: no_fpu = 1;
        endcase
    endfunction: exec_float

    function bit [63:0] imm_decode(
        input logic [31:0] instr,
        input logic [6:0]  opcode,
        input logic [2:0]  funct3
    );
        logic [31:0] imm_32bit;
        logic [19:0] iU;
        logic [20:0] iJ;
        logic [11:0] iI, iS;
        logic [12:0] iB;
        logic [4:0]  shamt;
        logic [5:0]  shamt_RV64;

        iU = instr[31:12];
        iJ = {instr[31],instr[19:12],instr[20],instr[30:21],1'b0};
        iI = instr[31:20];
        iS = {instr[31:25],instr[11:7]};
        iB = {instr[31],instr[7],instr[30:25],instr[11:8],1'b0};
        shamt      = instr[24:20];
        shamt_RV64 = instr[25:20];

        if (opcode == 7'b0110111 || opcode == 7'b0010111)
            imm_32bit = {iU, 12'b0};
        else if (opcode == 7'b1101111)
            imm_32bit = {{11{iJ[20]}}, iJ};
        else if (opcode == 7'b1100111 || opcode == 7'b0000011 ||
                (opcode == 7'b0010011 &&
                (funct3 == 3'b000 || funct3 == 3'b010 ||
                 funct3 == 3'b100 || funct3 == 3'b110 ||
                 funct3 == 3'b111)))
            imm_32bit = {{20{iI[11]}}, iI};
        else if (opcode == 7'b0010011 && funct3 == 3'b011)
            imm_32bit = {{20{iI[11]}}, iI};
        else if (opcode == 7'b0010011 &&
                (funct3 == 3'b001 || funct3 == 3'b101))
            imm_32bit = {26'b0, shamt_RV64};
        else if (opcode == 7'b1100011)
            imm_32bit = {{19{iB[12]}}, iB};
        else if (opcode == 7'b0100011)
            imm_32bit = {{20{iS[11]}}, iS};
        else if (opcode == 7'b0011011 && funct3 == 3'b000)
            imm_32bit = {{20{iI[11]}}, iI};
        else if (opcode == 7'b0011011 &&
                (funct3 == 3'b001 || funct3 == 3'b101))
            imm_32bit = {27'b0, shamt};
        else
            imm_32bit = 32'b0;

        imm_decode = {{32{imm_32bit[31]}}, imm_32bit};
    endfunction: imm_decode
endclass: dual_core_model
