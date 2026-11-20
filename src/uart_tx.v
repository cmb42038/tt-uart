/*
 * Copyright (c) 2026 Carson Ball
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// uart_tx.v - sends one byte over a serial line
//
// frame format is 8N1: 1 start bit (0), 8 data bits (lowest bit first),
// no parity bit, 1 stop bit (1). the line sits at 1 when nothing is sent.
//
// each bit is held on the line for CLKS_PER_BIT clock cycles.
// 10 MHz clock / 115200 baud = 86.8, so 87 is close enough (0.2% off)
module uart_tx #(
    parameter CLKS_PER_BIT = 87
) (
    input  wire       clk,
    input  wire       rst_n,    // reset, active low
    input  wire       start,    // high for one clock to start sending data
    input  wire [7:0] data,     // byte to send
    output reg        tx,       // the serial line
    output wire       busy      // high while a byte is being sent
);

    // states
    localparam IDLE  = 2'd0;
    localparam START = 2'd1;
    localparam DATA  = 2'd2;
    localparam STOP  = 2'd3;

    // last clock count of a bit, sized to match clk_count
    localparam [6:0] LAST = CLKS_PER_BIT - 1;

    reg [1:0] state;
    reg [6:0] clk_count;   // clocks spent on the current bit (7 bits = up to 127)
    reg [2:0] bit_index;   // which data bit is being sent, 0 to 7
    reg [7:0] data_reg;    // copy of data, so it can't change halfway through

    assign busy = (state != IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            state     <= IDLE;
            tx        <= 1'b1;   // line idles high
            clk_count <= 7'd0;
            bit_index <= 3'd0;
            data_reg  <= 8'd0;
        end else begin
            case (state)
                IDLE: begin
                    tx        <= 1'b1;
                    clk_count <= 7'd0;
                    bit_index <= 3'd0;
                    if (start) begin
                        data_reg <= data;
                        state    <= START;
                    end
                end

                // start bit: pull the line low for one bit time
                START: begin
                    tx <= 1'b0;
                    if (clk_count == LAST) begin
                        clk_count <= 7'd0;
                        state     <= DATA;
                    end else begin
                        clk_count <= clk_count + 7'd1;
                    end
                end

                // data bits: send bit 0 first, then 1, ... up to 7
                DATA: begin
                    tx <= data_reg[bit_index];
                    if (clk_count == LAST) begin
                        clk_count <= 7'd0;
                        if (bit_index == 3'd7)
                            state <= STOP;
                        else
                            bit_index <= bit_index + 3'd1;
                    end else begin
                        clk_count <= clk_count + 7'd1;
                    end
                end

                // stop bit: line back high for one bit time, then done
                STOP: begin
                    tx <= 1'b1;
                    if (clk_count == LAST) begin
                        clk_count <= 7'd0;
                        state     <= IDLE;
                    end else begin
                        clk_count <= clk_count + 7'd1;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
