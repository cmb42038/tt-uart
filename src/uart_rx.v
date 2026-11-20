/*
 * Copyright (c) 2026 Carson Ball
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// uart_rx.v - receives one byte from a serial line
//
// frame format is 8N1, same as uart_tx: start bit (0), 8 data bits
// lowest bit first, stop bit (1). the line sits at 1 when idle.
//
// the trick is finding the middle of each bit. when the line first drops
// to 0 (start of the start bit), wait half a bit time to get to the middle,
// then every full bit time after that lands in the middle of the next bit.
module uart_rx #(
    parameter CLKS_PER_BIT = 87
) (
    input  wire       clk,
    input  wire       rst_n,        // reset, active low
    input  wire       rx,           // the serial line (not synced to clk)
    output reg  [7:0] data,         // last byte received
    output reg        valid,        // high for one clock when data is new
    output reg        frame_error   // stop bit was 0 on the last frame
);

    // states
    localparam IDLE  = 2'd0;
    localparam START = 2'd1;
    localparam DATA  = 2'd2;
    localparam STOP  = 2'd3;

    // counts sized to match clk_count
    localparam [6:0] LAST = CLKS_PER_BIT - 1;         // end of a full bit
    localparam [6:0] HALF = (CLKS_PER_BIT - 1) / 2;   // middle of a bit

    // rx comes from outside the chip and can change at any time, so pass
    // it through 2 flip-flops first to avoid metastability.
    // rx_prev is one clock older than rx_sync, to spot the 1 -> 0 edge
    reg rx_meta;
    reg rx_sync;
    reg rx_prev;

    always @(posedge clk) begin
        if (!rst_n) begin
            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
            rx_prev <= 1'b1;
        end else begin
            rx_meta <= rx;
            rx_sync <= rx_meta;
            rx_prev <= rx_sync;
        end
    end

    reg [1:0] state;
    reg [6:0] clk_count;   // clocks spent in the current bit
    reg [2:0] bit_index;   // which data bit is next, 0 to 7
    reg [7:0] shift;       // bits come in here, lowest bit first

    always @(posedge clk) begin
        if (!rst_n) begin
            state       <= IDLE;
            clk_count   <= 7'd0;
            bit_index   <= 3'd0;
            shift       <= 8'd0;
            data        <= 8'd0;
            valid       <= 1'b0;
            frame_error <= 1'b0;
        end else begin
            valid <= 1'b0;   // only high for one clock at a time

            case (state)
                // wait for the line to drop from 1 to 0: that's the start
                // bit beginning. checking for the edge (not just a 0) means
                // that after a bad frame, it waits for the line to go back
                // high before looking for the next byte
                IDLE: begin
                    clk_count <= 7'd0;
                    bit_index <= 3'd0;
                    if (rx_prev == 1'b1 && rx_sync == 1'b0)
                        state <= START;
                end

                // go to the middle of the start bit and make sure it's
                // still 0. if not, it was just noise, so go back to idle
                START: begin
                    if (clk_count == HALF) begin
                        clk_count <= 7'd0;
                        if (rx_sync == 1'b0)
                            state <= DATA;
                        else
                            state <= IDLE;
                    end else begin
                        clk_count <= clk_count + 7'd1;
                    end
                end

                // one full bit time later = middle of the next data bit.
                // shift each bit in from the top, so after 8 bits the
                // first one ends up at the bottom (bit 0)
                DATA: begin
                    if (clk_count == LAST) begin
                        clk_count <= 7'd0;
                        shift     <= {rx_sync, shift[7:1]};
                        if (bit_index == 3'd7)
                            state <= STOP;
                        else
                            bit_index <= bit_index + 3'd1;
                    end else begin
                        clk_count <= clk_count + 7'd1;
                    end
                end

                // middle of the stop bit: it should be 1. only report the
                // byte if it is, otherwise flag a framing error
                STOP: begin
                    if (clk_count == LAST) begin
                        clk_count <= 7'd0;
                        state     <= IDLE;
                        if (rx_sync == 1'b1) begin
                            data        <= shift;
                            valid       <= 1'b1;
                            frame_error <= 1'b0;
                        end else begin
                            frame_error <= 1'b1;
                        end
                    end else begin
                        clk_count <= clk_count + 7'd1;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
