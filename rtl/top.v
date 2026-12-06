`timescale 1ns/1ps
// Cmod A7 top level: UART in -> sobel_edge -> FIFO -> UART out.
//
// Protocol: send WIDTH*HEIGHT bytes (raw 8-bit grayscale, raster order) at
// 115200 8N1; the board returns WIDTH*HEIGHT bytes (0 or 255) in the same
// order. Wait for the full reply before sending the next frame.
module top #(
    parameter CLK_HZ = 12_000_000,
    parameter BAUD   = 115200,
    parameter WIDTH  = 64,
    parameter HEIGHT = 64,
    parameter THRESH = 100,
    parameter HB_HALF   = CLK_HZ / 2,   // clocks per heartbeat half-period (1 Hz blink)
    parameter DONE_HOLD = CLK_HZ / 2    // how long the "frame done" LED stays on
) (
    input  wire sysclk,        // 12 MHz board clock
    input  wire btn0,          // reset, active high (BTN0)
    input  wire uart_txd_in,   // from the USB-UART bridge (our RX)
    output wire uart_rxd_out,  // to the USB-UART bridge   (our TX)
    output wire [1:0] led      // led[0] heartbeat, led[1] frame sent
);
    // Reset: asserted asynchronously by the button, released synchronously.
    reg [1:0] rst_sr;
    always @(posedge sysclk or posedge btn0) begin
        if (btn0) rst_sr <= 2'b00;
        else      rst_sr <= {rst_sr[0], 1'b1};
    end
    wire rst_n = rst_sr[1];

    // ---- UART receive ----
    wire [7:0] rx_data;
    wire       rx_valid;
    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_rx (
        .clk(sysclk), .rst_n(rst_n), .rx(uart_txd_in),
        .data(rx_data), .valid(rx_valid)
    );

    // ---- Sobel core: one received byte = one pixel ----
    wire       s_valid;
    wire [7:0] s_pixel;
    wire       s_busy;
    sobel_edge #(.WIDTH(WIDTH), .HEIGHT(HEIGHT), .THRESH(THRESH)) u_sobel (
        .clk(sysclk), .rst_n(rst_n),
        .valid_in(rx_valid), .pixel_in(rx_data),
        .valid_out(s_valid), .pixel_out(s_pixel), .busy(s_busy)
    );

    // ---- FIFO absorbs the end-of-frame burst ----
    localparam FIFO_AW = $clog2(WIDTH + 8);
    wire [7:0] f_data;
    wire       f_empty, f_full;
    wire       tx_ready;
    wire       tx_fire = !f_empty && tx_ready;

    byte_fifo #(.AW(FIFO_AW), .DW(8)) u_fifo (
        .clk(sysclk), .rst_n(rst_n),
        .we(s_valid), .wdata(s_pixel),
        .re(tx_fire), .rdata(f_data),
        .empty(f_empty), .full(f_full)
    );

    // ---- UART transmit ----
    uart_tx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_tx (
        .clk(sysclk), .rst_n(rst_n),
        .data(f_data), .valid(!f_empty), .ready(tx_ready),
        .tx(uart_rxd_out)
    );

    // ---- status LEDs (purely additive; nothing above depends on these) ----
    // led[0]: heartbeat, toggles every HB_HALF clocks (1 Hz blink at 12 MHz).
    reg [31:0] hb_cnt;
    reg        hb;
    always @(posedge sysclk or negedge rst_n) begin
        if (!rst_n) begin
            hb_cnt <= 0;
            hb     <= 1'b0;
        end else if (hb_cnt == HB_HALF - 1) begin
            hb_cnt <= 0;
            hb     <= ~hb;
        end else begin
            hb_cnt <= hb_cnt + 1'b1;
        end
    end

    // led[1]: lights for DONE_HOLD clocks after the last byte of a frame
    // (WIDTH*HEIGHT bytes) has been fully shifted out of the UART.
    reg [31:0] sent_cnt;
    reg        last_pending;
    reg [31:0] done_cnt;
    always @(posedge sysclk or negedge rst_n) begin
        if (!rst_n) begin
            sent_cnt     <= 0;
            last_pending <= 1'b0;
            done_cnt     <= 0;
        end else begin
            if (tx_fire) begin
                if (sent_cnt == WIDTH*HEIGHT - 1) begin
                    sent_cnt     <= 0;
                    last_pending <= 1'b1;
                end else begin
                    sent_cnt <= sent_cnt + 1'b1;
                end
            end
            // the transmitter goes busy the clock after tx_fire; wait for it to finish
            if (last_pending && tx_ready && !tx_fire) begin
                last_pending <= 1'b0;
                done_cnt     <= DONE_HOLD;
            end else if (done_cnt != 0) begin
                done_cnt <= done_cnt - 1'b1;
            end
        end
    end

    assign led = {(done_cnt != 0), hb};
endmodule
