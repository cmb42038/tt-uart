![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# UART Echo (Tiny Tapeout)

A UART receiver and transmitter in Verilog, built for the [Tiny Tapeout](https://tinytapeout.com) TTSKY26d shuttle (SkyWater 130 nm). Every byte received on RX is sent back on TX. With case swap on, letters come back with their case flipped.

- 115200 baud, 8N1, 10 MHz clock
- Two flip-flop synchronizer and mid-bit sampling on RX, noise pulse rejection, framing error detection
- One-byte buffer so back-to-back bytes are all echoed
- Uses Tiny Tapeout's standard UART pins (RX = `ui_in[3]`, TX = `uo_out[4]`)

Full description and pinout: [docs/info.md](docs/info.md)

## Files

| File | What it is |
|------|------------|
| `src/project.v` | Top module `tt_um_cmb42038_uart`: connects RX, TX, and the pins |
| `src/uart_rx.v` | Receiver |
| `src/uart_tx.v` | Transmitter |
| `test/test.py` | cocotb test of the whole chip (run automatically by GitHub Actions) |
| `test/unit/` | Self-checking Verilator testbenches for the receiver and transmitter |

## Running the tests

Unit tests (Verilator 5 or newer), from the repo root:

```
verilator --binary --trace -Wall -Wno-fatal --top-module uart_tx_tb src/uart_tx.v test/unit/uart_tx_tb.sv && ./obj_dir/Vuart_tx_tb
verilator --binary --trace -Wall -Wno-fatal --top-module uart_rx_tb src/uart_rx.v test/unit/uart_rx_tb.sv && ./obj_dir/Vuart_rx_tb
```

Each prints `PASS` with the number of tests.

Whole-chip test (needs Icarus Verilog and `pip install -r test/requirements.txt`):

```
cd test && make -B
```

## Related

The same UART is meant to be added to my RISC-V CPU so C programs can print over USB: [github.com/cmb42038/riscv-cpu](https://github.com/cmb42038/riscv-cpu)

## What is Tiny Tapeout?

Tiny Tapeout is an educational project that makes it cheaper and easier to get digital designs manufactured on a real chip. Many small designs share one chip, and each gets a "tile." To learn more, visit https://tinytapeout.com.
