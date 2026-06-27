# 08 — Build Guide

This document describes how to build the bitstream from source and deploy it
to the RedPitaya.

---

## Prerequisites

### Host machine (for building)

- **Vivado 2020.1** (or compatible 2020.x version) installed at `/tools/Xilinx/Vivado/2020.1/`
- The Vivado license covers the XC7Z010 (included in the WebPACK free license)
- ~8 GB free disk space (for generated files)
- ~8 GB RAM recommended for implementation

### Project structure

```
mkid_readout/
├── mkid_readout.xpr              ← Vivado project file
├── mkid_readout.srcs/
│   └── sources_1/
│       └── new/                  ← All RTL source files
│           ├── demod_core.sv
│           ├── demod_axi.sv
│           ├── demod_axi_wrap.v
│           ├── tone_gen_axi.sv
│           ├── tone_gen_axi_wrap.v
│           ├── adc_intf.v
│           └── dac_oddr.v
├── scripts/
│   ├── create_bd.tcl             ← Block design generation script
│   ├── recreate_bd.tcl           ← Cleanup + recreate (run this to rebuild BD)
│   └── build_bitstream.tcl       ← Synthesis + implementation + bitstream
├── software/                     ← Python control software
└── docs/                         ← This documentation
```

---

## Building the bitstream

### Step 1: Open the project

```bash
cd /path/to/mkid_readout
vivado mkid_readout.xpr
```

Or in batch mode (no GUI):
```bash
vivado -mode batch -source scripts/recreate_bd.tcl mkid_readout.xpr
```

### Step 2: Recreate the block design

If the block design (`mkid_bd`) is missing, stale, or you have modified `create_bd.tcl`:

**In the Vivado Tcl console:**
```tcl
catch { close_bd_design [get_bd_designs] }
set bd_file [get_files -quiet "mkid_bd.bd"]
if {$bd_file ne ""} {
    remove_files -fileset sources_1 $bd_file
    file delete -force [file dirname $bd_file]
}
set gen_dir "[get_property DIRECTORY [current_project]]/mkid_readout.gen/sources_1/bd/mkid_bd"
if {[file exists $gen_dir]} { file delete -force $gen_dir }
foreach f [get_files -quiet "*mkid_bd_wrapper*"] { remove_files $f }
source [get_property DIRECTORY [current_project]]/scripts/create_bd.tcl
```

**Or in batch mode (project must be closed):**
```bash
vivado -mode batch -source scripts/recreate_bd.tcl mkid_readout.xpr
```

The script:
1. Deletes any existing `mkid_bd` files
2. Creates a fresh block design with all IP and connections
3. Generates the VHDL wrapper (`mkid_bd_wrapper.vhd`)
4. Sets `mkid_bd_wrapper` as the synthesis top

### Step 3: Run synthesis and implementation

**In the Vivado Tcl console:**
```tcl
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
```

**Or in batch mode:**
```bash
vivado -mode batch -source scripts/build_bitstream.tcl mkid_readout.xpr
```

Expected build time: ~10–15 minutes on a modern workstation.

### Step 4: Locate the bitstream

```
mkid_readout.runs/impl_1/mkid_bd_wrapper.bit
```

### Build summary (what the tools report on success)

```
write_bitstream completed successfully
149 Infos, 172 Warnings, 0 Critical Warnings and 0 Errors encountered.
```

The warnings are mostly cosmetic (PS7 port mapping, SmartConnect mode) and do not
affect functionality.

---

## Understanding the build steps

### Synthesis

Vivado reads the RTL source files and converts them to a **netlist** — a description
of logic gates, look-up tables (LUTs), flip-flops (FFs), and DSP blocks, and how
they connect.  No physical placement occurs yet.

In our design, the 16 DDS instances are each synthesized into Xilinx DSP48E1 slices
(dedicated multiply-accumulate hardware blocks).  The 16-channel accumulator uses
a mix of DSP48E1 and flip-flops.

### Implementation

Implementation performs two steps:

1. **Placement**: assigns each logic element to a specific physical location on the FPGA
2. **Routing**: connects the placed elements using the FPGA's programmable routing fabric

After routing, Vivado runs **Static Timing Analysis (STA)** to verify that all
timing constraints are met (all paths complete within one clock period = 8 ns at
125 MHz).

### Bitstream generation

Converts the placed-and-routed netlist into a binary configuration file that
programs the FPGA's internal SRAM cells.

---

## Deploying to the RedPitaya

### Connecting

The RedPitaya runs Linux and is accessible over the network.  Connect via SSH:

```bash
ssh root@<redpitaya-ip>    # default password: root
```

Find the IP address from your router's DHCP table or using:
```bash
nmap -sn 192.168.1.0/24 | grep -A1 "RedPitaya"
```

### Copying files

From your build machine:

```bash
# Copy bitstream
scp mkid_readout.runs/impl_1/mkid_bd_wrapper.bit root@<ip>:/root/

# Copy Python software
scp software/*.py root@<ip>:/root/
```

### Programming the FPGA

On the RedPitaya (via SSH):

```bash
# RedPitaya OS 2.00+
cat /root/mkid_bd_wrapper.bit > /dev/xdevcfg

# Verify it loaded (should not hang or error)
echo "FPGA programmed"
```

**Note**: The FPGA configuration is volatile.  Every power cycle or reboot clears
the FPGA and it must be reprogrammed.

For automatic programming on boot, add the above `cat` command to `/etc/rc.local`.

### Installing Python dependencies

The Python software requires `numpy`.  On RedPitaya OS:

```bash
apt-get install python3-numpy    # if not already installed
# or
pip3 install numpy
```

---

## Rebuilding after RTL changes

If you modify any RTL file (`*.sv`, `*.v`):

1. **For changes to sources only (no block design changes)**:
   - Re-run synthesis + implementation: `source scripts/build_bitstream.tcl`
   - The block design does not need to be recreated

2. **For changes to port lists of module references** (e.g., adding a new port to
   `demod_axi_wrap.v`):
   - Recreate the block design: `source scripts/recreate_bd.tcl`
   - Vivado needs to re-infer the module interfaces
   - Then re-run synthesis + implementation

3. **For changes to `create_bd.tcl` (connections, IP configuration)**:
   - Recreate the block design: `source scripts/recreate_bd.tcl`
   - Then re-run synthesis + implementation

---

## Common build errors and fixes

### "A design with the name mkid_bd already exists"

The block design file exists on disk but is not loaded in memory.

Fix:
```tcl
catch {open_bd_design [get_files -quiet "mkid_bd.bd"]}
catch {close_bd_design mkid_bd}
set bd_file [get_files -quiet "mkid_bd.bd"]
if {$bd_file ne ""} {
    remove_files -fileset sources_1 $bd_file
    file delete -force [file dirname $bd_file]
}
```

### "Module references are not supported in manual compile order mode"

The project is in manual compile order mode.

Fix (added to `create_bd.tcl` after `create_bd_design`):
```tcl
set_property source_mgmt_mode All [current_project]
update_compile_order -fileset sources_1
```

### "Run 'synth_1' needs to be reset before launching"

A previous synthesis run left the run in a non-clean state.

Fix:
```tcl
reset_run synth_1
launch_runs synth_1 -jobs 4
```

### "Timing constraints not met" after implementation

One or more logic paths are too slow for 125 MHz.

Investigation:
```tcl
open_run impl_1
report_timing_summary -file timing_summary.rpt
```

The report will show which paths fail and by how much.  Common causes:
- Long combinational paths (fix: add pipeline registers)
- Fan-out issues (fix: register signals that drive many loads)
- DSP48 path delays (usually Vivado handles these automatically)
