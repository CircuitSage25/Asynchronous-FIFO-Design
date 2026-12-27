# Asynchronous FIFO with Gray pointers

[![Verilog RTL](assets/verilog.svg)](rtl/design.v) [![RTL and gate-level regression](https://github.com/CircuitSage25/Asynchronous-FIFO-Design/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/CircuitSage25/Asynchronous-FIFO-Design/actions/workflows/verify.yml)

Move bytes between two independent clocks without losing order. Each side decides whether it can accept a request using its local pointer and a delayed copy of the remote pointer.

[**Verilog RTL**](rtl/design.v) · [SystemVerilog bench](tb/bench.sv) · [Verification results](results/summary.txt) · [Synthesis report](results/synthesis.txt)

## Simulation result

Reads begin while writes are blocked. The write side observes freed space after the read pointer crosses domains.

![Dual-clock FIFO  /  draining a full queue in Icarus Verilog](results/simulation.png)

The screenshot shows a window of the RTL trace with hexadecimal buses. The console reports the complete run.

## Architecture

```mermaid
flowchart LR
W[Push and wdata] --> M[Dual clock storage]
  M --> D[Registered read data]
  WP[Write pointer] -->|Gray| WS[Two stages in read domain]
  WS --> E[Empty check]
  RP[Read pointer] --> E
  RP -->|Gray| RS[Two stages in write domain]
  RS --> F[Full check]
  WP --> F
```

`async_fifo` defaults to 16 entries of 8 bits. Capacity is `2**ADDR`. Each pointer includes one extra wrap bit. Only registered Gray pointers cross through two synchronizer stages. The data travels through the storage array.

| Domain | Transfer rule |
|---|---|
| Write | On a rising `wclk` with `push && wready`, store `wdata` and advance. Full blocks further writes. |
| Read | On a rising `rclk` with `pop && rvalid`, advance and register the old head in `rdata`. Read data becomes usable **after** this edge. |
| Reset | Assert `arst_n` low for both domains. Keep both clocks running. Local enables wait for two release stages. Discard old storage contents. |

For a binary pointer `p`, Gray encoding is `p ^ (p >> 1)`. Equality of the next read pointer and synchronized write pointer means empty. Full corresponds to one complete lap, which inverts the top two Gray bits. At depth 16 the five-bit XOR mask is `11000`. A stale pointer can keep a flag asserted after space or data becomes available.

## Verification

An independent ring buffer records accepted writes and compares each accepted read after the edge. Clock periods in nanoseconds are (4, 12), (12, 4) and (8, 10), with a one-nanosecond offset. Each case forces a fill, blocked writes, a drain, blocked reads, seeded concurrent traffic and a final drain. The bench checks overflow, underflow, data order and all 17 occupancy values. A read before the first accepted pop may show X.

```text
COVER 3 clock pairs | occupancy 0..16 | blocked pushes 514 | blocked pops 681
PASS 745 writes | 745 ordered reads | 3 complete drains
```

The same assertions passed in [Icarus RTL](results/rtl.log), [Verilator RTL](results/verilator.log) and [Icarus after Yosys synthesis](results/netlist.log). The regression compares the coverage and pass lines across runs. The [fault log](results/faults.txt) records three intentionally broken copies that compiled and then failed assertions. These checks measure specific scenarios and faults.

## Reproduce the tests

From a clean checkout on Ubuntu 24.04 or Debian 13, run

```sh
sudo apt-get update
sudo apt-get install -y python3 make iverilog verilator g++ yosys gtkwave
make sim                 # Icarus only
make verify              # two simulators, synthesis, netlist replay, faults and links
gtkwave build/trace.vcd  # optional interactive inspection
```

The [build scripts](scripts/) keep temporary files in `build/`. Compare `trace.vcd` with `netlist.vcd` using the bench signals. To refresh [results](results/), install Playwright in a Python virtual environment, run `python -m playwright install chromium` and then `make capture`. The [CI workflow](.github/workflows/verify.yml) checks the recorded coverage and retains logs and VCD files for seven days.

GitHub language statistics count the Verilog implementation. SystemVerilog tests and Python automation are tracked separately.

## Limits and next experiment

Simulation covers offset clock edges and logical ordering. It cannot model analog metastability or establish CDC signoff. A hardware flow must check reset recovery and removal, constrain Gray-bus delay and skew, and verify RAM inference. Next, prove no overflow and underflow under arbitrary clock interleavings. Yosys reports generic cells. The tests establish no board measurements, timing closure or physical area.

## Interview questions

Why does a one-lap offset invert two Gray bits? Can a slower receiver skip multiple valid pointer values?

## References and license

Clifford E. Cummings, *Simulation and Synthesis Techniques for Asynchronous FIFO Design*, SNUG 2002 · [Yosys](https://yosyshq.readthedocs.io/projects/yosys/en/latest/) · [MIT](LICENSE) · [Engineering portfolio](https://github.com/CircuitSage25/ECE-Engineering-Portfolio)
