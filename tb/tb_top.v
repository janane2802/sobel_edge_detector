`timescale 1ns/1ps
// Full-system test: serial bytes in -> top -> serial bytes out, compared with
// tb/expected.hex. The "host" uses a true 115200 baud bit time (8680.6 ns)
// while the DUT divides 12 MHz by 104, so this also checks baud tolerance.
// Run from the project root (run_sim.py does this).
module tb_top;
    parameter WIDTH  = 64;
    parameter HEIGHT = 64;
    parameter THRESH = 100;
    localparam N = WIDTH * HEIGHT;

    real BIT = 1.0e9 / 115200.0;       // ns

    reg  sysclk = 0;
    reg  btn0 = 1;                     // reset asserted
    reg  uart_txd_in = 1;              // idle high
    wire uart_rxd_out;
    wire [1:0] led;

    top #(.CLK_HZ(12_000_000), .BAUD(115200),
          .WIDTH(WIDTH), .HEIGHT(HEIGHT), .THRESH(THRESH),
          .HB_HALF(60000)) dut (          // 5 ms heartbeat half-period so it toggles in sim
        .sysclk(sysclk), .btn0(btn0),
        .uart_txd_in(uart_txd_in), .uart_rxd_out(uart_rxd_out), .led(led)
    );

    always #41.6667 sysclk = ~sysclk;  // 12 MHz

    reg [8*64-1:0] fimg, fexp;     // file names (+IMG=... +EXP=...)
    reg [7:0] img [0:N-1];
    reg [7:0] exp [0:N-1];

    integer errors = 0;
    integer rx_cnt = 0;
    integer frame_errors = 0;

    // ---- host -> board ----
    task send_byte(input [7:0] b);
        integer i;
        begin
            uart_txd_in = 0; #(BIT);
            for (i = 0; i < 8; i = i + 1) begin
                uart_txd_in = b[i]; #(BIT);
            end
            uart_txd_in = 1; #(BIT);
        end
    endtask

    integer n;
    initial begin
        if (!$value$plusargs("IMG=%s", fimg)) fimg = "tb/input.hex";
        if (!$value$plusargs("EXP=%s", fexp)) fexp = "tb/expected.hex";
        $display("Image file: %0s  expected file: %0s", fimg, fexp);
        $readmemh(fimg, img);
        $readmemh(fexp, exp);
        #1000;
        btn0 = 0;
        #2000;
        for (n = 0; n < N; n = n + 1)
            send_byte(img[n]);
    end

    // ---- board -> host (UART receiver monitor) ----
    reg [7:0] rb;
    integer j;
    initial begin
        forever begin
            @(negedge uart_rxd_out);
            #(BIT / 2.0);
            if (uart_rxd_out !== 1'b0) begin
                frame_errors = frame_errors + 1;   // glitch, not a start bit
            end else begin
                for (j = 0; j < 8; j = j + 1) begin
                    #(BIT);
                    rb[j] = uart_rxd_out;
                end
                #(BIT);
                if (uart_rxd_out !== 1'b1) frame_errors = frame_errors + 1;
                if (rx_cnt < N) begin
                    if (rb !== exp[rx_cnt]) begin
                        errors = errors + 1;
                        if (errors <= 10)
                            $display("MISMATCH byte %0d (row %0d col %0d): got %0h expected %0h",
                                     rx_cnt, rx_cnt / WIDTH, rx_cnt % WIDTH, rb, exp[rx_cnt]);
                    end
                end
                rx_cnt = rx_cnt + 1;
            end
        end
    end

    // ---- LED checks ----
    integer hb_edges = 0, done_rises = 0;
    reg done_at_end_seen = 0;
    always @(led[0]) if (btn0 == 0) hb_edges = hb_edges + 1;
    always @(posedge led[1]) done_rises = done_rises + 1;

    // ---- finish ----
    initial begin
        wait (rx_cnt >= N);
        #(20 * BIT);                   // make sure nothing extra comes back
        if (rx_cnt != N) begin
            errors = errors + 1;
            $display("Extra bytes returned: %0d (expected %0d)", rx_cnt, N);
        end
        if (frame_errors != 0) begin
            errors = errors + 1;
            $display("UART framing errors seen: %0d", frame_errors);
        end
        if (hb_edges < 4) begin
            errors = errors + 1;
            $display("Heartbeat LED did not toggle (edges=%0d)", hb_edges);
        end
        if (done_rises != 1) begin
            errors = errors + 1;
            $display("Frame-done LED rose %0d times (expected 1)", done_rises);
        end
        $display("LEDs: heartbeat edges=%0d, frame-done rises=%0d, led=%b", hb_edges, done_rises, led);
        if (errors == 0) $display("TEST PASSED (%0d bytes returned over UART, all match)", rx_cnt);
        else             $display("TEST FAILED (%0d errors)", errors);
        $finish;
    end

    // watchdog: 2 frames' worth of UART time
    initial begin
        #(2.0 * N * 10.0 * 1.0e9 / 115200.0);
        $display("TEST FAILED (timeout, bytes returned = %0d of %0d)", rx_cnt, N);
        $finish;
    end
endmodule
