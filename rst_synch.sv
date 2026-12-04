`timescale 1ns/1ps

module rst_synch (
    input  logic clk,
    input  logic RST_n,
    output logic rst_n
);

    logic rst_meta;

    // Ex09: assert asynchronously, release after two falling edges.
    always_ff @(negedge clk or negedge RST_n) begin
        if (!RST_n) begin
            rst_meta <= 1'b0;
            rst_n    <= 1'b0;
        end else begin
            rst_meta <= 1'b1;
            rst_n    <= rst_meta;
        end
    end

endmodule
