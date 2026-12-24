# pbcc_gen: ROM of a PicoBlaze program

pbcc_gen compiles a program for a PicoBlaze-3 compatible processor (OpenBlaze8) and writes the
program as a VHDL ROM. The source is one C file or one assembler file.

## Table of Contents

1. [Example](#example)
2. [Parameters](#parameters)
3. [Environment](#environment)
4. [Flow](#flow)
5. [Outputs](#outputs)
6. [Install the toolchain](#install-the-toolchain)

## Example

```yaml
generate:
  gen_rom_user:
    generator  : pbcc_gen
    parameters :
      file         : esw/user.c
      type         : c
      entity       : ROM_user
      cflags       : -Iesw/include
      logical_name : asylum
```

```vhdl
library asylum;
use     asylum.ROM_user_pkg.all;

  ins_rom : ROM_user
    port map
    ( clk_i         => clk_i
     ,cke_i         => cke
     ,address_i     => address       -- 10 bits
     ,instruction_o => instruction   -- 18 bits, one cycle after the address
    );
```

## Parameters

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `file` | string | mandatory | Source file, relative to the calling core |
| `type` | string | mandatory | `c`, or the syntax of the assembler file: `kcpsm3` or `pblazeide` |
| `entity` | string | `OpenBlaze8_ROM` | Name of the ROM entity |
| `model` | string | `generic` | ROM template: `generic` (VHDL without vendor cell) or `xilinx` (one block RAM) |
| `cflags` | string | empty | Options of the C compiler. A relative `-I` path starts at the calling core |
| `logical_name` | string | none (`work`) | VHDL library of the outputs |

> [!NOTE]
> The ROM of the model `xilinx` has the ports `address`, `instruction` and `clk`. They do not match
> the component of the generated package: write your own component declaration.

## Environment

| Variable | Needed for | Description |
|----------|------------|-------------|
| `PICOASM_HOME` | every type | Installation of picoasm: `bin/picoasm` and `share/picoasm/<model>/ROM_form.vhd` |
| `PBCC_HOME` | `type: c` | Installation of the C compiler: `bin/sdcc` and `share/sdcc/include` |

The CI image `asylum-env` has both tools and sets both variables.

## Flow

1. `type: c` only: `sdcc` compiles the C file to `<file>.psm`, in the KCPSM3 syntax.
2. `picoasm` assembles the program and fills the ROM template: `<file>.vhd`.
3. [gen_rom.py](rvcc_gen.md#gen_rompy) writes the package: `<file>_pkg.vhd`.

- The C compiler finds the C headers of the register banks: each directory of the FuseSoC
  generator cache that comes from an entry named `gen_csr` or `gen_csr_<name>` is an include
  directory, for every core and every version.
- After a change of version of an IP, the compiler can take the old header, which is still in the
  cache. Empty the cache with `make clean` or `fusesoc gen clean`, then build again.
- The C file is compiled again when a header of its directory, or of an include directory, changes.
- The C compiler has its own manual: [pbccv2_user_manual.pdf](pbccv2_user_manual.pdf).

## Outputs

`<file>` is the name of the source file without its extension.

| File | Content |
|------|---------|
| `<file>.vhd` | Entity `entity`: 1024 words of 18 bits, synchronous read. With the model `generic`, two architectures: `rtl` (`case` statement) and `rom` (array) |
| `<file>_pkg.vhd` | Package `<entity>_pkg`: `<entity>_ADDR_WIDTH` (10), `<entity>_DATA_WIDTH` (18) and the component |
| `<file>.psm`, `.hex`, `.log` | Assembler written by the C compiler (`type: c`), program as text, listing with the addresses. Only in the FuseSoC generator cache |

The template `generic` uses `std_logic_unsigned`: GHDL needs `-fsynopsys`.

## Install the toolchain

[build_toolchain.sh](../scripts/build_toolchain.sh) builds the tools from the sources of
[tools/](../tools/). Run it from the root of this repository:

```bash
scripts/build_toolchain.sh -s -p
export PBCC_HOME=$PWD/tools/install PICOASM_HOME=$PWD/tools/install
```

| Option | Description |
|--------|-------------|
| `-s` | Builds the C compiler, a port of SDCC (`tools/pbccv2-src-20111024/sdcc3`) |
| `-p` | Builds the assembler (`tools/picoasm`) |
| `-i <dir>` | Install directory, an absolute path. Default: `tools/install` |
| `-h` | Help |
