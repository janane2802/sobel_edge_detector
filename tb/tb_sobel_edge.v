`timescale 1ns/1ps
// Testbench: frame 1 streamed back-to-back, frame 2 streamed with random
// valid gaps. Every output is compared to tb/expected.hex (made by
// sw/golden_model.py). Run from the project root (run_sim.py does this).
module tb_sobel_edge;
    parameter WIDTH  = 64;
    parameter HEIGHT = 64;
    parameter THRESH = 100;
    localparam N = WIDTH * HEIGHT;

    reg clk = 0;
    reg rst_n = 0;
    reg valid_in = 0;
    reg [7:0] pixel_in = 0;
    wire valid_out;
    wire [7:0] pixel_out;
    wire busy;

    sobel_edge #(.WIDTH(WIDTH), .HEIGHT(HEIGHT), .THRESH(THRESH)) dut (
        .clk(clk), .rst_n(rst_n), .valid_in(valid_in), .pixel_in(pixel_in),
        .valid_out(valid_out), .pixel_out(pixel_out), .busy(busy)
    );

    always #5 clk = ~clk;

    reg [8*64-1:0] fimg, fexp;     // file names (+IMG=... +EXP=...)
    reg [7:0] img [0:N-1];
    reg [7:0] exp [0:N-1];

    integer errors = 0;
    integer out_cnt = 0;       // total outputs seen (across both frames)
    integer k;

    // ---- checker ----
    always @(posedge clk) begin
        if (valid_out) begin
            if (out_cnt < 2*N) begin
                if (pixel_out !== exp[out_cnt % N]) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("MISMATCH out#%0d (row %0d col %0d): got %0h expected %0h",
                                 out_cnt, (out_cnt % N) / WIDTH, (out_cnt % N) % WIDTH,
                                 pixel_out, exp[out_cnt % N]);
                end
            end
            out_cnt = out_cnt + 1;
        end
    end

    task send_frame(input integer gaps);
        integer n;
        begin
            n = 0;
            while (n < N) begin
                @(negedge clk);
                if (gaps && ($random & 3) == 0) begin
                    valid_in = 0;
                end else begin
                    valid_in = 1;
                    pixel_in = img[n];
                    n = n + 1;
                end
            end
            @(negedge clk);
            valid_in = 0;
        end
    endtask

    initial begin
        if (!$value$plusargs("IMG=%s", fimg)) fimg = "tb/input.hex";
        if (!$value$plusargs("EXP=%s", fexp)) fexp = "tb/expected.hex";
        $display("Image file: %0s  expected file: %0s", fimg, fexp);
        $readmemh(fimg, img);
        $readmemh(fexp, exp);

        repeat (4) @(negedge clk);
        rst_n = 1;
        repeat (2) @(negedge clk);

        send_frame(0);
        wait (out_cnt >= N);
        repeat (3) @(negedge clk);
        wait (!busy);

        send_frame(1);
        wait (out_cnt >= 2*N);
        repeat (20) @(negedge clk);

        if (out_cnt != 2*N) begin
            errors = errors + 1;
            $display("Wrong output count: %0d (expected %0d)", out_cnt, 2*N);
        end

        if (errors == 0) $display("TEST PASSED (%0d pixels checked)", out_cnt);
        else             $display("TEST FAILED (%0d errors)", errors);
        $finish;
    end

    // watchdog
    initial begin
        #(20 * 10 * 2 * N);
        $display("TEST FAILED (timeout, out_cnt=%0d)", out_cnt);
        $finish;
    end
endmodule
