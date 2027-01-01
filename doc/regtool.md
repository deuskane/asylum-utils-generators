# regtool: register banks

regtool reads the description of the registers of an IP (an hjson file) and writes its register
bank, its C header and its documentation. This page is the full reference. For a first example, see
[Getting Started](../README.md#getting-started).

In this page, `<X>` is the name of the bank, for example `timer`.

## Table of Contents

1. [Generator parameters](#generator-parameters)
2. [Command line](#command-line)
3. [hjson format](#hjson-format)
4. [Software access models](#software-access-models)
5. [Outputs](#outputs)
6. [Ports of the bank](#ports-of-the-bank)
7. [Access timing](#access-timing)
8. [Building blocks](#building-blocks)
9. [Bus bridges](#bus-bridges)
10. [Use the C header](#use-the-c-header)
11. [Source files](#source-files)

## Generator parameters

`parameters:` of a `generate:` entry whose `generator` is `regtool`:

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `file` | string | mandatory | hjson file, relative to the calling core |
| `name` | string | mandatory | Prefix of the output files: `<name>_csr.vhd`, ... Use the `name` of the hjson file |
| `copy` | string | none | Directory of the calling core where the outputs are copied, for example `hdl/csr`. It must exist |
| `logical_name` | string | `work` | VHDL library of the bank and of the building blocks |
| `interface` | string | the one of the hjson file | Replaces the [interface](#top-level-keys) of the hjson file |
| `language` | string | `vhdl` | `vhdl`, `verilog` (Verilog 2005) or `systemverilog` |

- The file names come from the parameter `name`. The names inside the files (package, entity,
  constants) come from the `name` of the hjson file. Keep both equal.
- The interfaces `sbi` and `pbi` are VHDL records: they exist only with `language: vhdl`.

> [!IMPORTANT]
> With the interface `sbi` or `pbi`, set `logical_name: asylum`. The bank looks for `sbi_pkg` or
> `pbi_pkg` in the library `logical_name`, and `asylum:utils:pkg` compiles them into `asylum`.

## Command line

regtool also runs without FuseSoC. It needs Python 3 and the modules of
[requirements.txt](../tools/regtool/requirements.txt).

```bash
python3 tools/regtool/regtool.py tools/regtool/examples/example1.hjson --logical_name asylum \
        --vhdl_package example1_csr_pkg.vhd --vhdl_module example1_csr.vhd \
        --c_header example1_csr.h --doc_markdown example1_csr.md
```

| Option | Default | Description |
|--------|---------|-------------|
| `--vhdl_package`, `--vhdl_module` | `<X>_csr_pkg.vhd`, `<X>_csr.vhd` | VHDL outputs, always written |
| `--c_header`, `--doc_markdown` | `<X>_csr.h`, `<X>_csr.md` | C header and documentation, always written |
| `--verilog_header`, `--verilog_module` | none | Verilog outputs, written only if set |
| `--sv_package`, `--sv_module` | none | SystemVerilog outputs, written only if set |
| `--logical_name` | `work` | VHDL library |
| `--interface` | the one of the hjson file | Replaces the interface |

The command also writes `<X>_dump1.hjson`, `<X>_dump2.hjson` and `<X>_dump3.hjson` in the current
directory: the description as read, with the default values, and after the checks.

## hjson format

The schema is [regtool_schema.hjson](../tools/regtool/regtool_schema.hjson). An unknown key is an
error. Complete examples: [examples/](../tools/regtool/examples/) and
[tbcsr.hjson](../tools/regtool/sim/tbcsr.hjson), which uses most of the keys.

Addresses, reset values and enum values are strings: `"x1F"` (hexadecimal), `"b101"` (binary),
`"o17"` (octal), `"d10"` or `"10"` (decimal).

### Top-level keys

| Key | Default | Description |
|-----|---------|-------------|
| `name` | mandatory | Name of the bank, `<X>` |
| `desc` | empty | Description |
| `width` | `32` | Data width in bits: a power of 2, at least 8 |
| `interface` | `mem` | `sbi`, `pbi`, `apb` (APB3), `axi4lite`, or `mem`: the plain memory interface. `reg` is another name of `mem` |
| `parameters` | none | List of generics of the bank: `name`, `type` (VHDL type), `desc` |
| `registers` | mandatory | List of registers |

### Register keys

| Key | Default | Description |
|-----|---------|-------------|
| `name` | mandatory | Name of the register |
| `fields` | mandatory | List of fields |
| `desc` | empty | Description |
| `address` | previous address + `width`/8 | Byte address, a multiple of `width`/8. The first register is at 0 |
| `swaccess` | `rw` | What software can do: see [Software access models](#software-access-models) |
| `hwaccess` | `rw` | What the hardware can do: `ro` (read), `wo` (write), `rw`, `none` |
| `hwtype` | `reg` | `reg`: flip-flops in the bank. `ext`: the storage is in the IP. `fifo`: FIFO |
| `params` | none | `fifo` only: generics of [`csr_fifo`](#csr_fifo) |
| `rd_wait_state`, `wr_wait_state` | `0` | `reg` only: [wait states](#wait-states) of a software read or write |
| `priority` | `sw` | `reg` only: who wins when software and hardware write in the same cycle, see [Priority](#priority) |
| `enable` | `True` | `True`, `False`, or the name of a `boolean` parameter. A disabled register reads 0, and the hardware sees its reset value |
| `alias_write` | none | Name of another register. The address of this register becomes a second write address of the other one, and software no longer writes this register |

- The values of `params` and of the wait states are integers or expressions, for example the name of
  a parameter.
- Two registers can share an address when software reads at most one of them and writes at most one
  of them: for example a `wo` command and a `ro` status.
- In VHDL, a bank whose only address is 0 does not work: its register is never selected. Give the
  register another address, for example `"x1"` with `width: 8`.

### Field keys

| Key | Default | Description |
|-----|---------|-------------|
| `name` | mandatory | Name of the field |
| `bits` | mandatory | `"n"` or `"msb:lsb"`. The fields of a register do not overlap |
| `desc` | empty | Description |
| `init` | `"0"` | Reset value |
| `expr` | empty | VHDL expression used as reset value instead of `init`, for example a generic |
| `enum` | none | List of named values: `name`, `value`, `desc` |

## Software access models

`swaccess` is also the generic `MODEL` of `csr_reg`. With `ext` and `fifo`, it only gives the right
to read and to write. In this table, the hardware does not write in the same cycle:

| `swaccess` | Software write | Software read |
|------------|----------------|---------------|
| `rw` | Replaces the value | No effect |
| `ro` | Ignored | No effect |
| `wo` | Replaces the value | Returns 0 |
| `rw1c` | Clears the bits written at 1 | No effect |
| `rw0c` | Clears the bits written at 0 | No effect |
| `rw1s` | Sets the bits written at 1 | No effect |
| `rw0s` | Sets the bits written at 0 | No effect |
| `rsw1c` | Clears the bits written at 1 | Sets every bit |
| `rsw0c` | Clears the bits written at 0 | Sets every bit |
| `rcw1s` | Sets the bits written at 1 | Clears every bit |

A read returns the value before its own effect.

### Priority

When software and hardware write the same register in the same cycle:

| `swaccess` | `priority: sw` (default) | `priority: hw` |
|------------|--------------------------|----------------|
| `rw` | The software value | The hardware value |
| `wo` | The software value | Not allowed |
| `rw1c`, `rw0c` | The hardware value, then the software clear: the event of the cycle is lost | The clear, then the bits set by the hardware: no event is lost |
| `rw1s`, `rw0s` | The hardware value, then the software set | Not allowed |
| `rsw1c`, `rsw0c`, `rcw1s` | The hardware value, then the effect of the read, then the software write. The change of a bit by the hardware during a read is kept: for example a bit set during a read of `rcw1s` | Not allowed |

`priority: hw` needs `hwaccess` `rw` or `wo`. It changes the meaning of the hardware data of `rw1c`
and `rw0c`: it is a mask of the bits to set, not a new value. Use it for an interrupt status
register, with `we = '1'` and the events as data.

> [!WARNING]
> With `priority: hw`, do not write `event or value` from the hardware: every bit would stay set.
> With both priorities, software must clear only the bits that it has read at 1: if it clears another
> bit, it can lose an event.

## Outputs

| File | `language` | Content |
|------|------------|---------|
| `<X>_csr_pkg.vhd` | `vhdl` | Package: address and data widths, address of each register, enum values, records `<X>_sw2hw_t` and `<X>_hw2sw_t`, component |
| `<X>_csr.vhd` | `vhdl` | Entity `<X>_registers` |
| `<X>_csr_pkg.vh`, `<X>_csr.v` | `verilog` | The constants as `` `define ``, the module `<X>_registers` |
| `<X>_csr_pkg.sv`, `<X>_csr.sv` | `systemverilog` | The package, the module `<X>_registers` |
| `<X>_csr.h` | all | C header, see [Use the C header](#use-the-c-header) |
| `<X>_csr.md` | all | Address table, then each register and field |

- The generator adds the HDL files, the [building blocks](#building-blocks) and the bridge of the
  interface to the calling core. The C header is copied to the work directory of the target.
- The constants are in upper case: `<X>_<REG>` is an address, `<X>_<REG>_<FIELD>_<ENUM>` an enum
  value, and the same name with `_RAW` the value shifted to the position of the field.
- An output is written again when the hjson file or a source of regtool is newer.
- The committed copies of [examples/](../tools/regtool/examples/) show the VHDL, C and Markdown
  outputs.

## Ports of the bank

The clock, the reset, the SBI bus and the two records are in
[Hardware Interfaces](../README.md#hardware-interfaces).

### Generics

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `MODULE_NAME` | string | `""` | `sbi` only: name returned in `sbi_tgt_o.info`. If empty, the `name` of the hjson file |
| One per entry of `parameters` | its `type` | none (0 in Verilog and SystemVerilog) | Used by `enable`, `params`, `expr` and the wait states |

### Other buses

`<AW>` is the constant `<X>_ADDR_WIDTH`: the number of bits of the highest address (at least 1 in
Verilog and SystemVerilog). `<DW>` is `width`.

| Interface | Name | Direction | Width | Description |
|-----------|------|-----------|-------|-------------|
| `pbi` | `pbi_ini_i`, `pbi_tgt_o` | in, out | records | `pbi_ini_t`, `pbi_tgt_t` |
| `apb` | `s_apb_psel_i`, `s_apb_penable_i`, `s_apb_pwrite_i` | in | 1 | APB3 control |
| | `s_apb_paddr_i`, `s_apb_pwdata_i` | in | `<AW>`, `<DW>` | Address, write data |
| | `s_apb_prdata_o`, `s_apb_pready_o`, `s_apb_pslverr_o` | out | `<DW>`, 1, 1 | Response |
| `axi4lite` | `s_axi_awvalid_i`, `s_axi_awready_o`, `s_axi_awaddr_i` | in, out, in | 1, 1, `<AW>` | Write address |
| | `s_axi_wvalid_i`, `s_axi_wready_o`, `s_axi_wdata_i`, `s_axi_wstrb_i` | in, out, in, in | 1, 1, `<DW>`, `<DW>`/8 | Write data. `wstrb` is not used |
| | `s_axi_bvalid_o`, `s_axi_bready_i`, `s_axi_bresp_o` | out, in, out | 1, 1, 2 | Write response |
| | `s_axi_arvalid_i`, `s_axi_arready_o`, `s_axi_araddr_i` | in, out, in | 1, 1, `<AW>` | Read address |
| | `s_axi_rvalid_o`, `s_axi_rready_i`, `s_axi_rdata_o`, `s_axi_rresp_o` | out, in, out, out | 1, 1, `<DW>`, 2 | Read data |
| `mem` | `cs_i`, `re_i`, `we_i` | in | 1 | Chip select, read, write |
| | `addr_i`, `wdata_i` | in | `<AW>`, `<DW>` | Byte address, write data |
| | `rdata_o` | out | `<DW>` | Read data, combinational |
| | `busy_o` | out | 1 | 1: hold the access, it is not finished. Means nothing out of an access |

There is no `awprot` nor `arprot`.

### Records sw2hw and hw2sw

`sw2hw_o.<reg>.<item>` goes to the hardware, `hw2sw_i.<reg>.<item>` comes from it. An item exists
only when the access rights need it. A field is always a vector, even on one bit:
`std_logic_vector(0 downto 0)`.

| `hwtype` | Item | Meaning | Exists when |
|----------|------|---------|-------------|
| `reg`, `ext` | `sw2hw.<reg>.re` | Software read strobe | Software can read |
| | `sw2hw.<reg>.we` | Software write strobe | Software can write |
| | `sw2hw.<reg>.<field>` | `reg`: value of the register. `ext`: data written by software | `hwaccess` `rw`, `ro` |
| | `hw2sw.<reg>.we` | `reg`: hardware write enable. `ext`: not used | `hwaccess` `rw`, `wo` |
| | `hw2sw.<reg>.<field>` | `reg`: data written by the hardware. `ext`: data read by software | `hwaccess` `rw`, `wo` |
| `fifo` | `hw2sw.<reg>.valid`, `.<field>` | The hardware pushes a word for software | `hwaccess` `rw`, `wo` |
| | `sw2hw.<reg>.ready` | The word is accepted | Software can read |
| | `sw2hw.<reg>.valid`, `.<field>` | A word from software is available | Software can write (`valid`), `hwaccess` `rw`, `ro` (`<field>`) |
| | `hw2sw.<reg>.ready` | The hardware takes the word | `hwaccess` `rw`, `ro` |
| | `sw2hw.<reg>.hw2sw_empty`, `.hw2sw_full` | Flags of the FIFO to software | `hwaccess` `rw`, `wo` |
| | `sw2hw.<reg>.sw2hw_empty`, `.sw2hw_full` | Flags of the FIFO to the hardware | `hwaccess` `rw`, `ro` |

In Verilog, the records are flattened: `sw2hw_<reg>_<item>_o` and `hw2sw_<reg>_<item>_i`. In
SystemVerilog, they are packed structs.

## Access timing

- Without wait state, an access to a `reg` or `ext` register lasts one cycle on the memory interface.
- An access to an unmapped address does nothing: a read returns 0, and it never blocks.
- The strobes `re` and `we` of a `reg` register are one pulse per access, one cycle after it. The
  strobes of an `ext` register are in the cycle of the access.
- A blocking access to a FIFO is held while the FIFO is empty (read) or full (write).

### Wait states

Because of the strobe delay, the hardware reacts to a write after the end of the access. If software
then reads a result at once, it reads the old value. `wr_wait_state: N` makes a write last `1 + N`
cycles, so the hardware sees the strobe before the end of the write. `rd_wait_state: N` makes a read
last `1 + N` cycles.

- **Write**: the register is written once, in the first cycle of the access. The hardware can write
  it during the wait cycles, and its write is kept.
- **Read**: the data is the value of the register in the last cycle. The effect of the read (`rsw1c`,
  `rsw0c`, `rcw1s`) happens once, in this last cycle.

With `N = 1`:

| Cycle | Write | Read |
|-------|-------|------|
| 0 | Bus held. The register is written at the end of the cycle | Bus held |
| 1 | New value, `we = 1`. The access ends | The value is returned. Its effect is at the end of the cycle. The access ends |
| 2 | - | `re = 1` |

A wait state that has no effect is an error: `wr_wait_state` with `swaccess: ro`, or `rd_wait_state`
with `swaccess: wo`.

## Building blocks

regtool instantiates one block per register. The sources are in
[tools/regtool/hdl/](../tools/regtool/hdl/), in VHDL and in Verilog.

### csr_reg

| Generic | Type | Default | Description |
|---------|------|---------|-------------|
| `WIDTH` | positive | `1` | Number of bits |
| `INIT` | std_logic_vector | none | Reset value |
| `MODEL` | string | none | Access model, `swaccess` of the hjson file |
| `RD_WAIT_STATE` | natural | `0` | Wait states of a software read |
| `WR_WAIT_STATE` | natural | `0` | Wait states of a software write |
| `PRIORITY` | string | `"sw"` | `"sw"` or `"hw"`. `"hw"` needs the model `rw`, `rw1c` or `rw0c` |

In Verilog, `INIT` is 0 and `MODEL` is `"rw"` by default.

| Port | Direction | Description |
|------|-----------|-------------|
| `clk_i`, `arst_b_i` | in | Clock. Asynchronous reset, active low |
| `sw_we_i`, `sw_wd_i` | in | Software write enable and data |
| `sw_re_i` | in | Software read enable |
| `sw_rd_o` | out | Value of the register |
| `sw_rbusy_o`, `sw_wbusy_o` | out | 1: hold the read or the write (wait states). Registers: also 1 out of an access, where it means nothing |
| `hw_we_i`, `hw_wd_i` | in | Hardware write enable and data |
| `hw_rd_o` | out | Value of the register |
| `hw_sw_re_o`, `hw_sw_we_o` | out | Strobes of the software accesses |

### csr_ext

Same ports as `csr_reg`, and the generic `WIDTH` only. It has no storage: `sw_rd_o` is `hw_wd_i`,
`hw_rd_o` is `sw_wd_i`, the strobes are the enables, and the busy outputs are 0. `hw_we_i` is not
used.

### csr_fifo

| Generic | Type | Default | Description |
|---------|------|---------|-------------|
| `WIDTH` | positive | `1` | Number of bits |
| `BLOCKING_READ` | boolean | `false` | `true`: a read of an empty FIFO waits for a word |
| `BLOCKING_WRITE` | boolean | `true` | `true`: a write to a full FIFO waits for a free place |
| `DEPTH_SW2HW` | natural | `0` | Words of the FIFO from software to hardware. 0: no FIFO |
| `DEPTH_HW2SW` | natural | `0` | Words of the FIFO from hardware to software. 0: no FIFO |

> [!WARNING]
> A blocking access holds the bus. A non-blocking write to a full FIFO is lost, and a non-blocking
> read of an empty FIFO returns a meaningless value: give the flags to software.

A depth is a power of 2 in VHDL (`fifo_sync` of
[asylum-component-fifo](https://github.com/deuskane/asylum-component-fifo)). In Verilog,
`csr_fifo_sync` accepts any depth.

| Port | Direction | Description |
|------|-----------|-------------|
| `clk_i`, `arst_b_i` | in | Clock. Asynchronous reset, active low |
| `sw_we_i`, `sw_wd_i`, `sw_wbusy_o` | in, in, out | Software push |
| `sw_re_i`, `sw_rd_o`, `sw_rbusy_o` | in, out, out | Software pop |
| `hw_tx_valid_i`, `hw_tx_ready_o`, `hw_tx_data_i` | in, out, in | Hardware push, to software |
| `hw_tx_empty_o`, `hw_tx_full_o` | out | Flags of the FIFO to software |
| `hw_rx_valid_o`, `hw_rx_ready_i`, `hw_rx_data_o` | out, in, out | Hardware pop, from software |
| `hw_rx_empty_o`, `hw_rx_full_o` | out | Flags of the FIFO to the hardware |

With a depth of 0, the path is combinational: `hw_rx_valid_o` is `sw_we_i` and `hw_tx_ready_o` is
`sw_re_i`. The write is "full" while `hw_rx_ready_i = 0`, and the read is "empty" while
`hw_tx_valid_i = 0`.

## Bus bridges

Inside the bank, the registers have the memory interface. A bridge connects it to the bus of the
hjson file. The access is held while `busy = 1` and it happens on the rising edge where `busy = 0`
(first edge for a write with wait states).

| Bridge | Type | Behavior |
|--------|------|----------|
| `sbi2mem` | Combinational | `ready = not busy`. `info` returns `NAME`, or `DEFAULT_NAME` when `NAME` is empty |
| `pbi2mem` | Combinational | `busy` |
| `apb2mem` | Combinational | Access in the APB access phase. `pready = not busy`, `pslverr` is always 0. No `pstrb` nor `pprot` |
| `axi4lite2mem` | FSM | One access at a time: address, memory access, response. AW and W are accepted together. A read and a write requested together are served in turn. The response is always OKAY |

| Generic | Type | Default | Description |
|---------|------|---------|-------------|
| `ADDR_WIDTH` | natural | `8` | Address width |
| `DATA_WIDTH` | natural | `8` (`sbi2mem`, `pbi2mem`), `32` (`apb2mem`, `axi4lite2mem`) | Data width |
| `NAME`, `DEFAULT_NAME` | string | `""` | `sbi2mem` only |

The bus ports are the ones of the bank. The memory ports are `cs_o`, `re_o`, `we_o`, `addr_o`,
`wdata_o`, `rdata_i` and `busy_i`. Only `axi4lite2mem` has a clock and a reset. `sbi2mem` and
`pbi2mem` exist only in VHDL.

> [!NOTE]
> The bridges write full words: the byte enables of APB4 and AXI4-Lite are ignored.

## Use the C header

`<X>_csr.h` gives, for software:

| Name | Value |
|------|-------|
| `<X>_<REG>` | Byte offset of the register |
| `<X>_<REG>_<FIELD>` | Position of the lowest bit of the field |
| `<X>_<REG>_<FIELD>_MASK` | Mask of the field, not shifted |
| `<X>_<REG>_<FIELD>_<ENUM>`, `..._RAW` | Enum value, and the same value shifted to the field |
| `<X>_t` | Structure with one member per address. Registers at the same address share the member `<reg1>_<reg2>` |

Software accesses the bank with words of `width` bits. To change one field, it reads the register,
changes the bits and writes it back. Example with the 32-bit bank of
[example1_csr.h](../tools/regtool/examples/example1_csr.h), where `reg1` is `rw1c` and `reg2` is
`rw`:

```c
#include <stdint.h>
#include "example1_csr.h"

#define EXAMPLE1_BASE ((uintptr_t)0x40000000u)   // example base address

static volatile example1_t * const csr = (volatile example1_t *)EXAMPLE1_BASE;

// rw register: change one field
void example1_set_field2(uint32_t value)
{
  uint32_t reg2 = csr->reg2;

  reg2 &= ~((uint32_t)EXAMPLE1_REG2_FIELD2_MASK << EXAMPLE1_REG2_FIELD2);
  reg2 |= (value & EXAMPLE1_REG2_FIELD2_MASK)   << EXAMPLE1_REG2_FIELD2;
  csr->reg2 = reg2;
}

// rw1c register: clear only the bits that were read at 1
uint32_t example1_ack(void)
{
  uint32_t events = csr->reg1;

  csr->reg1 = events;
  return events;
}
```

`pbcc_gen` and `rvcc_gen` find the headers of the `generate:` entries named `gen_csr` or
`gen_csr_<name>`, see [Flow](rvcc_gen.md#flow). The read-modify-write is not atomic: protect it when
an interrupt handler uses the same register.

## Source files

| File | Role |
|------|------|
| [generators/regtool/regtool.py](../generators/regtool/regtool.py) | FuseSoC generator: calls the tool once per output, through a `Makefile` |
| [tools/regtool/regtool.py](../tools/regtool/regtool.py) | Command line |
| [csr_model.py](../tools/regtool/csr_model.py), [addrmap.py](../tools/regtool/addrmap.py) | Read and check the hjson file |
| [gen_hdl.py](../tools/regtool/gen_hdl.py) | Builds the package and the bank as an HDL model, for any language |
| [hdl_model.py](../tools/regtool/hdl_model.py) | HDL model: types, records, assignments, instances. It does not know the registers |
| [gen_vhdl.py](../tools/regtool/gen_vhdl.py), [gen_verilog.py](../tools/regtool/gen_verilog.py), [gen_systemverilog.py](../tools/regtool/gen_systemverilog.py) | Write the HDL model |
| [gen_c.py](../tools/regtool/gen_c.py), [gen_markdown.py](../tools/regtool/gen_markdown.py) | Write the C header and the documentation |

Tests: [tools/regtool/sim/README.md](../tools/regtool/sim/README.md).
