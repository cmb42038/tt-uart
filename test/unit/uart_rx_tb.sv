// uart_rx_tb.sv - self-checking testbench for uart_rx
//
// drives real UART frames onto rx and checks what comes out: good bytes,
// back-to-back bytes, a short noise pulse, and a frame with a bad stop bit

`timescale 1ns / 1ps

module uart_rx_tb;

    localparam CLKS = 87;   // clocks per bit, same as the real design

    // 10 MHz clock = 100 ns period
    reg clk = 0;
    always #50 clk = ~clk;

    reg        rst_n = 0;
    reg        rx    = 1;   // line idles high
    wire [7:0] data;
    wire       valid;
    wire       frame_error;

    uart_rx #(.CLKS_PER_BIT(CLKS)) dut (
        .clk(clk),
        .rst_n(rst_n),
        .rx(rx),
        .data(data),
        .valid(valid),
        .frame_error(frame_error)
    );

    // record every byte the receiver reports
    integer   valid_count = 0;
    reg [7:0] got [0:31];

    always @(posedge clk) begin
        if (valid) begin
            got[valid_count] = data;
            valid_count = valid_count + 1;
        end
    end

    integer tests  = 0;
    integer errors = 0;

    task automatic check(input logic ok, input string name);
        tests = tests + 1;
        if (!ok) begin
            errors = errors + 1;
            $display("FAIL: %s", name);
        end
    endtask

    // drive one frame: start bit, 8 data bits lowest first, stop bit
    task automatic send_frame(input logic [7:0] b, input logic stop_bit);
        rx = 1'b0;
        repeat (CLKS) @(posedge clk);
        for (int i = 0; i < 8; i++) begin
            rx = b[i];
            repeat (CLKS) @(posedge clk);
        end
        rx = stop_bit;
        repeat (CLKS) @(posedge clk);
        rx = 1'b1;
    endtask

    // send a good byte and check it comes out exactly once
    task automatic receive_and_check(input logic [7:0] b);
        integer count_before;
        count_before = valid_count;
        send_frame(b, 1'b1);
        repeat (10) @(posedge clk);
        check(valid_count == count_before + 1, $sformatf("one valid pulse for 0x%02h", b));
        check(got[count_before] == b, $sformatf("received 0x%02h", b));
        check(data == b, $sformatf("data output holds 0x%02h", b));
        check(frame_error == 1'b0, $sformatf("no frame error for 0x%02h", b));
    endtask

    integer before;

    initial begin
        $dumpfile("uart_rx_tb.vcd");
        $dumpvars(0, uart_rx_tb);

        repeat (5) @(posedge clk);
        rst_n = 1;
        repeat (5) @(posedge clk);

        check(valid_count == 0, "no bytes after reset");
        check(frame_error == 1'b0, "no frame error after reset");

        // good bytes, each with a bit of idle time after
        receive_and_check(8'hA5);
        receive_and_check(8'h00);
        receive_and_check(8'hFF);
        receive_and_check(8'h41);   // 'A'

        // three bytes with no gap between them
        before = valid_count;
        send_frame(8'h55, 1'b1);
        send_frame(8'h47, 1'b1);    // 'G'
        send_frame(8'hC3, 1'b1);
        repeat (10) @(posedge clk);
        check(valid_count == before + 3, "three back-to-back bytes received");
        check(got[before]     == 8'h55, "back-to-back byte 1");
        check(got[before + 1] == 8'h47, "back-to-back byte 2");
        check(got[before + 2] == 8'hC3, "back-to-back byte 3");

        // a short low pulse (noise, less than half a bit) should be ignored
        before = valid_count;
        rx = 1'b0;
        repeat (20) @(posedge clk);
        rx = 1'b1;
        repeat (20 * CLKS) @(posedge clk);
        check(valid_count == before, "noise pulse ignored");
        receive_and_check(8'h3C);   // still works after the noise

        // bad stop bit: should flag an error and not report the byte
        before = valid_count;
        send_frame(8'h55, 1'b0);
        repeat (2 * CLKS) @(posedge clk);
        check(frame_error == 1'b1, "frame error on bad stop bit");
        check(valid_count == before, "bad frame not reported");
        repeat (20 * CLKS) @(posedge clk);
        check(valid_count == before, "no fake byte after bad frame");

        // next good byte clears the error
        receive_and_check(8'h99);

        if (errors == 0)
            $display("PASS: %0d tests", tests);
        else
            $display("FAIL: %0d of %0d tests failed", errors, tests);
        $finish;
    end

endmodule
