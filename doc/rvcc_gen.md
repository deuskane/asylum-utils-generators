# rvcc_gen: ROM of a RISC-V program

rvcc_gen compiles a program for an RV32I processor (WardRV) and writes the program as a VHDL ROM.
The source is one C file or one assembler file, and it defines `main`.

## Table of Contents

1. [Example](#example)
2. [Parameters](#parameters)
3. [Environment](#environment)
4. [Flow](#flow)
5. [Memory map and start code](#memory-map-and-start-code)
6. [Outputs](#outputs)
7. [gen_rom.py](#gen_rompy)

## Example

```yaml
generate:
  gen_rom_user:
    generator  : rvcc_gen
    parameters :
      file         : esw/user.c
      type         : c
      entity       : ROM_user
      addr_width   : 10                  # 1024 words, 4 KB
      stack_size   : 64                  # leaves 64 bytes for the global variables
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
     ,address_i     => address       -- word address, ROM_user_ADDR_WIDTH bits
     ,instruction_o => instruction   -- 32 bits, one cycle after the address
    );
```

## Parameters

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `file` | string | mandatory | Source file, relative to the calling core |
| `type` | string | mandatory | `c` or `s` (assembler) |
| `entity` | string | `WardRV_ROM` | Name of the ROM entity |
| `model` | string | `generic` | ROM template: use `generic` (VHDL without vendor cell) |
| `addr_width` | integer | `10` | Address width of the ROM: 2<sup>`addr_width`</sup> words of 32 bits. At least 1 |
| `stack_size` | integer | `128` | Bytes of RAM reserved for the stack |
| `start_file` | string | [start.S](../generators/rvcc/templates/start.S) | Start code, relative to the calling core |
| `link_file` | string | [link.ld](../generators/rvcc/templates/link.ld) | Linker script, relative to the calling core: another memory map |
| `cflags` | string | empty | More options of the compiler. A relative `-I` path starts at the calling core |
| `logical_name` | string | none (`work`) | VHDL library of the outputs |

> [!WARNING]
> The generator also accepts `type: elf`, `type: hex` and `model: xilinx`, but they do not work: the
> first two stop with an error, and `xilinx` writes a ROM without the program.

## Environment

| Variable | Default | Description |
|----------|---------|-------------|
| `RISCV_PREFIX` | `riscv64-unknown-elf-` | Prefix of the GCC and binutils commands |
| `HEX2VHD_HOME` | [generators/gen_rom](../generators/gen_rom/) | Directory of `gen_rom.py` and of the ROM templates |

The flow also needs `hexdump`. The CI image `asylum-env` has all these tools.

## Flow

1. GCC compiles and links [start.S](../generators/rvcc/templates/start.S) and the program with
   [link.ld](../generators/rvcc/templates/link.ld).
2. `objcopy` and `hexdump` write the program as text, one 32-bit word per line.
3. [gen_rom.py](#gen_rompy) fills the ROM template and the package template.

- The main options are `-march=rv32i_zicsr -mabi=ilp32 -Os -ffreestanding -nostdlib`. An old
  compiler that does not know `_zicsr` gets `-march=rv32i`. There is no standard library.
- The compiler finds the C headers of the register banks: each directory of the FuseSoC
  generator cache that comes from an entry named `gen_csr` or `gen_csr_<name>` is an include
  directory, for every core and every version.
- After a change of version of an IP, the compiler can take the old header, which is still in the
  cache. Empty the cache with `make clean` or `fusesoc gen clean`, then build again.
- The program is compiled again when a header that it includes changes.

## Memory map and start code

This is the map of the default `start_file` and `link_file`.

| Region | Address | Size | Content |
|--------|---------|------|---------|
| ROM | `0x00000000` | 4 × 2<sup>`addr_width`</sup> bytes | Start code, then the program |
| RAM | `0x80000080` | 128 bytes | Uninitialized global variables from the bottom, stack from the top (`0x80000100`) |

The start code clears the registers `x1` to `x31`, sets the stack pointer, writes 0 in the global
variables, then calls `main`. If `main` returns, the processor loops forever.

The link stops with an error when:
- the program is larger than the ROM;
- the program has constants in memory (`.rodata`, for example a string or a constant table) or
  global variables with an initial value (`.data`): set the values in the code;
- the global variables and `stack_size` do not fit in the 128 bytes of RAM.

> [!IMPORTANT]
> The default `stack_size` is the whole RAM. A program with global variables needs a smaller value.

The compiler only warns when one function uses more than `stack_size` bytes of stack.

## Outputs

`<file>` is the name of the source file without its extension.

| File | Content |
|------|---------|
| `<file>.vhd` | Entity `entity`, synchronous read, with two architectures: `rtl` (`case` statement) and `rom` (array) |
| `<file>_pkg.vhd` | Package `<entity>_pkg`: `<entity>_ADDR_WIDTH`, `<entity>_DATA_WIDTH` (32) and the component |
| `build/<file>.elf`, `.bin`, `.hex` | Program: linked, binary, text |
| `build/<file>.lst` | Disassembly with the C source |
| `build/<file>.map`, `.size` | Symbols, sections |
| `build/<file>.c.s` | Assembler written by the compiler |

- FuseSoC keeps the `build/` directory in its generator cache:
  `~/.cache/fusesoc/generator_cache/<core>-<entry>_*/`.
- The template `generic` uses `std_logic_unsigned`: GHDL needs `-fsynopsys`.

## gen_rom.py

[gen_rom.py](../generators/gen_rom/gen_rom.py) fills a VHDL template with the words of a text file.
It also runs alone:

```bash
python3 generators/gen_rom/gen_rom.py generators/gen_rom/ROM/generic/ROM_form.vhd ROM_user ROM_user.vhd \
        --hex_file user.hex --addr-width 10
```

| Argument | Default | Description |
|----------|---------|-------------|
| `template` | mandatory | Template: [ROM/generic/ROM_form.vhd](../generators/gen_rom/ROM/generic/ROM_form.vhd) (ROM) or [ROM/pkg/ROM_pkg.vhd](../generators/gen_rom/ROM/pkg/ROM_pkg.vhd) (package) |
| `entity` | mandatory | Name of the ROM entity |
| `output_file` | mandatory | VHDL file |
| `--hex_file` | none | Program, one hexadecimal word per line. The package does not need it |
| `--data-width` | `32` | Bits of a word |
| `--addr-width` | `10` | Address width |

The exit status is 1 when a file cannot be read, or when the program is larger than the ROM.

| Tag of a template | Replaced by |
|-------------------|-------------|
| `{begin template}`, `{end template}` | Limits of the text to copy |
| `{name}`, `{timestamp}` | Name of the entity, date |
| `{addr_width}`, `{data_width}` | Widths |
| `{CASE_BODY-<n>-<signal>}` | One `when <address> => <signal> <= x"<word>";` per word, `<n>` spaces before it |
| `{ROM_BODY-<n>}` | One `<address> => x"<word>",` per word, `<n>` spaces before it |
