# RTL Communication Blocks: UART, SPI and FIFO

Synthesizable Verilog/SystemVerilog designs of three common digital interface
blocks, each with a self-checking testbench. Every testbench passes in the
Vivado 2025.2 simulator (xsim).

| Block | Language | Key features | Testbench result |
|---|---|---|---|
| **UART** (TX + RX + baud generator) | SystemVerilog | 8N1, parameterized clock and baud rate, 16× oversampling, mid-bit sampling, input synchronizer, glitch rejection, frame-error flag | 19 / 19 checks |
| **SPI** master and slave | Verilog | Mode 0 (CPOL = 0, CPHA = 0), MSB first, full-duplex 8-bit transfers, configurable SCLK divider | 52 / 52 transfers |
| **Synchronous FIFO** | Verilog | 8 × 8 bit, full/empty flags, overflow and underflow protection, simultaneous read and write | 19 / 19 checks |

Full output of the latest run: [docs/sim_results.txt](docs/sim_results.txt)

---

## UART

```mermaid
flowchart LR
    B["baud_rate_generator<br/>tx tick: 1 per bit<br/>rx tick: 16 per bit"] --> T["uart_transmitter<br/>IDLE → WAIT → START → DATA×8 → STOP"]
    B --> R["uart_receiver<br/>sync → START (mid-bit check) → DATA×8 → STOP"]
    T -- "tx (serial)" --> OUT((line))
    OUT2((line)) -- "rx (serial)" --> R
```

- **Frame:** 1 start bit (0), 8 data bits (LSB first), 1 stop bit (1). The line idles high.
- **Baud generator:** `CLK_FREQ` and `BAUD` are parameters. It produces a TX tick once per bit and an RX tick 16 times per bit.
- **Transmitter:** a start request waits for the next baud tick before driving the start bit, so every bit lasts exactly one bit period. The byte is captured when `start` is asserted, so the input bus can change during transmission.
- **Receiver:**
  - a 2-flop synchronizer on the serial input
  - the start bit is re-checked at its middle, so a low pulse shorter than half a bit is ignored
  - every data bit and the stop bit are sampled at their middle
  - a 0 stop bit sets `frame_error` and the byte is discarded
- **`uart_top`** connects all three blocks.

**Testbench (`tb_uart`, 50 MHz clock, 115200 baud):**

| Test | Checks |
|---|---|
| TX bit timing | all 10 bits of a `0x55` frame are exactly 434 clocks (8680 ns) |
| Loopback TX → RX | 8 corner bytes + 24 random bytes, back to back, received in order |
| Baud-rate error | frames sent 2 % fast and 2 % slow are received correctly |
| Glitch | a quarter-bit low pulse does not start a frame |
| Frame error | a 0 stop bit sets `frame_error`; the next good frame clears it |

## SPI

Mode 0: SCLK idles low. Data is sampled on the rising edge and changed on the
falling edge. The first bit is driven before the first edge.

- **`spi_master`:**
  - SCLK = `clk / (2 × CLK_DIV)`
  - an FSM with IDLE, DATA and COMPLETE states
  - `SS` low and `busy` high during the transfer
  - a one-cycle `done` pulse with `rx_data` valid
- **`spi_slave`:**
  - runs on SCLK and captures its transmit byte when `SS` falls
  - `SS` high resets its bit counters, so every transfer starts cleanly
  - `done` and `rx_data` stay valid after the transfer ends

**Testbenches:**

| Testbench | What it does | Result |
|---|---|---|
| `tb_spi_loopback` | master with MOSI wired to MISO; back-to-back transfers, a mid-run reset, random bytes | 23 / 23 |
| `tb_spi_slave` | a mode-0 master model drives the slave; checks MISO and `rx_data` | 4 / 4 (both directions) |
| `tb_spi_system` | master connected to slave; checks both directions of every exchange, fixed and random bytes | 25 / 25 |

## Synchronous FIFO

- 8 entries × 8 bits, with 3-bit read/write pointers and a 4-bit occupancy counter.
- `full` is set at 8 entries and `empty` at 0. Writes when full and reads when empty are ignored.
- A simultaneous read and write keeps the count unchanged. When the FIFO is empty, only the write happens.
- Read data is valid in the same cycle as `rd`.

**Testbench (`tb_fifo`):** fill to full, overflow attempt, read back in order,
empty, simultaneous read/write order, reset, overflow and underflow. 19 checks.

---

## Bugs found and fixed during verification

The first versions of these designs passed simple testbenches, but stricter
self-checking tests exposed several bugs:

| Block | Bug | Fix |
|---|---|---|
| SPI master | `rx_data` was copied from the shift register one shift before the last bit was sampled, so every received byte was off by one bit (`0x3C` read back as `0x1E`) | Sample MISO only on rising SCLK edges and copy `rx_data` on the final falling edge, after all 8 samples |
| SPI slave | `rx_data` never updated, and MISO lost its first bit for some bytes | Capture the transmit byte when `SS` falls, keep separate transmit and receive bit counters cleared by `SS`, and register the 8th received bit directly |
| UART transmitter | The start bit began immediately but ended on the next baud tick, so it could be anywhere from 1 clock to 1 bit long (measured 8560 ns instead of 8680 ns) | New WAIT state: the start bit begins on a baud tick |
| UART receiver | It treated `rx_enable` as a level and dropped to IDLE whenever it was low, so it could not work with the 1-clock baud tick; it was tested with one byte only | Rewritten to count 16× ticks, with mid-bit sampling, a synchronizer, glitch rejection and a frame-error flag |
| FIFO | The combinational block used non-blocking assignments and left `data_out` unassigned in reset, which infers a latch | Blocking assignments, `data_out` assigned on every path |

Two testbench timing races were also fixed. `start` is now held until the
master reports `busy`, and `SS` is released after the last sampling edge,
not on it.

## Repository layout

```
uart/rtl/   baud_rate_generator.sv  uart_transmitter.sv  uart_receiver.sv  uart_top.sv
uart/tb/    tb_uart.sv
spi/rtl/    spi_master.v  spi_slave.v
spi/tb/     tb_spi_loopback.v  tb_spi_slave.v  tb_spi_system.v
fifo/rtl/   fifo.v
fifo/tb/    tb_fifo.v
sim/        run_sim.bat
docs/       sim_results.txt
```

## Running the simulations

```bat
<Vivado install>\settings64.bat
sim\run_sim.bat            :: all five testbenches
sim\run_sim.bat tb_uart    :: one testbench
```

In the Vivado GUI, add the `rtl` files as design sources and the `tb` files as
simulation sources, set a testbench as the simulation top, and run
**Behavioral Simulation**. Each testbench prints `PASS` / `FAIL` lines and a
final summary.

## Possible next steps

- Parity and configurable data/stop bits for the UART
- SPI modes 1–3 (CPOL/CPHA parameters) and multi-byte bursts
- Parameterized FIFO depth and width, and an asynchronous (dual-clock) FIFO with Gray-code pointers
- Synthesis and testing on an FPGA board
