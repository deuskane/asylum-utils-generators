<!-- README model: https://github.com/deuskane/asylum-project/blob/main/doc/readme-model.md -->
[![Version](https://img.shields.io/github/v/tag/deuskane/asylum-utils-generators?filter=asylum-utils-generators-*&label=version&color=blue)](https://github.com/deuskane/asylum-utils-generators/tags)
[![License](https://img.shields.io/github/license/deuskane/asylum-utils-generators)](LICENSE)

[![CI](https://github.com/deuskane/asylum-utils-generators/actions/workflows/ci.yml/badge.svg)](https://github.com/deuskane/asylum-utils-generators/actions/workflows/ci.yml)
[![lint](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdeuskane%2Fasylum-utils-generators%2Fbadges%2Flint.json)](https://github.com/deuskane/asylum-utils-generators/actions/workflows/ci.yml)
[![sim](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdeuskane%2Fasylum-utils-generators%2Fbadges%2Fsim.json)](https://github.com/deuskane/asylum-utils-generators/actions/workflows/ci.yml)
[![syn](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fdeuskane%2Fasylum-utils-generators%2Fbadges%2Fsyn.json)](https://github.com/deuskane/asylum-utils-generators/actions/workflows/ci.yml)

# Asylum generators

**The FuseSoC generators and scripts of the Asylum IPs: register banks from an hjson file, program ROMs from C, lint and synthesis of the RTL.**

Part of the [Asylum project](https://github.com/deuskane/asylum-project), a collection of small IP cores, written to be read and learned from.

## Table of Contents

1. [Overview](#overview)
2. [Features](#features)
3. [Block Diagram](#block-diagram)
4. [Getting Started](#getting-started)
5. [Hardware Interfaces](#hardware-interfaces)
6. [Configuration](#configuration)
7. [Resources](#resources)
8. [Theory of Operation](#theory-of-operation)
9. [Registers](#registers)
10. [Programmer's Guide](#programmers-guide)
11. [Design Verification](#design-verification)
12. [Dependencies and Related IPs](#dependencies-and-related-ips)
13. [License](#license)

## Overview

This repository has no IP. It has the tools that write or check the files of the other IPs. A FuseSoC
generator writes source files when FuseSoC prepares a target: the core that needs them only gives the
parameters. The most used one is regtool: it writes the register bank of an IP, its C header and its
documentation from one description.

| Tool | Core | Version | What it does | Reference |
|------|------|---------|--------------|-----------|
| `regtool` | `asylum:utils:generators` | 2.12.0 | Generator: register bank, C header and documentation from an hjson file | [doc/regtool.md](doc/regtool.md) |
| `pbcc_gen` | `asylum:utils:generators` | 2.12.0 | Generator: ROM from a C or assembler program (8-bit PicoBlaze) | [doc/pbcc_gen.md](doc/pbcc_gen.md) |
| `rvcc_gen` | `asylum:utils:generators` | 2.12.0 | Generator: ROM from a C or assembler program (RISC-V RV32I) | [doc/rvcc_gen.md](doc/rvcc_gen.md) |
| `ghdl_synth` | `asylum:utils:ghdl_synth` | 1.0.0 | Script of the `lint_ghdl_synth_*` targets: checks that the RTL can be synthesized | [doc/ghdl_synth.md](doc/ghdl_synth.md) |
| `yosys_synth` | `asylum:utils:yosys_synth` | 2.1.2 | Script of the `syn_*` targets: area and maximum frequency | [doc/yosys_synth.md](doc/yosys_synth.md) |
| `component.py` | none | - | Script run by hand: component declarations of a VHDL package | [doc/component.md](doc/component.md) |

> [!NOTE]
> To use an Asylum IP, you do not call these tools: FuseSoC finds them and runs them. You only need
> the Python modules of the [prerequisites](https://github.com/deuskane/asylum-project/blob/main/doc/using-an-ip.md#prerequisites).

## Features

- Register bank in VHDL, Verilog or SystemVerilog
- Five interfaces: SBI, PBI, APB3, AXI4-Lite, and a plain memory interface
- Three kinds of registers: flip-flops, storage in the IP, FIFO
- 10 software access models, for example read / write or write 1 to clear
- Wait states and a hardware priority, set per register
- ROM of a C or assembler program, with a package that gives its size
- Synthesis check of the RTL with GHDL, one target per configuration
- Area and maximum frequency on two technologies, with open tools

## Block Diagram

The generators, from the source files to the outputs:

![Generator flows: regtool, pbcc_gen, rvcc_gen](doc/generators-Overview.png)

The register bank that regtool writes:

![Generated register bank: bridge, address decode, one block per register](doc/generators-CSR.png)

## Getting Started

Add `asylum:utils:generators` to the `depend` list of your core (FuseSoC setup: [using an Asylum IP](https://github.com/deuskane/asylum-project/blob/main/doc/using-an-ip.md)), then describe the registers and call regtool. This example is an IP with two 8-bit registers.

1. Describe the registers in `hdl/csr/blink.hjson`:

```hjson
{
  name      : "blink",
  desc      : "LED blinker",
  width     : 8,
  interface : "sbi",
  registers : [
    {
      name     : "control",
      address  : "x0",
      desc     : "Control",
      swaccess : "rw",
      hwaccess : "ro",
      fields   : [
        { name: "enable", bits: "0"  , init: "b1", desc: "1: the LED blinks" }
        { name: "speed" , bits: "7:4", init: "d3", desc: "Speed of the LED" }
      ]
    }
    {
      name     : "status",
      address  : "x1",
      desc     : "Status",
      swaccess : "ro",
      hwaccess : "wo",
      fields   : [
        { name: "led", bits: "0", desc: "State of the LED" }
      ]
    }
  ]
}
```

2. Call regtool in the `.core` file:

```yaml
filesets:
  hdl:
    files        : [hdl/sbi_blink.vhd]
    file_type    : vhdlSource-2008
    logical_name : asylum
    depend       :
      - asylum:utils:generators
      - asylum:utils:pkg                 # sbi_pkg

generate:
  gen_csr:
    generator  : regtool
    parameters :
      file         : hdl/csr/blink.hjson
      name         : blink
      copy         : hdl/csr             # keep a copy of the outputs in the sources
      logical_name : asylum

targets:
  default:
    filesets : [hdl]
    generate : [gen_csr]
```

3. Use the bank in `hdl/sbi_blink.vhd`:

```vhdl
library asylum;
use     asylum.sbi_pkg.all;
use     asylum.blink_csr_pkg.all;        -- generated

  signal sw2hw : blink_sw2hw_t;          -- registers to the hardware
  signal hw2sw : blink_hw2sw_t;          -- hardware to the registers

  ins_csr : blink_registers              -- generated
    generic map
    ( MODULE_NAME => "BLINK0"
    )
    port map
    ( clk_i       => clk_i
     ,arst_b_i    => arst_b_i
     ,sbi_ini_i   => sbi_ini_i
     ,sbi_tgt_o   => sbi_tgt_o
     ,sw2hw_o     => sw2hw
     ,hw2sw_i     => hw2sw
    );

  enable                 <= sw2hw.control.enable(0);
  hw2sw.status.we        <= '1';
  hw2sw.status.led(0)    <= led;
```

FuseSoC runs the generator when it prepares the target. It writes `blink_csr_pkg.vhd`,
`blink_csr.vhd`, `blink_csr.h` and `blink_csr.md`. In an Asylum IP, `make default STEP=setup` runs only
this step.

## Hardware Interfaces

There is no top-level entity. The unit to instantiate is the bank that regtool writes, `<X>_registers`. With the interface `sbi`:

| Group | Name | Direction | Type | Description |
|-------|------|-----------|------|-------------|
| Clock, reset | `clk_i` | in | std_logic | Clock |
| | `arst_b_i` | in | std_logic | Asynchronous reset, active low |
| Bus | `sbi_ini_i` | in | sbi_ini_t | SBI request |
| | `sbi_tgt_o` | out | sbi_tgt_t | SBI response |
| Hardware | `sw2hw_o` | out | `<X>_sw2hw_t` | Values of the fields, and one strobe per software read or write |
| | `hw2sw_i` | in | `<X>_hw2sw_t` | Values and write enables from the hardware |

- `sw2hw_o` and `hw2sw_i` exist only when a register needs them.
- The other buses, the content of the two records, and the ports of the building blocks are in
  [ports of the bank](doc/regtool.md#ports-of-the-bank).
- The ports of a program ROM are in [pbcc_gen](doc/pbcc_gen.md#example) and
  [rvcc_gen](doc/rvcc_gen.md#example).

## Configuration

Each tool has its own parameters. The reference pages give their types and default values:

| Tool | Mandatory | Optional | Environment |
|------|-----------|----------|-------------|
| [`regtool`](doc/regtool.md#generator-parameters) | `file`, `name` | `copy`, `logical_name`, `interface`, `language` | - |
| [`pbcc_gen`](doc/pbcc_gen.md#parameters) | `file`, `type` | `entity`, `model`, `cflags`, `logical_name` | `PICOASM_HOME`, `PBCC_HOME` |
| [`rvcc_gen`](doc/rvcc_gen.md#parameters) | `file`, `type` | `entity`, `model`, `addr_width`, `stack_size`, `cflags`, `logical_name` | `RISCV_PREFIX`, `HEX2VHD_HOME` |
| [`ghdl_synth`](doc/ghdl_synth.md#variables) | - | `GHDL_SYNTH_OPTIONS`, ... | - |
| [`yosys_synth`](doc/yosys_synth.md#variables) | - | `SYN_CLOCK`, `SYN_CLOCK_INT`, `ASIC_*`, `ECP5_*` | `ASIC_LIBERTY` |

## Resources

These figures are for the blocks of a register bank, one by one.

**SkyWater sky130, version 2.12.0**

| Rule | Description | Objective | Area (µm²) | kGE | Fmax (MHz) |
|---|---|---|---|---|---|
| `syn_csr_reg_rw` | `csr_reg`, `WIDTH = 8`, `MODEL = "rw"` | speed<br>area | 452<br>390 | 0.12<br>0.10 | 1023.5<br>900.6 |
| `syn_csr_reg_rw_wait_state` | `csr_reg`, `WIDTH = 8`, `MODEL = "rw"`, `RD_WAIT_STATE = 2`, `WR_WAIT_STATE = 3` | speed<br>area | 706<br>628 | 0.19<br>0.17 | 905.8<br>693.4 |
| `syn_csr_ext` | `csr_ext`, `WIDTH = 8` | speed<br>area | 0<br>0 | 0.00<br>0.00 | -<br>- |
| `syn_csr_fifo_blocking` | `csr_fifo`, `WIDTH = 8`, `DEPTH_SW2HW = 4`, `DEPTH_HW2SW = 4`, `BLOCKING_READ = true` | speed<br>area | 3128<br>2970 | 0.83<br>0.79 | 628.2<br>441.6 |
| `syn_csr_fifo_nonblocking` | `csr_fifo`, `WIDTH = 8`, `DEPTH_SW2HW = 2`, `DEPTH_HW2SW = 8`, `BLOCKING_WRITE = false` | speed<br>area | 3886<br>3486 | 1.03<br>0.93 | 563.9<br>410.7 |
| `syn_sbi2mem` | `sbi2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 8` | speed<br>area | -<br>4 | -<br>0.00 | -<br>- |
| `syn_pbi2mem` | `pbi2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 8` | speed<br>area | -<br>0 | -<br>0.00 | -<br>- |
| `syn_apb2mem` | `apb2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 32` | speed<br>area | -<br>23 | -<br>0.01 | -<br>- |
| `syn_axi4lite2mem` | `axi4lite2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 32` | speed<br>area | 3181<br>3077 | 0.85<br>0.82 | 619.1<br>423.4 |

**Lattice ECP5, version 2.12.0**

| Rule | Description | Objective | LUT4 | FF | CCU2C | LUTRAM | MUX | BRAM | DSP | Fmax (MHz) |
|---|---|---|---|---|---|---|---|---|---|---|
| `syn_csr_reg_rw` | `csr_reg`, `WIDTH = 8`, `MODEL = "rw"` | speed<br>area | 19<br>19 | 10<br>10 | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | 456.4<br>456.4 |
| `syn_csr_reg_rw_wait_state` | `csr_reg`, `WIDTH = 8`, `MODEL = "rw"`, `RD_WAIT_STATE = 2`, `WR_WAIT_STATE = 3` | speed<br>area | 31<br>31 | 15<br>15 | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | 426.3<br>345.4 |
| `syn_csr_ext` | `csr_ext`, `WIDTH = 8` | speed<br>area | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | 0<br>0 | -<br>- |
| `syn_csr_fifo_blocking` | `csr_fifo`, `WIDTH = 8`, `DEPTH_SW2HW = 4`, `DEPTH_HW2SW = 4`, `BLOCKING_READ = true` | speed<br>area | 80<br>36 | 12<br>12 | 0<br>0 | 4<br>4 | 46<br>0 | 0<br>0 | 0<br>0 | 284.3<br>240.3 |
| `syn_csr_fifo_nonblocking` | `csr_fifo`, `WIDTH = 8`, `DEPTH_SW2HW = 2`, `DEPTH_HW2SW = 8`, `BLOCKING_WRITE = false` | speed<br>area | 39<br>36 | 12<br>12 | 0<br>0 | 4<br>4 | 3<br>0 | 0<br>0 | 0<br>0 | 240.4<br>219.1 |
| `syn_sbi2mem` | `sbi2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 8` | speed<br>area | -<br>1 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>- |
| `syn_pbi2mem` | `pbi2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 8` | speed<br>area | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>- |
| `syn_apb2mem` | `apb2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 32` | speed<br>area | -<br>4 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>0 | -<br>- |
| `syn_axi4lite2mem` | `axi4lite2mem`, `ADDR_WIDTH = 8`, `DATA_WIDTH = 32` | speed<br>area | 110<br>101 | 76<br>76 | 0<br>0 | 0<br>0 | 10<br>0 | 0<br>0 | 0<br>0 | 207.3<br>199.4 |

[How the figures are measured](https://github.com/deuskane/asylum-project/blob/main/doc/resources.md). A bank costs one block per register, its bridge, the address decode and the read multiplexer. The flip-flops of `csr_reg` are its `WIDTH` bits, 2 strobes, and 1 per wait state.

## Theory of Operation

| File | Unit | Role |
|------|------|------|
| [generators/](generators/) | `regtool`, `pbcc_gen`, `rvcc_gen` | FuseSoC generators |
| [tools/regtool/regtool.py](tools/regtool/regtool.py) | regtool | Command-line tool that the generator calls |
| [csr_pkg.vhd](tools/regtool/hdl/csr_pkg.vhd) | `csr_pkg` | Components of the building blocks |
| [csr_reg.vhd](tools/regtool/hdl/csr_reg.vhd), [.v](tools/regtool/hdl/csr_reg.v) | `csr_reg` | Register in flip-flops, with its software access model |
| [csr_ext.vhd](tools/regtool/hdl/csr_ext.vhd), [.v](tools/regtool/hdl/csr_ext.v) | `csr_ext` | Register whose storage is in the IP: only wires |
| [csr_fifo.vhd](tools/regtool/hdl/csr_fifo.vhd), [.v](tools/regtool/hdl/csr_fifo.v) | `csr_fifo` | One FIFO per direction, or a direct connection |
| [csr_fifo_sync.v](tools/regtool/hdl/csr_fifo_sync.v) | `csr_fifo_sync` | FIFO of `csr_fifo` in Verilog |
| [sbi2mem.vhd](tools/regtool/hdl/sbi2mem.vhd), [pbi2mem.vhd](tools/regtool/hdl/pbi2mem.vhd) | `sbi2mem`, `pbi2mem` | Bridges from SBI and PBI to the memory interface |
| [apb2mem.vhd](tools/regtool/hdl/apb2mem.vhd), [.v](tools/regtool/hdl/apb2mem.v) | `apb2mem` | Bridge from APB3 |
| [axi4lite2mem.vhd](tools/regtool/hdl/axi4lite2mem.vhd), [.v](tools/regtool/hdl/axi4lite2mem.v) | `axi4lite2mem` | Bridge from AXI4-Lite |

### How a generator runs

1. FuseSoC prepares a target that has the entry in its `generate:` list, and starts the generator in
   a work directory of its cache.
2. The generator writes a `Makefile` from a template and runs `make`. An output is written again only
   when one of its sources changed.
3. The generator adds the outputs to the files of the target. regtool also adds the building blocks
   and the bridge.

### Inside a register bank

The bridge translates the bus into a memory interface: address, data, read, write, busy. The address
decode selects one building block. The read data of all the blocks go to one multiplexer, which
returns 0 when no register has this address. A bus access lasts as long as the block is busy: a FIFO
that waits, or a register with [wait states](doc/regtool.md#wait-states).

## Registers

No register of its own. Example of a bank: [example1.hjson](tools/regtool/examples/example1.hjson), its [documentation](tools/regtool/examples/example1_csr.md) and its [C header](tools/regtool/examples/example1_csr.h).

## Programmer's Guide

No software of its own. [Registers of an Asylum IP](https://github.com/deuskane/asylum-project/blob/main/doc/using-an-ip.md#registers) explains how software uses a bank. The names in the C header, with an example, are in [Use the C header](doc/regtool.md#use-the-c-header).

## Design Verification

The testbenches [tools/regtool/sim/tb_regtool_&lt;interface&gt;.vhd](tools/regtool/sim/) test the bank generated from [tbcsr.hjson](tools/regtool/sim/tbcsr.hjson), one per interface. The target `sim_regtool_sbi_<scenario>` runs one scenario on SBI. The targets `sim_regtool_<interface>` run all of them on another interface.

| Scenario | Checks |
|----------|--------|
| `reset` | Reset values, on the bus and on the hardware side |
| `write_read` | Software write and read back, write strobe, a write-only register reads 0 |
| `hw_write` | Registers written by the hardware, read-only register, write 1 to clear |
| `ext` | External register: data and strobe to and from the hardware |
| `fifo_read` | Blocking read of an empty FIFO, order of the words, flags |
| `fifo_write` | Blocking write to a full FIFO, order of the words |
| `unmapped` | An unmapped address reads 0, a write has no effect |
| `wait_duration` | Duration of the accesses with wait states, consecutive accesses |
| `wait_write` | Write wait states: one write, one strobe before the end of the access |
| `wait_read` | Read wait states: data of the last cycle, one strobe |
| `wait_read_clear` | Read wait states with a register cleared by the read |
| `wait_none` | Wait states at 0: same timing as a register without them |
| `priority` | Software and hardware writes before, in, and after the same cycle, with both priorities |

- `sim_regtool_example1` generates and elaborates the bank of an example.
- The Verilog and SystemVerilog outputs and the Python code have their own tests:
  [tests of regtool](tools/regtool/sim/README.md).

Not simulated: the access models `rw1s`, `rw0s`, `rsw1c`, `rsw0c`, and `rw0c` with the software priority (synthesis checks only); the non-blocking accesses and the depth 0 of a FIFO; `enable`, `expr`, `alias_write` and shared addresses; `pbcc_gen` and `rvcc_gen` (used by the targets of PicoSoC). How to run the targets or a list of scenarios, and the CI: [verification flow](https://github.com/deuskane/asylum-project/blob/main/doc/verification.md).

## Dependencies and Related IPs

| Core | Repository | Purpose |
|------|------------|---------|
| `asylum:component:fifo` | [asylum-component-fifo](https://github.com/deuskane/asylum-component-fifo) | `fifo_sync`, used by `csr_fifo` |
| `asylum:utils:pkg` (>= 1.10.0) | [asylum-utils-pkg](https://github.com/deuskane/asylum-utils-pkg) | `sbi_pkg` and `pbi_pkg`, testbenches, lint and syn only. A core with an `sbi` or `pbi` bank depends on it |
| `asylum:verification:uvvm` (>= 1.0.0) | [asylum-verification-uvvm](https://github.com/deuskane/asylum-verification-uvvm) | APB BFM, testbench only |
| `bitvis:verification:uvvm` | [UVVM](https://github.com/UVVM/UVVM) | Verification library, SBI and AXI4-Lite BFMs |

`asylum:utils:ghdl_synth` and `asylum:utils:yosys_synth` have no dependency. Used by the Asylum IPs; `pbcc_gen` and `rvcc_gen` by [PicoSoC](https://github.com/deuskane/asylum-soc-picosoc). All the IPs: [asylum-project](https://github.com/deuskane/asylum-project).

## License

Apache License 2.0, see [LICENSE](LICENSE).

The third-party files keep their own license:

| Path | Content | License |
|------|---------|---------|
| [tools/sdcc-3.1.0/](tools/sdcc-3.1.0/) | SDCC C compiler | GPL-2.0, see its [COPYING](tools/sdcc-3.1.0/COPYING) |
| `tools/pbccv2-src-*/` | Port of SDCC used by `pbcc_gen` | GPL-2.0, see `sdcc3/COPYING` |
| [tools/picoasm/](tools/picoasm/) | Assembler, from kpicosim | No license file in the directory |
| [tools/picoasm/ROM/xilinx/](tools/picoasm/ROM/xilinx/), [generators/gen_rom/ROM/xilinx/](generators/gen_rom/ROM/xilinx/) | KCPSM3 ROM templates | The FPGA vendor's, see the header of each file |
| [doc/pbccv2_user_manual.pdf](doc/pbccv2_user_manual.pdf) | Manual of the C compiler | Its authors |
