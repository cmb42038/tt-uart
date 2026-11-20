// uart_tx_tb.sv - self-checking testbench for uart_tx
//
// sends a few bytes and checks every bit of each frame by sampling the
// tx line in the middle of each bit, the same way a real receiver would

`timescale 1ns / 1ps

module uart_tx_tb;

    localparam CLKS = 87;   // clocks per bit, same as the real design

    // 10 MHz clock = 100 ns period, so flip every 50 ns
    reg clk = 0;
    always #50 clk = ~clk;

    reg       rst_n = 0;
    reg       start = 0;
    reg [7:0] data  = 8'd0;
    wire      tx;
    wire      busy;

    uart_tx #(.CLKS_PER_BIT(CLKS)) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .data(data),
        .tx(tx),
        .busy(busy)
    );

    integer tests  = 0;
    integer errors = 0;

    task automatic check(input logic ok, input string name);
        tests = tests + 1;
        if (!ok) begin
            errors = errors + 1;
            $display("FAIL: %s", name);
        end
    endtask

    // send one byte and check the whole frame
    task automatic send_and_check(input logic [7:0] b);
        // start it on a falling edge so nothing changes right at the rising edge
        @(negedge clk);
        data  = b;
        start = 1;
        @(negedge clk);
        start = 0;

        // wait for the start bit, then go to the middle of it
        wait (tx == 1'b0);
        repeat (CLKS / 2) @(posedge clk);
        check(tx == 1'b0, $sformatf("start bit of 0x%02h", b));
        check(busy == 1'b1, $sformatf("busy while sending 0x%02h", b));

        // each data bit is one bit time later, lowest bit first
        for (int i = 0; i < 8; i++) begin
            repeat (CLKS) @(posedge clk);
            check(tx == b[i], $sformatf("bit %0d of 0x%02h", i, b));
        end

        // stop bit
        repeat (CLKS) @(posedge clk);
        check(tx == 1'b1, $sformatf("stop bit of 0x%02h", b));

        // a bit time later it should be done
        repeat (CLKS) @(posedge clk);
        check(busy == 1'b0, $sformatf("not busy after 0x%02h", b));
        check(tx == 1'b1, $sformatf("line idle high after 0x%02h", b));
    endtask

    initial begin
        $dumpfile("uart_tx_tb.vcd");
        $dumpvars(0, uart_tx_tb);

        // hold reset for a few clocks
        repeat (5) @(posedge clk);
        rst_n = 1;
        repeat (5) @(posedge clk);

        check(tx == 1'b1, "line idles high after reset");
        check(busy == 1'b0, "not busy after reset");

        // a mix of patterns: alternating bits, all 0s, all 1s, and a letter
        send_and_check(8'hA5);
        send_and_check(8'h00);
        send_and_check(8'hFF);
        send_and_check(8'h41);   // 'A'

        if (errors == 0)
            $display("PASS: %0d tests", tests);
        else
            $display("FAIL: %0d of %0d tests failed", errors, tests);
        $finish;
    end

endmodule
