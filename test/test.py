# SPDX-FileCopyrightText: © 2026 Carson Ball
# SPDX-License-Identifier: Apache-2.0
#
# Tests the whole chip like a laptop would: send bytes into RX as a real
# UART signal and decode what comes back out of TX.

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

CLKS_PER_BIT = 87   # 10 MHz / 115200 baud, same as the design
RX_PIN = 3          # ui_in[3]
TX_PIN = 4          # uo_out[4]


def tx_line(dut):
    """Current value of the chip's TX pin."""
    return (int(dut.uo_out.value) >> TX_PIN) & 1


def set_inputs(dut, rx, swap):
    """Drive ui_in: RX on bit 3, case swap on bit 0, everything else 0."""
    dut.ui_in.value = (rx << RX_PIN) | (swap & 1)


async def reset(dut):
    clock = Clock(dut.clk, 100, unit="ns")   # 10 MHz
    cocotb.start_soon(clock.start())
    dut.ena.value = 1
    set_inputs(dut, rx=1, swap=0)            # RX idles high
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 10)


async def uart_send(dut, byte, swap=0):
    """Send one byte into RX: start bit, 8 data bits lowest first, stop bit."""
    bits = [0] + [(byte >> i) & 1 for i in range(8)] + [1]
    for b in bits:
        set_inputs(dut, rx=b, swap=swap)
        await ClockCycles(dut.clk, CLKS_PER_BIT)


async def uart_receive(dut, count=1, timeout_bits=40):
    """Decode `count` bytes from TX, sampling each bit in its middle."""
    received = []
    for _ in range(count):
        # wait for the start bit (line drops to 0)
        waited = 0
        while tx_line(dut) == 1:
            await ClockCycles(dut.clk, 1)
            waited += 1
            assert waited < timeout_bits * CLKS_PER_BIT, "timed out waiting for a start bit on TX"

        # middle of the start bit
        await ClockCycles(dut.clk, CLKS_PER_BIT // 2)
        assert tx_line(dut) == 0, "start bit glitch on TX"

        # data bits, lowest first
        value = 0
        for i in range(8):
            await ClockCycles(dut.clk, CLKS_PER_BIT)
            value |= tx_line(dut) << i

        # stop bit
        await ClockCycles(dut.clk, CLKS_PER_BIT)
        assert tx_line(dut) == 1, f"bad stop bit after 0x{value:02x}"
        received.append(value)
    return received


async def echo(dut, byte, swap=0):
    """Send a byte and return what the chip sends back."""
    listener = cocotb.start_soon(uart_receive(dut, 1))
    await uart_send(dut, byte, swap)
    result = await listener
    return result[0]


@cocotb.test()
async def test_idle_after_reset(dut):
    await reset(dut)
    assert tx_line(dut) == 1, "TX should idle high"
    assert int(dut.uio_oe.value) == 0xFF, "all uio pins should be outputs"
    assert int(dut.uo_out.value) & 0b111 == 0, "busy, error and toggle should be 0"


@cocotb.test()
async def test_echo(dut):
    await reset(dut)
    for ch in b"Hi5!":
        got = await echo(dut, ch)
        assert got == ch, f"sent 0x{ch:02x}, got back 0x{got:02x}"
        assert int(dut.uio_out.value) == ch, "uio pins should show the last byte received"


@cocotb.test()
async def test_case_swap(dut):
    await reset(dut)
    cases = [(ord("a"), ord("A")), (ord("Z"), ord("z")), (ord("m"), ord("M")),
             (ord("5"), ord("5")), (ord("@"), ord("@")), (ord("["), ord("["))]
    for sent, expected in cases:
        got = await echo(dut, sent, swap=1)
        assert got == expected, f"swap: sent {chr(sent)!r}, expected {chr(expected)!r}, got {chr(got)!r}"


@cocotb.test()
async def test_back_to_back(dut):
    """Bytes sent with no gap between them should all come back in order."""
    await reset(dut)
    message = b"UGA"
    listener = cocotb.start_soon(uart_receive(dut, len(message)))
    for ch in message:
        await uart_send(dut, ch)
    got = bytes(await listener)
    assert got == message, f"sent {message!r}, got back {got!r}"


@cocotb.test()
async def test_byte_toggle(dut):
    await reset(dut)
    toggle_before = (int(dut.uo_out.value) >> 2) & 1
    await echo(dut, 0x42)
    toggle_after = (int(dut.uo_out.value) >> 2) & 1
    assert toggle_after != toggle_before, "uo_out[2] should flip when a byte arrives"


@cocotb.test()
async def test_framing_error(dut):
    """A frame whose stop bit is 0 should set the error flag and not be echoed."""
    await reset(dut)
    # start bit, 8 data bits of 0x55, then a 0 where the stop bit should be
    bits = [0] + [(0x55 >> i) & 1 for i in range(8)] + [0]
    for b in bits:
        set_inputs(dut, rx=b, swap=0)
        await ClockCycles(dut.clk, CLKS_PER_BIT)
    set_inputs(dut, rx=1, swap=0)
    await ClockCycles(dut.clk, CLKS_PER_BIT)
    assert (int(dut.uo_out.value) >> 1) & 1 == 1, "frame error flag should be set"

    # wait a couple of byte times: nothing should come out on TX
    for _ in range(25 * CLKS_PER_BIT):
        assert tx_line(dut) == 1, "a bad frame should not be echoed"
        await ClockCycles(dut.clk, 1)

    # a good byte afterward clears the flag and echoes normally
    got = await echo(dut, ord("K"))
    assert got == ord("K")
    assert (int(dut.uo_out.value) >> 1) & 1 == 0, "frame error flag should clear after a good byte"
