`timescale 1ns/1ps
// 8N1 UART receiver. Samples each bit at its centre.
// 'valid' is a single-clock pulse when a byte is present on 'data'.
// A byte with a bad stop bit is dropped.
module uart_rx #(
    parameter CLK_HZ = 12_000_000,
    parameter BAUD   = 115200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        valid
);
    localparam CPB  = CLK_HZ / BAUD;   // clocks per bit (104 at 12 MHz / 115200)
    localparam HALF = CPB / 2;

    localparam S_IDLE = 2'd0, S_START = 2'd1, S_DATA = 2'd2, S_STOP = 2'd3;

    reg [1:0]  state;
    reg [15:0] cnt;
    reg [2:0]  bitn;
    reg [7:0]  sh;
    reg        rx1, rx2;               // input synchroniser

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx1 <= 1'b1; rx2 <= 1'b1;
            state <= S_IDLE;
            cnt <= 0; bitn <= 0; sh <= 0;
            data <= 0; valid <= 1'b0;
        end else begin
            rx1 <= rx;
            rx2 <= rx1;
            valid <= 1'b0;
            case (state)
                S_IDLE: begin
                    cnt <= 0; bitn <= 0;
                    if (!rx2) state <= S_START;
                end
                S_START: begin           // wait to the middle of the start bit
                    if (cnt == HALF - 1) begin
                        cnt <= 0;
                        if (!rx2) state <= S_DATA;
                        else      state <= S_IDLE;   // glitch
                    end else cnt <= cnt + 1'b1;
                end
                S_DATA: begin
                    if (cnt == CPB - 1) begin
                        cnt <= 0;
                        sh <= {rx2, sh[7:1]};        // LSB first
                        bitn <= bitn + 1'b1;
                        if (bitn == 3'd7) state <= S_STOP;
                    end else cnt <= cnt + 1'b1;
                end
                S_STOP: begin
                    if (cnt == CPB - 1) begin
                        cnt <= 0;
                        state <= S_IDLE;
                        if (rx2) begin
                            data  <= sh;
                            valid <= 1'b1;
                        end
                    end else cnt <= cnt + 1'b1;
                end
            endcase
        end
    end
endmodule
