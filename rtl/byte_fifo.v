`timescale 1ns/1ps
// Small synchronous FIFO, first-word-fall-through (rdata valid while !empty).
// Needed because sobel_edge emits its last WIDTH+1 pixels one per clock after
// the final input byte, while the UART can only send one byte per ~1000 clocks.
module byte_fifo #(
    parameter AW = 7,          // depth = 2**AW
    parameter DW = 8
) (
    input  wire          clk,
    input  wire          rst_n,
    input  wire          we,
    input  wire [DW-1:0] wdata,
    input  wire          re,
    output wire [DW-1:0] rdata,
    output wire          empty,
    output wire          full
);
    reg [DW-1:0] mem [0:(1<<AW)-1];
    reg [AW:0] wptr, rptr;

    assign empty = (wptr == rptr);
    assign full  = (wptr[AW-1:0] == rptr[AW-1:0]) && (wptr[AW] != rptr[AW]);
    assign rdata = mem[rptr[AW-1:0]];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wptr <= 0;
            rptr <= 0;
        end else begin
            if (we && !full) begin
                mem[wptr[AW-1:0]] <= wdata;
                wptr <= wptr + 1'b1;
            end
            if (re && !empty)
                rptr <= rptr + 1'b1;
        end
    end
endmodule
