# 01 — System Overview

## What are MKIDs?

A **Microwave Kinetic Inductance Detector (MKID)** is a type of superconducting
photon detector used in astronomy and particle physics.  It works as follows:

1. A thin superconducting film (typically aluminum or niobium) is patterned into a
   microwave resonator — think of it as a very high-Q LC circuit resonating at a few
   GHz.
2. When a photon hits the film, it breaks Cooper pairs (the electron pairs responsible
   for superconductivity).  This changes the film's kinetic inductance.
3. A change in inductance shifts the resonant frequency of the LC circuit by a small
   but measurable amount (typically a few kHz to tens of kHz out of a few GHz).
4. By continuously probing the resonator with a microwave tone and measuring how the
   reflected phase and amplitude change, we can detect individual photon events.

The key advantage of MKIDs over other detector technologies is **frequency-domain
multiplexing**: many resonators can be placed on a single transmission line, each
tuned to a slightly different frequency.  A single readout chain can monitor hundreds
or thousands of pixels simultaneously, making large focal-plane arrays practical.

```
         Tone at f₀          Reflected signal (phase shifts when photon hits)
  DAC ──────────────► MKID ─────────────────────────────────────────► ADC
                       resonator
                       at f₀
```

## Why a custom readout system?

Commercial signal generators and spectrum analyzers can probe one resonator at a time,
but they are too slow and too expensive to scale to many pixels.  A custom FPGA-based
readout can:

- Generate **16 simultaneous tones** (one per resonator) with precise phase and
  frequency control
- **Demodulate all 16 channels in parallel** — every 8 µs the FPGA produces a fresh
  I+jQ measurement for every tone
- Stream the results to CPU memory via **DMA** without any CPU involvement in each
  transfer
- Fit the entire readout chain on a €300 RedPitaya board

This thesis implements a 16-channel readout at a sample rate of 125 MSPS covering
the IF band 0–62.5 MHz.  Combined with an external IQ mixer (MMIQ-0416LS), the
system can probe resonators in the 4–16 GHz microwave band.

---

## Hardware platform: RedPitaya STEMlab 125-14

The RedPitaya STEMlab 125-14 is a compact instrument board built around the
**Xilinx Zynq XC7Z010-1CLG400C** system-on-chip.

### Key specifications

| Parameter | Value |
|-----------|-------|
| FPGA fabric | Xilinx 7-series (Artix-7 equivalent), 28K logic cells |
| Processor | Dual-core ARM Cortex-A9 @ 667 MHz |
| ADC | 2 × 14-bit, 125 MSPS (Analog Devices LTC2145) |
| DAC | 2 × 14-bit, 125 MSPS (Analog Devices AD9767) |
| RAM | 512 MB DDR3 (shared between processor and FPGA) |
| Connectivity | Ethernet, USB, microSD |
| Input range | ±1 V full scale |
| Output range | ±1 V full scale |

### The Zynq SoC: PS and PL

The Zynq is not just an FPGA — it is a **System-on-Chip** that integrates two
distinct subsystems on the same die:

```
┌─────────────────────────────────────────────────────┐
│                   Zynq XC7Z010                      │
│                                                     │
│  ┌─────────────────────┐   ┌─────────────────────┐  │
│  │  PS (Processing     │   │  PL (Programmable   │  │
│  │  Subsystem)         │◄──►  Logic)              │  │
│  │                     │   │                     │  │
│  │  ARM Cortex-A9 ×2   │   │  FPGA fabric        │  │
│  │  Linux OS           │   │  Our custom logic   │  │
│  │  Python software    │   │  Tone gen, DDC, DMA │  │
│  └─────────────────────┘   └─────────────────────┘  │
│                   │                   │             │
│              DDR3 memory (512 MB)     │             │
│              ADC / DAC peripherals    │             │
└─────────────────────────────────────────────────────┘
```

- The **PS** (Processing Subsystem) contains the ARM processors, a DDR memory
  controller, Ethernet, USB, and various standard peripherals.  It runs Linux and
  all our Python code lives here.
- The **PL** (Programmable Logic) is the FPGA fabric.  We program it with our custom
  signal processing logic (tone generator, demodulator, DMA controller).
- The PS and PL communicate through a set of high-speed AXI buses (explained in
  [02-fpga-concepts.md](02-fpga-concepts.md)) and share the same DDR memory.

---

## High-level system architecture

```
                         RedPitaya STEMlab 125-14
  ┌────────────────────────────────────────────────────────────────┐
  │                                                                │
  │  PS (ARM Linux)                                                │
  │  ┌──────────────────────────────────────────────────────────┐  │
  │  │ Python software                                          │  │
  │  │  tone_control.py   ── sets TX frequencies & amplitudes  │  │
  │  │  demod_control.py  ── sets RX frequencies, reads I/Q    │  │
  │  │  dma_readout.py    ── streams I/Q via DMA               │  │
  │  │  s21.py            ── VNA-style S21 measurement         │  │
  │  └───────────────────────────┬──────────────────────────────┘  │
  │                              │ AXI-Lite (memory-mapped regs)   │
  │  PL (FPGA)                   │                                 │
  │  ┌───────────────────────────▼──────────────────────────────┐  │
  │  │                                                          │  │
  │  │   TX PATH                         RX PATH               │  │
  │  │                                                          │  │
  │  │  ┌───────────┐  14-bit   ┌──────┐     ┌──────┐  14-bit │  │
  │  │  │ tone_gen  │──────────►│ DAC  │     │ ADC  │─────────┤  │
  │  │  │ (16×DDS)  │           └──┬───┘     └──┬───┘         │  │
  │  │  └───────────┘              │             │             │  │
  │  │                           OUT1           IN1            │  │
  │  │                             │             │             │  │
  │  │                             └──── SMA ────┘            │  │
  │  │                              (loopback / DUT)           │  │
  │  │                                                         │  │
  │  │  ┌──────────┐  ┌──────────┐  ┌─────────┐  ┌─────────┐ │  │
  │  │  │demod_core│  │ AXI      │  │ AXI DMA │  │  DDR3   │ │  │
  │  │  │ 16×DDC   │─►│ Stream   │─►│  S2MM   │─►│ memory  │ │  │
  │  │  │ 16×accum │  │serializer│  │         │  │         │ │  │
  │  │  └──────────┘  └──────────┘  └─────────┘  └────┬────┘ │  │
  │  │                                                  │      │  │
  │  └──────────────────────────────────────────────────┘      │  │
  │                                                    │        │  │
  │  PS reads I/Q packets from DDR ◄───────────────────┘        │  │
  └────────────────────────────────────────────────────────────────┘
```

### Signal flow summary

**TX path**:
1. Python sets 16 NCO frequencies via AXI-Lite registers
2. Each DDS NCO generates a sine/cosine pair at the requested frequency
3. The 16 cosine outputs are summed into a single 14-bit signal
4. The DAC converts the digital signal to an analog voltage on OUT1

**RX path**:
1. The IQ mixer (MMIQ-0416LS) down-converts the RF signal to IF: IN1 carries the I component, IN2 carries the Q component
2. Both ADC channels digitize their respective IF signals at 125 MSPS (14-bit)
3. For each of 16 tones, the demodulator combines adc_i and adc_q with a local NCO and accumulates `acc_len` samples
3. Every `acc_len` samples (default: 1000 = 8 µs), the demodulator produces one I+jQ pair per channel
4. The AXI Stream serializer packs all 32 values (16 I + 16 Q) into a 128-byte packet
5. The AXI DMA engine writes the packet directly to DDR memory
6. Python reads the DDR buffer and processes the data

---

## Signal chain with the external IQ mixer

For probing real MKID resonators in the microwave band, the IF signal from the
RedPitaya (0–62.5 MHz) is mixed up to microwave frequencies using an external
IQ mixer (MMIQ-0416LS):

```
RedPitaya OUT1 (IF, 0–62 MHz) ──I port──► MMIQ-0416LS ──RF──► MKID array
                                  LO (4–16 GHz, external synthesizer)
RedPitaya IN1  (IF, 0–62 MHz) ◄─I port── MMIQ-0416LS ◄─RF── reflected signal
```

The mixer performs frequency translation:  `f_RF = f_LO ± f_IF`.  With the LO at
(say) 5 GHz and IF tones at 1, 2, ..., 16 MHz, the RF probes land at
5.001, 5.002, ..., 5.016 GHz — covering 16 MKID resonators spaced 1 MHz apart.
