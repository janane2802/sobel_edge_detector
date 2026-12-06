`timescale 1ns/1ps
// 8N1 UART transmitter.
// Handshake: a byte is accepted on a clock where valid=1 and ready=1.
// ready is low (busy) while a byte is being shifted out.
module uart_tx #(
    parameter CLK_HZ = 12_000_000,
    parameter BAUD   = 115200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] data,
    input  wire       valid,
    output wire       ready,
    output wire       tx
);
    localparam CPB = CLK_HZ / BAUD;

    reg        busy;
    reg [9:0]  sh;         // {stop, data[7:0], start}, shifted out LSB first
    reg [3:0]  nbits;
    reg [15:0] cnt;

    assign ready = ~busy;
    assign tx    = busy ? sh[0] : 1'b1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy <= 1'b0;
            sh <= 10'h3FF;
            nbits <= 0;
            cnt <= 0;
        end else if (!busy) begin
            if (valid) begin
                sh    <= {1'b1, data, 1'b0};
                busy  <= 1'b1;
                nbits <= 0;
                cnt   <= 0;
            end
        end else begin
            if (cnt == CPB - 1) begin
                cnt <= 0;
                sh  <= {1'b1, sh[9:1]};
                if (nbits == 4'd9) busy <= 1'b0;
                else               nbits <= nbits + 1'b1;
            end else cnt <= cnt + 1'b1;
        end
    end
endmodule
