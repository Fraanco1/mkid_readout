# MKID Readout System — Documentation

This folder contains the full technical documentation for the MKID readout firmware
and software developed for the RedPitaya STEMlab 125-14 (Zynq XC7Z010).

## Documents

| File | Contents |
|------|----------|
| [01-system-overview.md](01-system-overview.md) | What MKIDs are, why this system exists, hardware description |
| [02-fpga-concepts.md](02-fpga-concepts.md) | FPGA and Vivado concepts explained from scratch |
| [03-tx-signal-chain.md](03-tx-signal-chain.md) | Tone generation: DDS, DAC interface, tone_gen_axi |
| [04-rx-signal-chain.md](04-rx-signal-chain.md) | Reception: ADC, IQ demodulation, accumulator, AXI Stream |
| [05-axi-dma.md](05-axi-dma.md) | DMA streaming: why it is needed and how it works |
| [06-block-design.md](06-block-design.md) | Vivado block design: IP blocks, connections, address map |
| [07-software-guide.md](07-software-guide.md) | Python software: classes, CLI usage, workflows |
| [08-build-guide.md](08-build-guide.md) | Building the bitstream and programming the FPGA |
| [09-testing-guide.md](09-testing-guide.md) | Hardware setup and test procedures |

## Quick orientation

```
RedPitaya
│
├── PS (ARM Cortex-A9)  ←─── runs Linux, Python software
│    └── /dev/mem           controls FPGA peripherals via AXI
│
└── PL (Xilinx 7-series FPGA)
     ├── TX path:  DDS × 16  →  DAC  →  OUT1/OUT2
     └── RX path:  IN1/IN2  →  ADC  →  DDC × 16  →  DMA  →  DDR
```

The PS and PL share the same DDR memory.  The DMA engine writes
demodulated I/Q packets directly into that shared memory so the ARM
can read them at full stream rate without polling the FPGA registers.
