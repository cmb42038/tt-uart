<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project is a UART (universal asynchronous receiver-transmitter) that echoes back every byte it receives.

It has three parts:

- **Receiver (`uart_rx.v`)**: passes RX through a two flip-flop synchronizer, waits for the falling edge of a start bit, moves to the middle of the bit, then samples each of the 8 data bits one bit time apart. A byte is only reported if its stop bit is 1. Otherwise the framing error flag is set. Short noise pulses on RX are ignored, because the start bit is re-checked at its middle.
- **Transmitter (`uart_tx.v`)**: a four-state machine (idle, start, data, stop) that holds each bit on TX for one bit time.
- **Top level**: when a byte arrives, it is shown on the `uio` pins and queued as the reply. A one-byte buffer holds the reply if the transmitter is still busy, so bytes sent back to back are all echoed. With `CASE_SWAP` (`ui[0]`) high, letters are sent back with their case swapped (`a` becomes `A`, `Z` becomes `z`) by flipping ASCII bit 5.

Serial format: 115200 baud, 8 data bits, no parity, 1 stop bit (8N1), with a 10 MHz clock (87 clocks per bit, about 0.2% from the exact baud rate).

| Pin | Function |
|-----|----------|
| `ui[0]` | Case swap on/off |
| `ui[3]` | RX (serial in) |
| `uo[0]` | TX busy |
| `uo[1]` | Framing error on the last byte |
| `uo[2]` | Toggles each time a byte is received |
| `uo[4]` | TX (serial out) |
| `uio[7:0]` | Last byte received (outputs) |

RX and TX use Tiny Tapeout's standard UART pins, so the demo board's RP2040 can be used as the serial connection.

## How to test

1. Set the project clock to 10 MHz and reset the design.
2. Connect a serial terminal at 115200 baud, 8N1, to RX (`ui[3]`) and TX (`uo[4]`), either through the demo board's RP2040 UART or a 3.3 V USB-serial adapter.
3. Type characters. Each one should come straight back, and its value should appear on the `uio` pins. `uo[2]` flips on every byte.
4. Set `ui[0]` high and type letters. They come back with the opposite case.

In simulation, `test/test.py` (cocotb) sends real UART frames into RX and decodes TX. It covers echo, case swap, back-to-back bytes, the toggle output, and framing errors. Unit testbenches for the receiver and transmitter are in `test/unit/`.

## External hardware

None required. Optionally, a 3.3 V USB-serial adapter can be used instead of the demo board's RP2040.
