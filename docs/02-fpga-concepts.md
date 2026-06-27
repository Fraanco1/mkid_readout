# 02 — FPGA and Vivado Concepts

This document explains the key FPGA concepts used in this project for readers
who are more familiar with software than digital hardware design.

---

## What is an FPGA?

A **Field-Programmable Gate Array (FPGA)** is an integrated circuit that can be
reconfigured to implement arbitrary digital logic.  Unlike a CPU (which executes
instructions one-by-one on fixed hardware), an FPGA lets you define the hardware
itself.

**CPU vs FPGA — a key distinction:**

| | CPU | FPGA |
|--|-----|------|
| Execution model | Sequential: one instruction at a time | Parallel: all logic runs simultaneously |
| Flexibility | Fixed hardware, flexible software | Hardware itself is programmable |
| Speed for DSP | Limited by instruction fetch & decode | Can run many operations per clock cycle |
| Latency | µs to ms (OS overhead) | Deterministic, often nanoseconds |
| Typical use | General purpose computation | Real-time signal processing |

For our application, the FPGA is ideal because we need to process 125 million ADC
samples per second across 16 channels simultaneously.  No CPU can do that.

### How an FPGA is programmed

An FPGA contains millions of configurable logic elements (look-up tables, flip-flops,
DSP blocks, block RAM) connected by a programmable routing fabric.  Programming an
FPGA means configuring which elements do what and how they connect — this
configuration is stored in a **bitstream** file (`.bit`).

The process of going from a description of the desired logic to a bitstream involves:

```
RTL source code (.sv, .v, .vhd)
        │
        ▼
   Synthesis     ← Vivado converts RTL to a netlist of logic gates and FFs
        │
        ▼
  Implementation ← Places gates onto FPGA resources and routes wires between them
        │
        ▼
   Bitstream      ← Binary file that programs the FPGA configuration
        │
        ▼
   FPGA device    ← Loaded via JTAG or /dev/xdevcfg on the Zynq
```

### RTL: describing hardware as logic

Hardware is described using **RTL (Register Transfer Level)** languages.  The two
most common are **Verilog** (used in this project for wrappers) and
**SystemVerilog** (used for the main DSP modules).  VHDL is the third alternative.

RTL code looks superficially like software, but describes hardware structure:

```systemverilog
// A 4-bit counter that counts every clock cycle
always_ff @(posedge clk) begin   // "always at rising clock edge"
    count <= count + 1;          // this describes a register (flip-flop)
end
```

The `<=` (non-blocking assignment) means "update at the next clock edge", which
is how flip-flops work.  All `always_ff` blocks run in parallel — there is no
sequential order.

---

## The AXI bus standard

**AXI (Advanced eXtensible Interface)** is the standard protocol used in Xilinx
(and most modern ARM-based SoC) designs for communication between blocks.  It was
designed by ARM and is part of the AMBA specification.

There are three AXI variants used in this project:

### AXI4-Lite

Used for **register access** — reading and writing configuration registers.

- Simple request/response protocol (like reading/writing memory addresses)
- The CPU writes a value to a specific address → the peripheral receives it
- Used by Python to configure the tone generator and demodulator

```
CPU (PS)                           Peripheral (PL)
   │                                     │
   │── write addr 0x43C00004 ──────────► │
   │── write data 0x12345678 ──────────► │  (sets NCO frequency for tone 1)
   │◄── write response "OK" ────────────  │
```

### AXI4

Used for **bulk memory transfers** — moving large amounts of data to/from DDR.

- Supports burst transfers (multiple words in one transaction)
- Used by the AXI DMA to write I/Q packets to DDR memory

### AXI4-Stream

Used for **unidirectional streaming data**.

- No addresses — just a continuous flow of data words
- Includes `TVALID`/`TREADY` handshake (producer says "I have data", consumer says "I am ready")
- `TLAST` marks the end of a packet
- Used by the demodulator to send I/Q packets to the DMA engine

```
Demodulator                          AXI DMA
    │                                   │
    │── TVALID=1, TDATA=I[0] ─────────► │
    │◄── TREADY=1 ──────────────────── │  (accepted)
    │── TVALID=1, TDATA=I[1] ─────────► │
    │   ...                             │
    │── TVALID=1, TDATA=Q[15], TLAST=1 ► │  (end of packet)
```

---

## Vivado: the Xilinx design tool

**Vivado** is Xilinx's (now AMD's) integrated design environment for FPGA development.
It handles synthesis, implementation, simulation, and bitstream generation.

### Block Design (BD)

Rather than writing all connections manually in RTL, Vivado provides a **Block Design**
graphical editor where IP cores and RTL modules are represented as blocks that can be
connected with wires.

In this project, the block design (`mkid_bd`) contains:

```
┌─────────┐     ┌──────────┐     ┌──────────────┐
│   PS7   │────►│ axi_smc  │────►│ tone_gen_axi │
│  (ARM)  │     │(SmartCon-│     │  (TX NCOs)   │
│         │     │ nect)    │────►│ demod_axi    │
│         │     │          │     │  (RX DDC)    │
│         │     │          │────►│ axi_dma_0    │
│         │     └──────────┘     └──────────────┘
│         │                              │
│         │◄─── hp0_smc ◄─── AXI DMA ───┘
│  HP0    │     (to DDR)
└─────────┘
```

### IP Cores

An **IP core** (Intellectual Property core) is a pre-built, verified functional
block provided by Xilinx or third parties.  Using IP cores saves time compared to
designing everything from scratch.

IP cores used in this project:

| IP Core | Description |
|---------|-------------|
| `processing_system7` (PS7) | Represents the ARM processor and its connections |
| `proc_sys_reset` | Generates a clean reset signal synchronized to the clock |
| `smartconnect` | AXI interconnect — routes AXI transactions from one master to multiple slaves |
| `clk_wiz` | Clock manager — generates 250 MHz and 250 MHz@-45° from the 125 MHz system clock |
| `axi_dma` | AXI DMA engine — moves data from an AXI Stream into DDR memory |
| `dds_compiler` | Direct Digital Synthesis — generates sine/cosine at a programmable frequency |

### Module References

The custom RTL modules (written by us, not pre-built IP) are added to the block design
as **module references**.  Vivado reads the source file, automatically infers the
port types (clock, reset, AXI-Lite, AXI Stream, etc.) from naming conventions, and
presents them as connectable blocks.

Custom modules in this project:

| Module | File | Function |
|--------|------|----------|
| `tone_gen_axi_wrap` | `tone_gen_axi_wrap.v` | TX: 16-tone NCO superposition with AXI-Lite control |
| `demod_axi_wrap` | `demod_axi_wrap.v` | RX: 16-channel DDC with AXI-Lite registers + AXI Stream output |
| `demod_core` | `demod_core.sv` | The actual DSP: mixing, accumulation |
| `adc_intf` | `adc_intf.v` | ADC interface: captures samples from the two ADC channels |
| `dac_oddr` | `dac_oddr.v` | DAC interface: serializes samples at 250 MHz for the interleaved DAC |

---

## Clocks and timing

Everything in digital hardware runs synchronously to a **clock** — a periodic signal
that determines when flip-flops update.  Our system uses:

| Clock | Frequency | Used by |
|-------|-----------|---------|
| `FCLK_CLK0` | 125 MHz | ADC, demodulator, DMA, AXI buses |
| `clk_dac/clk_out1` | 250 MHz | DAC data serialization |
| `clk_dac/clk_out2` | 250 MHz @ −45° | DAC clock output (phase-shifted to meet setup/hold) |

At 125 MHz, one clock cycle = 8 ns.  The FPGA tools perform **timing analysis**
(called Static Timing Analysis, STA) to verify that all logic paths complete within
one clock period.  If a path is too slow, synthesis fails with a "timing violation".

### What happens if timing fails?

If there is a path through too many logic gates that takes longer than 8 ns, the
design will not work reliably at 125 MHz.  The fix is usually to add pipeline
registers — breaking the long path into two shorter stages, at the cost of one cycle
of additional latency.

In this project, the 16-channel accumulator originally had a 21-level carry chain
that violated timing by 0.2 ns.  The fix was to register the `acc_done` signal one
cycle early, splitting the critical path into two manageable segments.

---

## The Zynq PS–PL interface

The PS and PL communicate through several dedicated high-speed ports:

| Port | Direction | Used for |
|------|-----------|----------|
| `M_AXI_GP0` | PS→PL | CPU writes configuration registers (32-bit, 1 GB address space) |
| `S_AXI_HP0` | PL→PS | DMA writes I/Q data directly to DDR (high bandwidth) |
| `IRQ_F2P` | PL→PS | DMA signals "transfer complete" to the CPU via interrupt |

The `HP0` port ("High Performance" slave port) can sustain much higher bandwidth than
`GP0` because it connects directly to the DDR controller, bypassing the CPU cache.
This is why DMA uses HP0 while register access uses GP0.

---

## The bitstream and FPGA configuration

Loading our design onto the FPGA is done by writing the bitstream to a special device
file:

```bash
cat mkid_readout.runs/impl_1/mkid_bd_wrapper.bit > /dev/xdevcfg
```

This is specific to the Zynq running Linux — the PS configures the PL at runtime.
The configuration is volatile: power cycling the RedPitaya erases the FPGA and it
returns to its blank state.  The bitstream must be reloaded every time.
