module pc_reg (
    input clk, rstn, en, cache_ready_i, br_sel_i,
    input [12:0] next_pc,
    output logic [12:0] pc,
    output logic pc_advanced_o
);
    timeunit 1ns; timeprecision 1ps;

    logic cache_ready;

    always_ff @(posedge clk, negedge rstn)
        if (!rstn) begin
            pc = 0;
            pc_advanced_o <= 1'b0;
        end
        else begin
            if ((en & cache_ready) | br_sel_i) begin
                pc = {next_pc[12:1],1'b0};
                pc_advanced_o <= 1'b1;
            end else begin
                pc_advanced_o <= 1'b0;
            end
        end

    always_ff @(negedge clk) begin
        cache_ready <= cache_ready_i;
    end

endmodule
