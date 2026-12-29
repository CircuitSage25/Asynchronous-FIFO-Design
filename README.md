# Asynchronous FIFO with Gray-code pointers

[![Verilog RTL](assets/verilog.svg)](rtl/design.v) [![RTL and gate-level regression](https://github.com/CircuitSage25/Asynchronous-FIFO-Design/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/CircuitSage25/Asynchronous-FIFO-Design/actions/workflows/verify.yml)

A 16-entry FIFO transfers bytes between independent clocks. Each side uses a synchronized Gray pointer to decide when storage is available. The full and empty flags can lag activity in the other domain.

[**RTL · async_fifo**](rtl/design.v) · [Verilog test](tb/check_v.v) · [SystemVerilog bench](tb/bench.sv) · [Verification results](https://github.com/CircuitSage25/ECE-Engineering-Portfolio/blob/main/RTL_PROTOCOL_RESULTS.md#project-9)

## Run a Verilog-only test

With Icarus Verilog, Python 3 and Make installed, run `make verilog` from the repository root. The [runner](scripts/verilog.py) compiles the design and the standalone bench using `iverilog -g2005`. No SystemVerilog sources are needed.

The bench fills all 16 slots, asserts reset between edges and releases the write domain while the read clock is stopped. It restarts the reader and drives coincident edges. A new sequence from `00` through `7F` checks that no pre-reset data escapes.

```text
PASS reset at full | stopped read clock | 128 ordered bytes | 124 simultaneous transfers
```

[View the RTL and synthesized netlist result](results/verilog.txt)

## Simulation Results (Required)

The annotated reference below pairs the test requirements with the original simulation output.

The first pop must return the oldest byte, `A9`. The write side must wait for the synchronized read pointer before accepting another write.

![Annotated reference for Dual-clock FIFO – draining a full queue](results/simulation.png)

## Simulation Results (Observed)

Native GTKWave 3.3.121 capture from the Icarus Verilog simulation. Marker times are in nanoseconds and bus values are hexadecimal.

**320 ns** · `rdata=A9` and `rvalid=1` while the write domain still reports `full=1` and `wready=0`.

![GTKWave capture of Dual-clock FIFO – draining a full queue](results/gtkwave.png)

<details>
<summary>Reopen this waveform in GTKWave</summary>

After installing the project dependencies and GTKWave, run `make verify` from the repository root. Open the generated trace with the saved signal layout and marker.

```sh
gtkwave -6 -r results/gtkwave.rc build/trace.vcd results/gtkwave.gtkw
```

</details>

## Architecture and interface

```mermaid
flowchart LR
  W[Push and wdata] --> M[Dual clock storage]
  W --> WP[Write pointer]
  R[Pop] --> RP[Read pointer]
  WP --> M
  RP --> M
  M --> D[Registered read data]
  WP -->|Gray| WS[Two stages in read domain]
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
| Reset | Assert `arst_n` low for both domains. Reset asserts asynchronously. Each local reset releases through two stages on its own clock. The pointers invalidate prior data without clearing RAM. |

For a binary pointer `p`, Gray encoding is `p ^ (p >> 1)`. Equality of the next read pointer and synchronized write pointer means empty. Full corresponds to one complete lap, which inverts the top two Gray bits. At depth 16 the five-bit XOR mask is `11000`. A stale pointer can keep a flag asserted after space or data becomes available.

## Full regression

An independent ring buffer records accepted writes and compares each accepted read after the edge. Clock periods in nanoseconds are (4, 12), (12, 4) and (8, 10), with a one-nanosecond offset. Each case forces a fill, blocked writes, a drain, blocked reads, seeded concurrent traffic and a final drain. The bench checks overflow, underflow, data order and all 17 occupancy values. A read before the first accepted pop may show X.

```text
COVER 3 clock pairs | occupancy 0..16 | blocked pushes 514 | blocked pops 681
PASS 745 writes | 745 ordered reads | 3 complete drains
```

| Check | Recorded evidence |
|---|---|
| Verilog-2005 bench | [Icarus RTL and netlist](results/verilog.txt) |
| SystemVerilog bench | [Icarus RTL](results/rtl.log) · [Verilator RTL](results/verilator.log) · [Icarus netlist](results/netlist.log) |
| Synthesis | [Yosys cell breakdown](results/synthesis.txt) · [Tool versions](results/summary.txt) |
| Fault injection | [Three detected faults](results/faults.txt) · [Mutation script](scripts/faults.py) |

Each faulty copy must compile and trigger a testbench failure. The [CI workflow](.github/workflows/verify.yml) also compares fresh results with the committed Verilog and coverage reports.

<details>
<summary><strong>Install the tools and reproduce the evidence</strong></summary>

On Ubuntu 24.04 or Debian 13, run the following from the repository root.

```sh
sudo apt-get update
sudo apt-get install -y python3 make iverilog verilator g++ yosys gtkwave
make verilog             # standalone Verilog-2005 test
make sim                 # SystemVerilog bench and RTL trace
make verify              # both benches, lint, synthesis, replay, faults and links
gtkwave -6 -r results/gtkwave.rc build/trace.vcd results/gtkwave.gtkw
```

The [scripts](scripts/) keep generated files in `build/`. Compare `trace.vcd` and `netlist.vcd` using the bench signals. To refresh the annotated reference, install Playwright in a virtual environment, run `python -m playwright install chromium` and then `make capture`. GitHub Actions keeps logs and VCDs for one week.

</details>

## Design review

**Why invert two Gray bits to detect full?**

One lap changes only the top binary pointer bit. In reflected Gray code, that bit affects both the highest bit and the XOR immediately below it. This gives the five-bit mask `11000` at depth 16.

## Limits and next experiment

The tests cover both offset and coincident edges. It cannot model analog metastability or establish CDC signoff. A hardware flow must check reset recovery and removal, constrain Gray-bus delay and skew, and verify RAM inference. Next, prove no overflow and underflow under arbitrary clock interleavings. Generic synthesis does not measure timing, physical area or board behavior.

## RTL and netlist comparison

`make verify` [compares the traces](scripts/compare.py) of all 5 monitored outputs from the first reset edge at 1 ns. It checks settled values and transition times, including X and Z bits, and reports the first difference. See `build/comparison.txt` for the interval checked. This covers the simulated inputs with zero gate delays.

## References and license

Clifford E. Cummings, *Simulation and Synthesis Techniques for Asynchronous FIFO Design*, SNUG 2002 · [Yosys](https://yosyshq.readthedocs.io/projects/yosys/en/latest/) · [MIT](LICENSE) · [Engineering portfolio](https://github.com/CircuitSage25/ECE-Engineering-Portfolio)
