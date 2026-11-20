/*
 * Copyright (c) 2026 Carson Ball
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// UART echo: every byte received on RX is sent back out on TX.
// with ui_in[0] high, letters come back with their case swapped (a <-> A).
//
// runs at 10 MHz, 115200 baud, 8N1. uses Tiny Tapeout's standard UART
// pins (RX = ui_in[3], TX = uo_out[4]) so the demo board's USB serial works.
//
// pins:
//   ui_in[0]     case swap on/off
//   ui_in[3]     RX
//   uo_out[0]    TX busy
//   uo_out[1]    framing error on the last byte
//   uo_out[2]    flips every time a byte is received
//   uo_out[4]    TX
//   uio_out[7:0] last byte received (all 8 uio pins are outputs)
module tt_um_cmb42038_uart (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

    // 10 MHz / 115200 baud = 86.8, rounded to 87
    localparam CLKS_PER_BIT = 87;

    wire swap_case = ui_in[0];

    // ---------- receiver ----------
    wire [7:0] rx_data;
    wire       rx_valid;
    wire       rx_error;

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) rx_inst (
        .clk(clk),
        .rst_n(rst_n),
        .rx(ui_in[3]),
        .data(rx_data),
        .valid(rx_valid),
        .frame_error(rx_error)
    );

    // ---------- transmitter ----------
    reg  [7:0] tx_data;
    reg        tx_start;
    wire       tx;
    wire       tx_busy;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) tx_inst (
        .clk(clk),
        .rst_n(rst_n),
        .start(tx_start),
        .data(tx_data),
        .tx(tx),
        .busy(tx_busy)
    );

    // flipping bit 5 swaps the case of a letter in ASCII ('a' = 0x61, 'A' = 0x41)
    function [7:0] reply;
        input [7:0] c;
        input       swap;
        begin
            if (swap && ((c >= 8'h41 && c <= 8'h5A) || (c >= 8'h61 && c <= 8'h7A)))
                reply = c ^ 8'h20;
            else
                reply = c;
        end
    endfunction

    // ---------- glue ----------
    // a byte can finish arriving while the last echo is still going out,
    // so hold one byte here until the transmitter is free
    reg [7:0] last_byte;      // shown on the uio pins
    reg       got_byte;       // flips on every byte received
    reg       pending;        // a reply is waiting to be sent
    reg [7:0] pending_byte;

    always @(posedge clk) begin
        if (!rst_n) begin
            last_byte    <= 8'd0;
            got_byte     <= 1'b0;
            pending      <= 1'b0;
            pending_byte <= 8'd0;
            tx_data      <= 8'd0;
            tx_start     <= 1'b0;
        end else begin
            tx_start <= 1'b0;   // start is only ever a one-clock pulse

            // send the waiting reply once the transmitter is free.
            // (tx_start check: busy doesn't go high until the clock after start)
            if (pending && !tx_busy && !tx_start) begin
                tx_data  <= pending_byte;
                tx_start <= 1'b1;
                pending  <= 1'b0;
            end

            // new byte in. this comes second so if both happen on the same
            // clock, the new byte is kept as pending instead of lost
            if (rx_valid) begin
                last_byte    <= rx_data;
                got_byte     <= ~got_byte;
                pending      <= 1'b1;
                pending_byte <= reply(rx_data, swap_case);
            end
        end
    end

    // ---------- outputs ----------
    assign uo_out  = {3'b000, tx, 1'b0, got_byte, rx_error, tx_busy};
    assign uio_out = last_byte;
    assign uio_oe  = 8'hFF;   // all uio pins are outputs

    // List all unused inputs to prevent warnings
    wire _unused = &{ena, ui_in[7:4], ui_in[2:1], uio_in, 1'b0};

endmodule
