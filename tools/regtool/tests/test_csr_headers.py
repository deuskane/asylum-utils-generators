"""
Unit tests of generators/csr_headers.py : directories of the C headers given to
pbcc_gen and rvcc_gen, with a cache of FuseSoC that keeps several versions
"""

import os
import sys

import pytest

from conftest import REGTOOL_DIR

sys.path.insert(0, os.path.join(REGTOOL_DIR, "..", "..", "generators"))

from csr_headers import csr_include_dirs  # noqa: E402

UART_1 = "asylum_communication_uart-gen_csr_1.0.0-aaaa"
UART_2 = "asylum_communication_uart-gen_csr_2.0.0-bbbb"

#--------------------------------------------
@pytest.fixture
def cache(tmp_path):
    """cache(dir, ...) : generator cache after FuseSoC ran regtool in these directories, in this order"""
    def run(*names):
        for date, name in enumerate(names, 1):
            (tmp_path / name).mkdir(exist_ok=True)
            f = tmp_path / name / "gen_csr_input.yml"
            f.write_text("")
            os.utime(f, (date, date))
        return [os.path.basename(d) for d in csr_include_dirs(tmp_path)]
    return run

#--------------------------------------------
def test_no_bank(cache):
    """A design without register bank"""
    assert cache() == []

#--------------------------------------------
def test_new_version(cache):
    """A newer version : the old header stays in the cache"""
    assert cache(UART_1, UART_2) == [UART_2]

#--------------------------------------------
def test_old_version(cache):
    """Back to an older version, e.g. a pinned dependency"""
    assert cache(UART_1, UART_2, UART_1) == [UART_1]

#--------------------------------------------
def test_other_parameters(cache):
    """Same version, other parameters of the generate entry : other hash"""
    other = UART_1.replace("aaaa", "cccc")
    assert cache(other, UART_1, other) == [other]

#--------------------------------------------
def test_several_cores(cache):
    """One directory per core"""
    timer = "asylum_component_timer-gen_csr_1.0.0-dddd"
    assert cache(UART_1, timer, UART_2) == [UART_2, timer]

#--------------------------------------------
def test_several_banks(cache):
    """A core with two banks, gen_csr and gen_csr_<name>"""
    bank = "asylum_communication_uart-gen_csr_dma_1.0.0-eeee"
    assert cache(UART_1, bank) == [UART_1, bank]

#--------------------------------------------
def test_other_generators(cache):
    """The programs are in the same cache, they have no header"""
    assert cache(UART_1, "asylum_soc_PicoSoC-gen_rom_1.0.0-ffff") == [UART_1]
