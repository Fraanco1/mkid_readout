# 06 — Vivado Block Design

This document describes the Vivado block design (`mkid_bd`) that connects all the
IP cores and custom RTL modules into a complete system.

---

## Overview

The block design is defined programmatically in `scripts/create_bd.tcl`.  This
approach (rather than saving the graphical BD file) makes the design reproducible
and version-control friendly — any change to connections or parameters is tracked
as a diff in the TCL script.

To regenerate the block design from scratch:

```tcl
# In Vivado Tcl console or batch mode:
source [get_property DIRECTORY [current_project]]/scripts/create_bd.tcl
```

---

## Block diagram

```
                    ┌────────────────────────────────────────────────────────┐
                    │                    mkid_bd                              │
                    │                                                         │
  DDR / ARM  ◄──►  │ ps7 (PS7)                                               │
                    │  │  FCLK_CLK0 (125 MHz) ──────────────────────────────►├─── to all blocks
                    │  │  FCLK_RESET0_N ──► rst_125M ──► peripheral_aresetn  │
                    │  │                                                       │
                    │  │  M_AXI_GP0 ──► axi_smc ──► M00 ──► tone_gen_axi_0  │
                    │  │                         └──► M01 ──► demod_axi_0    │
                    │  │                         └──► M02 ──► axi_dma_0      │
                    │  │                                                       │
                    │  │  S_AXI_ACP ◄── acp_smc ◄── axi_dma_0/M_AXI_S2MM   │
                    │  │                                                       │
                    │  │  (s2mm_introut not connected — poll DMASR.Idle)      │
                    │  │                                                       │
                    │  tone_gen_axi_0 ──► i_out, q_out ──► dac_oddr_0        │
                    │                                         │                │
                    │  adc_intf_0 ──► adc_i, adc_q           dac_dat_o       ├──► DAC pins
                    │      ▲              │                   dac_clk_o       │
                    │  ADC pins          ▼                   dac_wrt_o       │
                    │               demod_axi_0              dac_sel_o       │
                    │                    │  M_AXIS            dac_rst_o       │
                    │                    ▼                                     │
                    │               axi_dma_0/S_AXIS_S2MM                    │
                    │                    │  M_AXI_S2MM                        │
                    │                    ▼                                     │
                    │               acp_smc ──► ps7/S_AXI_ACP                │
                    │                                                         │
                    │  clk_dac: 250 MHz (0°) ──► dac_oddr_0/clk_250          │
                    │           250 MHz (−45°) ──► dac_oddr_0/clk_250p       │
                    └────────────────────────────────────────────────────────┘
```

---

## Block descriptions

### ps7 — Processing System 7

The PS7 block represents the Zynq ARM processors and all their built-in peripherals.
Key configuration:

| Parameter | Value | Reason |
|-----------|-------|--------|
| `PCW_FPGA0_PERIPHERAL_FREQMHZ` | 125 | Sets FCLK_CLK0 to 125 MHz |
| `PCW_USE_M_AXI_GP0` | 1 | Enable AXI master port (CPU → FPGA registers) |
| `PCW_USE_S_AXI_ACP` | 1 | Enable ACP slave port (DMA → DDR, cache-coherent path) |

The ACP port is used instead of HP0 because the 64-bit DMA M_AXI_S2MM caused an
`AWREADY` stall when width-converted through HP0.  ACP accepts 64-bit transactions
natively.  Fabric interrupts are not enabled — `s2mm_introut` is left unconnected
and software polls `DMASR.Idle` instead.

The PS7 also manages DDR initialization, Ethernet, USB, and all other PS peripherals
automatically — these are handled by the boot firmware.

### rst_125M — Processor System Reset

This IP generates a clean, synchronized reset signal for the PL logic.

The raw reset from the PS (`FCLK_RESET0_N`) may be assynchronous and glitchy.
The `proc_sys_reset` IP synchronizes it to `FCLK_CLK0` and generates:

- `peripheral_aresetn` — active-low reset, asserted for ≥16 clock cycles on startup
- This signal feeds all AXI peripherals and our custom modules

### axi_smc — AXI SmartConnect (CPU → peripherals)

The SmartConnect routes AXI-Lite transactions from the single PS7 master port
(`M_AXI_GP0`) to three slave peripherals:

| SmartConnect port | Connected to | Address |
|-------------------|--------------|---------|
| `M00_AXI` | `tone_gen_axi_0` | `0x43C00000` |
| `M01_AXI` | `demod_axi_0` | `0x43C10000` |
| `M02_AXI` | `axi_dma_0` | `0x43C20000` |

The SmartConnect decodes the address from each transaction and routes it to the
correct peripheral.  It also handles clock domain crossing (not needed here since
all blocks share the same 125 MHz clock) and protocol adaptation.

### clk_dac — Clock Wizard

Generates the 250 MHz clocks needed by the DAC interface from the 125 MHz system clock:

- `clk_out1`: 250 MHz, 0° phase — data clock for `dac_oddr`
- `clk_out2`: 250 MHz, −45° phase — clock output to the DAC chip (shifted to
  center the data eye at the DAC input, meeting setup/hold requirements)

The `clk_wiz` uses a Mixed-Mode Clock Manager (MMCM) inside the FPGA to generate
these clocks with sub-nanosecond phase accuracy.

### const_gnd — Constant 0

A small helper block that ties the `clk_wiz` reset input to logic 0 (the clock
wizard does not need to be reset in our application).

### tone_gen_axi_0 — TX tone generator (module reference)

Custom RTL module.  Described in detail in [03-tx-signal-chain.md](03-tx-signal-chain.md).

Connections:
- AXI-Lite slave from `axi_smc/M00_AXI`
- `s_axi_aclk` / `s_axi_aresetn` from PS7 / rst_125M
- `i_out[13:0]`, `q_out[13:0]` to `dac_oddr_0`

### adc_intf_0 — ADC interface (module reference)

Custom RTL module that captures ADC samples.

Connections:
- `fclk` from `ps7/FCLK_CLK0`
- `adc_clk_p`, `adc_clk_n`, `adc_dat_a[13:0]`, `adc_dat_b[13:0]` from board ports
- `adc_i[13:0]`, `adc_q[13:0]` to `demod_axi_0`
- `adc_clk_o[1:0]`, `adc_cdcs_o` to board ports

### dac_oddr_0 — DAC interface (module reference)

Custom RTL module that serializes the 14-bit I/Q outputs to the interleaved DAC.

Connections:
- `clk` (125 MHz) from `ps7/FCLK_CLK0`
- `clk_250`, `clk_250p` (250 MHz clocks) from `clk_dac`
- `rst_n` from `rst_125M/peripheral_aresetn`
- `i_in[13:0]`, `q_in[13:0]` from `tone_gen_axi_0`
- DAC output ports to board (`dac_dat_o`, `dac_clk_o`, `dac_wrt_o`, `dac_sel_o`, `dac_rst_o`)

### demod_axi_0 — RX demodulator (module reference)

Custom RTL module.  Described in detail in [04-rx-signal-chain.md](04-rx-signal-chain.md).

Connections:
- AXI-Lite slave from `axi_smc/M01_AXI`
- `s_axi_aclk` / `s_axi_aresetn` from PS7 / rst_125M
- `adc_i[13:0]`, `adc_q[13:0]` from `adc_intf_0`
- `M_AXIS` (AXI Stream master) to `axi_dma_0/S_AXIS_S2MM`

### axi_dma_0 — AXI DMA engine

Xilinx IP core.  Described in detail in [05-axi-dma.md](05-axi-dma.md).

Configuration:
| Parameter | Value | Reason |
|-----------|-------|--------|
| `c_include_mm2s` | 0 | Disable MM2S (we don't need to read from memory) |
| `c_include_s2mm` | 1 | Enable S2MM (stream → memory) |
| `c_include_sg` | 0 | Simple mode (no scatter-gather) |
| `c_s2mm_burst_size` | 16 | 16-beat AXI4 bursts to DDR |
| `c_m_axi_s2mm_data_width` | 64 | Match ACP's native 64-bit interface |
| `c_sg_length_width` | 23 | Max transfer = 8 MB (~65535 packets); default 14 bits = 127 packets max |

Connections:
- AXI-Lite slave from `axi_smc/M02_AXI` (control registers)
- `S_AXIS_S2MM` from `demod_axi_0/M_AXIS` (data input)
- `M_AXI_S2MM` to `acp_smc/S00_AXI` (DDR write path via ACP)
- `s2mm_introut` **not connected** (interrupt storm risk — poll `DMASR.Idle` instead)
- All clocks from `ps7/FCLK_CLK0`
- `axi_resetn` from `rst_125M/peripheral_aresetn`

### acp_smc — AXI SmartConnect (DMA → DDR)

A SmartConnect that connects the DMA to the PS7 ACP port.

Performs AXI4 → AXI3 protocol conversion transparently (ACP is AXI3).  The DMA
M_AXI_S2MM is 64-bit, matching the ACP native width, so no width conversion occurs.

---

## Address map

The PS7 address space (as seen by the CPU) is 4 GB.  FPGA peripherals live in the
"FPGA slave" region starting at `0x40000000`.

| Peripheral | Base address | Size | Description |
|------------|-------------|------|-------------|
| `tone_gen_axi_0` | `0x43C00000` | 256 B | TX NCO control registers |
| `demod_axi_0` | `0x43C10000` | 4 KB | RX DDC control + I/Q result registers |
| `axi_dma_0` | `0x43C20000` | 4 KB | DMA S2MM control registers |
| DDR (DMA target) | `0x00000000` | 512 MB | Shared PS/PL memory |

### Why these specific addresses?

The address `0x43C00000` is in the general-purpose AXI slave region of the Zynq
(which spans `0x40000000–0x7FFFFFFF`).  We chose addresses spaced 64 KB apart
(`0x10000` = 65536) to avoid any accidental overlap.

`tone_gen_axi` only needs 256 bytes (6 registers × 4 bytes each, rounded up to a
page boundary).  `demod_axi` needs 4 KB because its register map extends to offset
`0x0FC` (the last Q result register).

---

## Clock connections

All logic in the block design runs from `ps7/FCLK_CLK0` (125 MHz), except:

- `dac_oddr_0` also receives 250 MHz clocks from `clk_dac`
- `ps7/S_AXI_HP0_ACLK` is connected to `FCLK_CLK0` to synchronize HP0 to our clock

The AXI DMA has three clock inputs:
- `s_axi_lite_aclk` — AXI-Lite control register clock (125 MHz)
- `m_axi_s2mm_aclk` — AXI4 memory write clock (125 MHz)
- `s_axis_s2mm_aclk` — AXI Stream input clock (125 MHz, optional on some versions)

All three are connected to the same 125 MHz clock, meaning all paths are
synchronous with no clock domain crossings to worry about.

---

## Vivado-specific challenges encountered

### Module references and compile order

Vivado requires that source files be in "automatic compile order" mode before they
can be used as module references in a block design.  Early runs of `create_bd.tcl`
failed with:

```
CRITICAL WARNING: Module references are not supported in manual compile order mode
```

Fix: added to `create_bd.tcl` after `create_bd_design`:
```tcl
set_property source_mgmt_mode All [current_project]
update_compile_order -fileset sources_1
```

### AXI Stream interface inference

Vivado automatically infers AXI Stream interfaces from port names starting with
`m_axis_t*`.  Once inferred, the individual pins (`m_axis_tvalid`, etc.) are
absorbed into the bundle and cannot be accessed individually via `get_bd_pins`.

Fix: use `connect_bd_intf_net` to connect the entire interface bundle:
```tcl
connect_bd_intf_net \
    [get_bd_intf_pins demod_axi_0/m_axis] \
    [get_bd_intf_pins axi_dma_0/S_AXIS_S2MM]
```

### FREQ_HZ mismatch in validate_bd_design

Vivado's clock propagation assigns a default FREQ_HZ of 100 MHz to inferred AXI
Stream interfaces that have no associated clock.  This caused:
```
ERROR: Bus Interface property FREQ_HZ does not match between
       /axi_dma_0/S_AXIS_S2MM(125000000) and /demod_axi_0/m_axis(100000000)
```

Fix: added `X_INTERFACE_PARAMETER` attributes in `demod_axi_wrap.v` to associate
`m_axis` with `s_axi_aclk`:
```verilog
(* X_INTERFACE_PARAMETER =
   "XIL_INTERFACENAME s_axi_aclk, ASSOCIATED_BUSIF s_axi:m_axis, ASSOCIATED_RESET s_axi_aresetn" *)
input s_axi_aclk,
```

With this, Vivado's clock propagation correctly propagates 125 MHz from FCLK_CLK0
through `s_axi_aclk` to the `m_axis` interface.

### Address conflicts during assign_bd_address

Vivado auto-assigns addresses in an arbitrary order, which sometimes placed
`tone_gen_axi_0` at `0x43C10000` and `demod_axi_0` at `0x43C00000` — the reverse
of our intended assignment.  Directly overriding one address while the other
already occupies its target caused a conflict.

Fix: park both segments at temporary addresses before moving them to their final
positions:
```tcl
# Park temporarily to free the target addresses
set_property offset 0x43C30000 $seg_tone
set_property offset 0x43C40000 $seg_demod
# Now place at final addresses
set_property offset 0x43C00000 $seg_tone
set_property offset 0x43C10000 $seg_demod
```
