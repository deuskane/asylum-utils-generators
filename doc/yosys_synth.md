# yosys_synth: area and maximum frequency

yosys_synth synthesizes one configuration of an IP with Yosys and gives its area and its maximum
frequency (Fmax). It is the core `asylum:utils:yosys_synth`, a hook of the `syn_*` targets. The
Resources tables of the Asylum IPs come from it.

The shared page [how the figures are measured](https://github.com/deuskane/asylum-project/blob/main/doc/resources.md)
explains the method, the objectives and the limits. This page is the reference of the tool: how to
use it in an IP, its variables, its files, and what it does in the special cases.

## Table of Contents

1. [Add a target to an IP](#add-a-target-to-an-ip)
2. [Result](#result)
3. [Variables](#variables)
4. [Flow](#flow)
5. [Special cases](#special-cases)
6. [Output files](#output-files)
7. [Source files](#source-files)

## Add a target to an IP

A `syn_*` target has the same configuration as its
[`lint_ghdl_synth_*` target](ghdl_synth.md#add-a-target-to-an-ip). Only the fileset and the hook
change:

```yaml
filesets:
  syn_yosys:
    depend :
      - asylum:utils:yosys_synth

targets:
  syn_default :
    << : *lint_ghdl
    filesets_append : [syn, syn_yosys]
    tools :
      ghdl :
        run_options     : ["--no-run"]
    hooks :
      pre_run : [yosys_synth]

scripts:
  yosys_synth :
    cmd : [bash, yosys_synth.sh]
```

The hook adds [yosys_synth.mk](../tools/yosys/yosys_synth.mk) to the `Makefile` that edalize writes
in the build directory. The CI image `asylum-env` has all the tools.

## Result

The target prints one line per technology and objective (here `syn_csr_reg_rw`):

```
yosys_synth : toplevel between registers (39 port bits, clock clk_i), cells of the toplevel alone
yosys_synth : asic area  : 390.37 um2, 0.104 kGE, 38 cells, Fmax 900.65 MHz (sky130_fd_sc_hd__tt_025C_1v80, best of 4 ABC scripts by area : amap ; default 436.67/929.57, nfr 429.16/917.66, amap 390.37/900.65, amap2 390.37/900.65)
yosys_synth : asic speed : 451.68 um2, 0.120 kGE, 39 cells, Fmax 1023.55 MHz (sky130_fd_sc_hd__tt_025C_1v80, best of 4 ABC scripts by Fmax : default ; default 451.68/1023.55, nfr 439.17/880.97, amap 434.17/991.08, amap2 434.17/991.08)
yosys_synth : ecp5 area  : LUT4 19, FF 10, CCU2C 0, LUTRAM 0, MUX 0, BRAM 0, DSP 0, Fmax 456.41 MHz (LFE5U-85F-6, best of 4 seeds : 407.17 454.96 456.41 387)
yosys_synth : ecp5 speed : LUT4 19, FF 10, CCU2C 0, LUTRAM 0, MUX 0, BRAM 0, DSP 0, Fmax 456.41 MHz (LFE5U-85F-6, best of 4 seeds : 407.17 454.96 456.41 387)
```

The file `<toplevel>_syn.json` has the same figures, for a script.

## Variables

`ASIC_LIBERTY`, the path of the sky130 liberty file, is mandatory: set it in the environment. The
CI image sets it. The other variables have a default value:

| Name | Default | Description |
|------|---------|-------------|
| `SYN_CLOCK` | `clk_i` | Clock port of the top level |
| `SYN_NOREG` | `clk\|tck\|rst` | Regular expression: the matching ports get no register (other clocks, resets) |
| `SYN_CLOCK_INT` | empty | Net of an [internal clock](#internal-clock) |
| `ASIC_ABC_SCRIPTS` | `default nfr amap amap2` | ABC scripts to try, see [Flow](#flow) |
| `ASIC_ABC_JOBS` | `4` | Number of ABC mappings at the same time. A big design takes several GB of memory for each one |
| `ASIC_MEM_SPLIT` | `1` | `1`: each [big memory](#big-memories) is synthesized alone. `0`: the design is synthesized in one piece |
| `ASIC_MEM_BITS` | `4096` | Smallest size of a big memory, in bits |
| `ASIC_FFBUF_FANOUT` | `10` | A net with more loads gets one buffer per flip-flop pin |
| `ASIC_DRIVER` | `sky130_fd_sc_hd__buf_1` | Cell that drives the inputs, for ABC |
| `ASIC_LOAD` | `0.0017` | Load of the outputs, in pF, for ABC |
| `ASIC_NAND2` | `sky130_fd_sc_hd__nand2_1` | Cell that is one gate equivalent |
| `ECP5_DEVICE` | `85k` | Device of `nextpnr-ecp5` |
| `ECP5_PACKAGE` | `CABGA381` | Package |
| `ECP5_SPEED` | `6` | Speed grade |
| `ECP5_FREQ` | `250` | Target of the placer, in MHz. It is above the Fmax of most IPs, so that the placer always works on timing |
| `ECP5_SEEDS` | `1 2 3 4` | Seeds of the placer, one place and route each |
| `YOSYS`, `STA`, `NEXTPNR_ECP5` | `yosys -m ghdl`, `sta`, `nextpnr-ecp5` | Commands |

To change a variable for one run, give it to `make` (`make syn_default ASIC_MEM_SPLIT=0`) or set it
in the environment. To change it for every run of an IP, put it in a file of the IP, copied as
`yosys_synth_ip.mk`:

```yaml
  syn_yosys:
    files  :
      - mk/yosys_synth.mk : {file_type : user, copyto : yosys_synth_ip.mk}   # SYN_CLOCK_INT = clk
    depend :
      - asylum:utils:yosys_synth
```

## Flow

1. **Registers on the ports.** [yosys_io.py](../tools/yosys/yosys_io.py) writes `<toplevel>_io`:
   the top level with one register on each input and each output. The top level stays a separate
   module, so its cells are counted alone.
2. **sky130.** Yosys synthesizes the design once, and each [big memory](#big-memories) alone. Then
   each ABC script maps the design for each objective (8 mappings), and OpenSTA gives the Fmax of
   each netlist. The best netlist is the result.
3. **ECP5.** Yosys maps the design for each objective, then `nextpnr-ecp5` runs once per seed
   (8 runs in parallel). The highest Fmax is the result.
4. **Summary.** [yosys_synth.py](../tools/yosys/yosys_synth.py) reads the reports and writes the
   result.

ABC scripts of sky130:

| Script | Mapping |
|--------|---------|
| `default` | Default script of `abc -liberty`: the shortest delay, then less area with this delay |
| `nfr` | The same, with a relaxed delay |
| `amap` | The smallest area |
| `amap2` | The smallest area, with a lighter restructuring of the logic before the mapping |

After the mapping, the area objective limits the fanout to 20 with buffers and makes the gates
smaller when it costs no delay. The speed objective adds buffers and makes the gates of the critical
path bigger. If two scripts have the same Fmax, the smallest netlist is the result.

## Special cases

### No clock port

A top level without the port `SYN_CLOCK` gets no register: the target gives the area only. It is the
same for a technology when `sta` or `nextpnr-ecp5` is missing. The target passes in these cases.

### Internal clock

Some top levels divide the clock port, and their registers use the divided clock (PicoSoC). The Fmax
of the clock port then says nothing about the design. Set `SYN_CLOCK_INT` to the name of the
internal net: the Fmax is the one of this clock, and the result shows it:
`Fmax 65.24 MHz (internal clock clk)`.

- The paths between the two clocks are not timed.
- If the design does not make this clock in one configuration, the Fmax is the one of `SYN_CLOCK`.

### Big memories

There is no SRAM macro: in sky130, a memory becomes flip-flops. The flow synthesizes each memory of
at least `ASIC_MEM_BITS` bits alone ([yosys_mem.py](../tools/yosys/yosys_mem.py) finds them), then
the top level around it, where the memory is a black box. The big memory is mapped once per
objective, not by each ABC script, and the result gives the area of the logic and of the memories:

```
yosys_synth : asic area  : logic 149.411 kGE, memories 935.315 kGE : hwla_ram_Brtl_Lasylum_90_1024 x1 (92160 bits, 935.315 kGE each)
```

- OpenSTA reads the netlists of the top level and of the memories: the paths through a memory are
  timed.
- Yosys does not optimize the logic across the ports of the memory. For example, a data bit that is
  always 0 keeps its flip-flops. With `ASIC_MEM_SPLIT=0`, Yosys removes them.
- The unit is the VHDL entity that holds the memory. Put the memory in its own entity, as the ones of
  [asylum-component-ram](https://github.com/deuskane/asylum-component-ram).
- A top level that is itself a memory is synthesized in one piece. A ROM is logic: it stays in the
  top level.
- ECP5 is not concerned: a big memory is block RAM.

### Memory written on two clocks

- Two writes of the same word in the same cycle have an undefined result, as in a block RAM. The
  flow removes the priority that the GHDL plugin gives to the second write port
  (`YOSYS_MEMWR`), because Yosys refuses a priority between two clocks.
- A flip-flop has one clock, so sky130 has no cell for this memory. The result shows
  `WARNING : cells of unknown area`, and the area is the one of the other cells.
- Only a memory with exactly two write ports is supported.

### Redundant registers

Yosys merges two flip-flops with the same inputs, for example the copies of a register with a
majority vote. Set the VHDL attribute `keep` on the signal of the register: the flow copies it to
the flip-flops (`YOSYS_KEEP`), which stay in the netlist. Copies without `keep` can be merged.

### Tristate pads

The flow gives each tristate buffer its own output port, `pad_tbuf<n>` (`YOSYS_PADS`). The logic
that drives a pad is therefore counted. The pad buffer itself is counted in no area, and the paths
to the pads are not timed.

### Nets with many loads

ABC does not see the flip-flops: for ABC, a net that goes to 300 flip-flop pins has one load, and it
would get no buffer. [yosys_ffbuf.py](../tools/yosys/yosys_ffbuf.py) puts a buffer on each of these
pins before the mapping, so that ABC sees every load.

## Output files

In the build directory of the target. `<obj>` is `area` or `speed`.

| File | Content |
|------|---------|
| `<toplevel>_syn.json` | Summary: figures of each objective, result of each ABC script and of each seed |
| `<toplevel>_io.v` | Top level with its port registers |
| `<toplevel>_mem.txt` | Big memories synthesized alone: module, number of bits |
| `<toplevel>_asic.log`, `<toplevel>_ecp5.log` | Yosys logs |
| `<toplevel>_asic_<obj>_<script>.v`, `.json`, `.sta` | Netlist, cells, timing report with the critical path |
| `<toplevel>_asic_<obj>_<script>.ys`, `.log` | Yosys script of the mapping, log |
| `<toplevel>_asic_<module>.log`, `<toplevel>_asic_<obj>_<module>.*` | The same files for a big memory |
| `<toplevel>_ecp5_<obj>.json`, `<toplevel>_ecp5_<obj>_netlist.json` | Cells, netlist |
| `<toplevel>_ecp5_<obj>_seed<n>.log` | Log of `nextpnr-ecp5` with the critical path |

ECP5 columns: `FF` is `TRELLIS_FF`, `LUTRAM` is `TRELLIS_DPR16X4`, `MUX` is `PFUMX` + `L6MUX21`,
`BRAM` is `DP16KD` + `PDPW16KD`, and `DSP` is `MULT18X18D` + `ALU54B`. Any other cell is shown with
its own name.

## Source files

| File | Role |
|------|------|
| [yosys_synth.sh](../tools/yosys/yosys_synth.sh) | Hook: adds `yosys_synth.mk` to the `Makefile` |
| [yosys_synth.mk](../tools/yosys/yosys_synth.mk) | Flow and variables |
| [yosys_io.py](../tools/yosys/yosys_io.py) | Registers on the ports |
| [yosys_mem.py](../tools/yosys/yosys_mem.py) | List of the big memories |
| [yosys_ffbuf.py](../tools/yosys/yosys_ffbuf.py) | Buffers on the flip-flop pins |
| [yosys_sta.tcl](../tools/yosys/yosys_sta.tcl) | OpenSTA script |
| [yosys_synth.py](../tools/yosys/yosys_synth.py) | Summary |
