`timescale 1ns/1ps
// Streaming Sobel edge detector, 8-bit grayscale, one pixel per clock.
//
// Input : raster-order pixels, one per clock while valid_in=1 (gaps allowed).
// Output: one pixel per input pixel, same raster order, valid_out marks them.
//         255 if min(|Gx|+|Gy|, 255) > THRESH else 0; border pixels are 0.
//
// After the last pixel of a frame is accepted, the core runs WIDTH+1 extra
// internal cycles on its own (flush) to emit the last row; valid_in is
// ignored during that time (busy=1). Do not start the next frame until the
// previous frame's outputs are complete (or at least busy=0).
//
// Latency: WIDTH+4 clocks (3 pipeline stages after the window).
// Window:  p0 p1 p2      Gx = (p2 + 2*p5 + p8) - (p0 + 2*p3 + p6)
//          p3 p4 p5      Gy = (p6 + 2*p7 + p8) - (p0 + 2*p1 + p2)
//          p6 p7 p8      No multipliers: weight 2 is a left shift.
module sobel_edge #(
    parameter WIDTH  = 64,
    parameter HEIGHT = 64,
    parameter THRESH = 100
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       valid_in,
    input  wire [7:0] pixel_in,
    output reg        valid_out,
    output reg  [7:0] pixel_out,
    output wire       busy
);
    localparam NPIX = WIDTH * HEIGHT;

    // ---------------- ingest counters ----------------
    // idx runs 0..NPIX+WIDTH; idx >= NPIX is the flush phase.
    integer idx;
    integer col;
    integer row;
    wire flush = (idx >= NPIX);
    assign busy = flush;
    wire en = flush | valid_in;
    wire [7:0] din = flush ? 8'd0 : pixel_in;

    // ---------------- line buffers ----------------
    reg [7:0] lb1 [0:WIDTH-1];   // previous row
    reg [7:0] lb2 [0:WIDTH-1];   // two rows ago
    wire [7:0] top = lb2[col];
    wire [7:0] mid = lb1[col];

    // ---------------- 3x3 window (three column registers) ----------------
    reg [7:0] a0, a1, a2;        // oldest column  (top, mid, bot)
    reg [7:0] b0, b1, b2;        // middle column
    reg [7:0] c0, c1, c2;        // newest column

    // ---------------- output-side bookkeeping ----------------
    reg  v1;                     // window holds a valid centre this cycle
    integer ocol;
    integer orow;

    integer i;
    initial begin
        for (i = 0; i < WIDTH; i = i + 1) begin
            lb1[i] = 8'd0;
            lb2[i] = 8'd0;
        end
    end

    // ---------------- combinational Sobel on the window ----------------
    wire signed [11:0] gx = $signed({4'd0, c0}) + $signed({3'd0, c1, 1'b0}) + $signed({4'd0, c2})
                          - $signed({4'd0, a0}) - $signed({3'd0, a1, 1'b0}) - $signed({4'd0, a2});
    wire signed [11:0] gy = $signed({4'd0, a2}) + $signed({3'd0, b2, 1'b0}) + $signed({4'd0, c2})
                          - $signed({4'd0, a0}) - $signed({3'd0, b0, 1'b0}) - $signed({4'd0, c0});
    wire [11:0] agx = gx[11] ? -gx : gx;
    wire [11:0] agy = gy[11] ? -gy : gy;

    // pipeline stage between |Gx|,|Gy| and the final add (timing)
    reg [11:0] agx_r, agy_r;
    reg        v2;
    reg        border_r;
    wire [11:0] sum = agx_r + agy_r;
    wire [7:0]  mag = (sum > 12'd255) ? 8'd255 : sum[7:0];

    wire border = (orow == 0) || (orow == HEIGHT-1) || (ocol == 0) || (ocol == WIDTH-1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            idx <= 0; col <= 0; row <= 0;
            ocol <= 0; orow <= 0;
            v1 <= 1'b0;
            v2 <= 1'b0;
            agx_r <= 0; agy_r <= 0; border_r <= 1'b0;
            valid_out <= 1'b0;
            pixel_out <= 8'd0;
            a0 <= 0; a1 <= 0; a2 <= 0;
            b0 <= 0; b1 <= 0; b2 <= 0;
            c0 <= 0; c1 <= 0; c2 <= 0;
        end else begin
            // ---- stage 2: compute from window, register output ----
            // stage 3: add, saturate, threshold
            valid_out <= v2;
            if (v2)
                pixel_out <= (!border_r && (mag > THRESH)) ? 8'd255 : 8'd0;

            // stage 2: |Gx|, |Gy| from window, register with border flag
            v2 <= v1;
            if (v1) begin
                agx_r    <= agx;
                agy_r    <= agy;
                border_r <= border;
                if (ocol == WIDTH-1) begin
                    ocol <= 0;
                    orow <= (orow == HEIGHT-1) ? 0 : orow + 1;
                end else begin
                    ocol <= ocol + 1;
                end
            end

            // ---- stage 1: ingest pixel, shift window, update line buffers ----
            v1 <= en && (idx >= WIDTH + 1);
            if (en) begin
                lb2[col] <= mid;
                lb1[col] <= din;
                a0 <= b0; a1 <= b1; a2 <= b2;
                b0 <= c0; b1 <= c1; b2 <= c2;
                c0 <= top; c1 <= mid; c2 <= din;

                if (idx == NPIX + WIDTH) begin
                    idx <= 0; col <= 0; row <= 0;
                end else begin
                    idx <= idx + 1;
                    if (col == WIDTH-1) begin
                        col <= 0;
                        row <= row + 1;
                    end else begin
                        col <= col + 1;
                    end
                end
            end
        end
    end
endmodule
