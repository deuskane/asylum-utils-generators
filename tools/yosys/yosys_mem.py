#!/usr/bin/env python3
#-----------------------------------------------------------------------------
# Title      : Big memories of the asic flow of yosys_synth
# Project    : Asylum
#-----------------------------------------------------------------------------
# File       : yosys_mem.py
# Author     : mrosiere
#-----------------------------------------------------------------------------
# Description: Called by yosys_synth.mk (syn_* targets) in the fusesoc
#              work_root. Reads the design after the import
#              (<toplevel>_rtl.json, write_json of Yosys) and writes
#              <toplevel>_mem.txt : one line "<module> <bits>" per module that
#              holds a memory of at least --bits bits. The asic flow
#              synthesizes these modules alone. Not in the list : the toplevel
#              itself (nothing is left around it) and the ROMs (a memory that
#              is never written becomes logic, not flip-flops).
#              With --bits 0, the file is empty : no memory apart.
#-----------------------------------------------------------------------------
# Copyright (c) 2027
#-----------------------------------------------------------------------------
# Revisions  :
# Date        Version  Author   Description
# 2027-01-01  1.0      mrosiere Created
#-----------------------------------------------------------------------------

import argparse
import json

#--------------------------------------------
#--------------------------------------------
def big_memories(modules, toplevel, bits):
    """
    Modules that hold a big memory (written : not a ROM).

    :param modules: modules of a Yosys JSON netlist
    :param toplevel: module that is never in the result
    :param bits: smallest size of a big memory
    :return: dictionary module : bits of its memories
    """
    result = {}
    for name, module in modules.items():
        written = {cell["parameters"]["MEMID"].lstrip("\\") for cell in module["cells"].values() if cell["type"].startswith("$memwr")}
        sizes   = [memory["width"] * memory["size"] for memory_name, memory in module.get("memories", {}).items() if memory_name in written]
        if name.lower() != toplevel.lower() and sizes and max(sizes) >= bits:  # VHDL names : any case
            result[name] = sum(sizes)
    return result

#--------------------------------------------
#--------------------------------------------
def main():
    parser = argparse.ArgumentParser(description="Big memories of the asic flow of yosys_synth.mk")
    parser.add_argument("toplevel", help="toplevel : reads <toplevel>_rtl.json, writes <toplevel>_mem.txt")
    parser.add_argument("--bits", type=int, required=True, help="smallest size of a big memory (0 : no memory apart)")
    args = parser.parse_args()

    memories = {}
    if args.bits > 0:
        with open(f"{args.toplevel}_rtl.json") as file:
            memories = big_memories(json.load(file)["modules"], args.toplevel, args.bits)
    with open(f"{args.toplevel}_mem.txt", "w") as file:
        for name, bits in sorted(memories.items()):
            file.write(f"{name} {bits}\n")

#--------------------------------------------
#--------------------------------------------
if __name__ == "__main__":
    main()
