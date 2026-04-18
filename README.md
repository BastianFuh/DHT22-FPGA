# Zynq-DHT22

A custom AXI4-Lite IP core for reading temperature and humidity from a DHT22 sensor, integrated into a Zynq-7000 SoC design and accessed from a PYNQ overlay.

## Overview

The DHT22 (AM2302) is a single-wire digital sensor that transmits 40 bits of data — 16-bit humidity, 16-bit temperature, and an 8-bit checksum — using a proprietary pulse-width encoded protocol. This project implements a hardware IP core in SystemVerilog that handles the full protocol in real time and exposes the results through an AXI4-Lite slave interface, making them accessible to the Zynq ARM processor.

## Repository Structure

```
├── docs/                        # PYNQ deployment artefacts
│   ├── top_level.bit            # Compiled bitstream
│   ├── top_level.hwh            # Hardware handoff (memory map metadata)
│   ├── sample.py                # Standalone Python usage example
│   └── sample.ipynb             # Jupyter notebook usage example
└── src/
    ├── design/
    │   ├── dht22/               # DHT22 IP core (RTL sources)
    │   │   ├── dht22.sv             # Top-level IP module
    │   │   ├── dht22_controller.sv  # Protocol state machine
    │   │   ├── bit_detector.sv      # Pulse-width bit decoder
    │   │   ├── edge_detection.sv    # Two-stage synchroniser + edge detector
    │   │   ├── edge_count.sv        # Cycle counter with snapshot
    │   │   ├── axi_interconnect.sv  # AXI4-Lite slave register file
    │   │   ├── dht22_wrapper.v      # Verilog wrapper for block design
    │   │   └── top_level.v          # Vivado-generated Zynq top-level wrapper
    │   └── util/
    │       └── iobuffer.v           # Tristate I/O buffer for the DHT22 data pin
    └── testbenches/
        └── dht22/
            └── tb_dht22.sv          # Self-checking SystemVerilog testbench
```

## Hardware Architecture

### Protocol Handling

The IP core is clocked at **100 MHz** (10 ns per cycle). Timing constants below are expressed in clock cycles.

| Phase | Description | Duration |
|---|---|---|
| Init | MCU pulls bus LOW | > 1 000 000 cyc (10 ms) |
| Wait | MCU releases bus; sensor takes over | 2 000 – 4 000 cyc |
| Response LOW | Sensor pulls bus LOW | ~8 000 cyc (80 µs) |
| Response HIGH | Sensor pulls bus HIGH | ~8 000 cyc (80 µs) |
| Bit preamble | Sensor pulls LOW before each bit | ~5 000 cyc (50 µs) |
| Bit "0" HIGH | Short HIGH pulse | ~2 600 cyc (26 µs) |
| Bit "1" HIGH | Long HIGH pulse | ~7 000 cyc (70 µs) |

### Module Hierarchy

```
dht22_wrapper (Verilog, block-design boundary)
└── dht22 (SystemVerilog, top-level IP)
    ├── edge_detection   – two-stage synchroniser; produces pos/neg strobes
    ├── edge_count       – free-running counter that snapshots on each edge
    ├── bit_detector     – 40-bit shift register; classifies bits by pulse width
    ├── dht22_controller – FSM
    └── axi_interconnect – AXI4-Lite slave exposing the register map below
```

The DHT22 data pin is bidirectional. `iobuffer.v` provides a tristate IOBUF primitive that separates the inout pad into separate `i`, `o`, and `oe` signals for use inside the FPGA fabric.

### AXI4-Lite Register Map

Base offset: IP core base address as configured in the block design.

| Offset | Name        | Access | Width | Description |
|--------|-------------|--------|-------|-------------|
| 0x00   | HUMIDITY    | R      | 16    | Raw humidity value (divide by 10 for %RH) |
| 0x04   | TEMPERATURE | R      | 16    | Raw temperature value (divide by 10 for °C) |
| 0x08   | CHECKSUM    | R      | 8     | Protocol checksum byte |
| 0x0C   | CONTROL     | R/W    | 1     | Bit 0: enable — write 1 to start a measurement |

Upper bits of each register are zero-padded to 32 bits.

## Simulation

The testbench `tb_dht22.sv` drives the bidirectional DHT22 bus with a model that mimics a real sensor. It sends the following fixed payload:

| Field | Raw Value | Decoded |
|---|---|---|
| Humidity | `0x0257` | 59.9 %RH |
| Temperature | `0x0162` | 35.4 °C |
| Checksum | `0xBC` | `(0x02+0x57+0x01+0x62) & 0xFF` |

## Deployment

The `docs/` directory contains everything needed to run the design on a PYNQ-enabled Zynq board.

Copy the contents of `docs/` onto the board, then run `sample.py` or open `sample.ipynb` in JupyterLab. The [PYNQ](https://github.com/Xilinx/PYNQ) `Overlay` class loads the bitstream and the hardware handoff file automatically.

```python
from pynq import MMIO, Overlay

base = Overlay("./top_level.bit")

dht22 = MMIO(0x4000_0000, 0x0000_0FFF)

# Trigger a measurement
dht22.write(0x0C, 1)

import time; time.sleep(1)

hum  = dht22.read(0x00) / 10.0   # e.g. 59.9 %RH
temp = dht22.read(0x04) / 10.0   # e.g. 35.4 °C
```

## Tools

| Tool | Version |
|---|---|
| Vivado | 2024.2 |
| Target device | Zynq-7000 series |
| HDL | SystemVerilog / Verilog |
| Host framework | PYNQ |
