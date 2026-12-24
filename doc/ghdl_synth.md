# ghdl_synth: lint of the RTL as hardware

GHDL simulates code that cannot become hardware. ghdl_synth runs `ghdl --synth` on one configuration
of an IP: it finds the latches and the code that a synthesis tool refuses. It is the core
`asylum:utils:ghdl_synth`, a hook of the `lint_ghdl_synth_*` targets.

## Table of Contents

1. [Add a target to an IP](#add-a-target-to-an-ip)
2. [What the target does](#what-the-target-does)
3. [Variables](#variables)

## Add a target to an IP

Add one target per configuration, based on the `lint_ghdl` target of the IP:

```yaml
filesets:
  syn:
    files        : [syn/sbi_timer_wrapper.vhd]
    file_type    : vhdlSource-2008
    logical_name : asylum
    depend       :
      - asylum:utils:ghdl_synth

targets:
  lint_ghdl : &lint_ghdl
    << : *default
    toplevel        : asylum.sbi_timer_wrapper
    filesets_append : [syn]
    default_tool    : ghdl
    tools :
      ghdl :
        analyze_options : ["-Wall"]

  lint_ghdl_synth_default :
    << : *lint_ghdl
    tools :
      ghdl :
        run_options     : ["--no-run"]
    hooks :
      pre_run : [ghdl_synth]

scripts:
  ghdl_synth :
    cmd : [bash, ghdl_synth.sh]
```

- To set generics, declare them in the `parameters:` section of the core, then give their values in
  the target: `parameters : [WIDTH=16, DEPTH=4]`.
- The top level needs constrained ports: write a wrapper when a port is an unconstrained record
  (SBI, PBI).
- The core has no dependency, so every IP can use it.

## What the target does

1. The hook [ghdl_synth.sh](../tools/ghdl/ghdl_synth.sh) adds
   [ghdl_synth.mk](../tools/ghdl/ghdl_synth.mk) to the `Makefile` that edalize writes in the build
   directory.
2. `ghdl --synth` runs on the top level, with the options and the generics of the target. It prints
   the warnings.
3. `ghdl -r --no-run` elaborates the top level, without simulation.

The target fails on a synthesis error. A latch is an error. The end of the log gives the result:

```
ghdl_synth : PASS (0 warnings, netlist sbi_timer_wrapper_synth.vhd)
```

| Output | Content |
|--------|---------|
| `<toplevel>_synth.vhd` | Netlist, in VHDL |
| `<toplevel>_synth.log` | Messages of the synthesis |

## Variables

Set them in the environment:

| Name | Default | Description |
|------|---------|-------------|
| `GHDL_SYNTH_OPTIONS` | empty | More options of `ghdl --synth`, for example `--latches` to accept a latch |
| `GHDL_SYNTH_NETLIST` | `<toplevel>_synth.vhd` | Netlist file |
| `GHDL_SYNTH_LOG` | `<toplevel>_synth.log` | Log file |
