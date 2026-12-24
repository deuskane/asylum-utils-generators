# Tests of regtool

Three kinds of tests: the VHDL testbenches of the generated bank, the same scenarios on the Verilog
and SystemVerilog outputs, and the unit tests of the Python code. The scenarios are in
[Design Verification](../../../README.md#design-verification).

## Table of Contents

1. [VHDL testbenches](#vhdl-testbenches)
2. [Verilog and SystemVerilog](#verilog-and-systemverilog)
3. [pytest](#pytest)
4. [Mutants](#mutants)

## VHDL testbenches

One UVVM testbench per interface. The DUT is the bank generated from [tbcsr.hjson](tbcsr.hjson),
with the bridge of the interface.

| File | Role |
|------|------|
| [tbcsr.hjson](tbcsr.hjson) | Bank of the tests: access models `rw`, `ro`, `wo`, `rw1c`, `rw0c`, `rcw1s`, an external register, two FIFOs, wait states, `priority: hw` |
| `tb_regtool_<interface>.vhd` | Top level: clock, DUT, BFM, hardware side, sequencer of the scenarios (generic `TESTS_LIST`) |
| [tb_regtool_hw.vhd](tb_regtool_hw.vhd) | Hardware side of the bank: writes the registers, pushes and pops the FIFOs, monitors the strobes |
| [tb_regtool_bfm_pkg.vhd](tb_regtool_bfm_pkg.vhd) | Software accesses, the same procedures for every bus |
| [tb_regtool_tests_pkg.vhd](tb_regtool_tests_pkg.vhd) | List of the scenarios |
| `tb_regtool_<scenario>_pkg.vhd` | One package per scenario |

| Interface | BFM |
|-----------|-----|
| `mem`, `sbi`, `pbi` | `bitvis_vip_sbi` of UVVM: the three interfaces have the same protocol |
| `apb` | `apb_bfm_pkg` of [asylum-verification-uvvm](https://github.com/deuskane/asylum-verification-uvvm) |
| `axi4lite` | `bitvis_vip_axilite` of UVVM, and a protocol monitor in the testbench |

`mem`, `sbi` and `pbi` can do two accesses without idle cycle. The bridges `apb2mem` and
`axi4lite2mem` always add an idle cycle on the memory interface.

## Verilog and SystemVerilog

[tb_regtool.v](tb_regtool.v) runs the same scenarios with iverilog on the interfaces `mem`, `apb` and
`axi4lite`, for both languages. pytest starts it
([test_sim_verilog.py](../tests/test_sim_verilog.py)). One more scenario, `axi_concurrent`, requests
an AXI4-Lite read and a write together.

## pytest

[tests/](../tests/) checks the parsers, the errors of the hjson file, the writers of each language, the
command line, and compares the outputs of the [examples](../examples/) with the committed files. The CI
job is `regtool_pytest`.

```bash
pip install -r tools/regtool/requirements_test.txt
python3 -m pytest tools/regtool                  # every test
python3 -m pytest tools/regtool -n auto          # in parallel
python3 -m pytest tools/regtool -k verilog -v    # only the tests with "verilog" in their name
python3 -m pytest tools/regtool --update-golden  # writes the outputs of the examples again
```

- The tests that need GHDL, iverilog or verilator are skipped when the tool is missing.
- The tests of `sbi` and `pbi` read `sbi_pkg.vhd` and `pbi_pkg.vhd` of `asylum-utils-pkg`. When
  `asylum-utils-pkg` is not next to this repository, set `ASYLUM_UTILS_PKG_DIR` to its `hdl/` directory.

## Mutants

The testbenches were checked by mutation: a small change of the RTL or of the generator (a mutant)
must make at least one scenario fail.

The 45 mutants cover:
- `csr_reg`: reset value, access models, strobes, wait states;
- `csr_ext`, and the pushes, pops, blocking accesses and flags of `csr_fifo`;
- the four bridges;
- `gen_hdl.py`: busy and read multiplexers, read and write enables, wait states.

All are killed. One of them needs accesses without idle cycle: only `mem`, `sbi` and `pbi` kill it.
