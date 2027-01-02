# csr_headers.py : C headers of the register banks, for pbcc_gen and rvcc_gen

from pathlib import Path


def csr_include_dirs(cache=".."):
    """Directories of the C headers written by regtool, one per register bank.

    The cache of FuseSoC keeps every version of a core, one directory each :
    <core>-gen_csr<name>_<version>-<hash>. For each core of the design, FuseSoC
    writes <entry>_input.yml then runs regtool, before the program is compiled :
    the last input file written is the one of the version in use.
    """
    last = {}
    for f in sorted(Path(cache).glob("*-gen_csr_*/*_input.yml"), key=lambda f: f.stat().st_mtime_ns):
        last[f.parent.name.rsplit("_", 1)[0]] = str(f.parent)
    return sorted(last.values())
