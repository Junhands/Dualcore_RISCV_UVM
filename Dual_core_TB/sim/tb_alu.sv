module tb_alu;
    logic [63:0] operand_a, operand_b;
    logic [3:0] alu_op;
    logic W_suffix;
    logic [63:0] alu_data;

    alu dut (
        .operand_a(operand_a),
        .operand_b(operand_b),
        .alu_op(alu_op),
        .W_suffix(W_suffix),
        .alu_data(alu_data)
    );

    initial begin
        operand_a = 64'h0;
        operand_b = 64'h0;
        alu_op = 4'h3; // SLTU
        W_suffix = 1'b0;
        #10;
        $display("SLTU 0, 0 -> %h", alu_data);

        operand_a = 64'h0;
        operand_b = 64'hFFFFFFFFFFFFBDE1;
        alu_op = 4'h3; // SLTU
        #10;
        $display("SLTU 0, FFFF...BDE1 -> %h", alu_data);

        $finish;
    end
endmodule
