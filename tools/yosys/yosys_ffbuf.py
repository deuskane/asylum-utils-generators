#!/usr/bin/env python3
#-----------------------------------------------------------------------------
# Title      : One buffer on each flip-flop pin for the asic flow of yosys_synth
# Project    : Asylum
#-----------------------------------------------------------------------------
# File       : yosys_ffbuf.py
# Author     : mrosiere
#-----------------------------------------------------------------------------
# Description: Called by yosys_synth.mk (flow asic, syn_* targets) in the
#              fusesoc work_root, between two Yosys runs : reads the netlist
#              before the mapping of the flip-flops (write_json), puts one
#              $_BUF_ on each input pin of each flip-flop or latch (not on
#              its clock) whose net has more than --fanout loads, writes
#              the netlist back (read_json).
#              Why : the flip-flops are not in the network that ABC maps and
#              buffers. Yosys gives ABC one output per net : a net that only
#              goes to flip-flop pins (an internal reset, the enable or the
#              write data of a register file) is one output with one load
#              for ABC, and stays unbuffered (e.g. one gate driving 340
#              reset pins : 16 ns in the timing analysis). With one buffer
#              per pin, each pin is an output of ABC : its buffering and
#              sizing see every load. A net of a few loads is left as is :
#              ABC would keep a buffer on each pin wired to a register
#              output (an output of ABC equal to one of its inputs).
#-----------------------------------------------------------------------------
# Copyright (c) 2026
#-----------------------------------------------------------------------------
# Revisions  :
# Date        Version  Author   Description
# 2026-12-21  1.0      mrosiere Created
#-----------------------------------------------------------------------------

import argparse
import json
import re

# Internal flip-flops and latches of Yosys ($_DFF_PN0_, $_DFFE_PP_, $_SDFF_*,
# $_DLATCH_P_ ...) : the output Q and the clock (C, or E of a latch) get no
# buffer
FF_TYPE = re.compile(r"^\$_(ALDFFE?|DFFE?|DFFSRE?|SDFFC?E?|DLATCH|DLATCHSR)_")

#--------------------------------------------
#--------------------------------------------
def unbuffered_pins(cell_type):
    """
    Pins of a flip-flop or latch that keep their net (no buffer).

    :param cell_type: Yosys cell type
    :return: set of pin names, None when the cell is not a flip-flop or latch
    """
    if not FF_TYPE.match(cell_type):
        return None
    return {"Q", "E"} if cell_type.startswith("$_DLATCH") else {"Q", "C"}

#--------------------------------------------
#--------------------------------------------
def add_buffers(module, fanout):
    """
    One $_BUF_ on each input pin of each flip-flop or latch of a module, when
    the net of the pin has more than fanout loads.

    :param module: module of a Yosys JSON netlist (changed in place)
    :param fanout: largest number of loads of a net left without buffer
    :return: number of buffers
    """
    cells = module["cells"]
    nets  = module["netnames"]
    # Loads of each bit : the input pins of the cells and the output ports
    loads = {}
    for cell in cells.values():
        for pin, bits in cell["connections"].items():
            if cell.get("port_directions", {}).get(pin, "input") != "output":
                for bit in bits:
                    loads[bit] = loads.get(bit, 0) + 1
    for port in module.get("ports", {}).values():
        if port["direction"] != "input":
            for bit in port["bits"]:
                loads[bit] = loads.get(bit, 0) + 1
    # New bit numbers above the ones of the netlist
    last  = max([bit for net in nets.values() for bit in net["bits"] if isinstance(bit, int)] +
                [bit for cell in cells.values() for bits in cell["connections"].values() for bit in bits if isinstance(bit, int)] +
                [1])
    count = 0
    for name in list(cells):
        cell = cells[name]
        keep = unbuffered_pins(cell["type"])
        if keep is None:
            continue
        for pin, bits in cell["connections"].items():
            if pin in keep:
                continue
            new = []
            for bit in bits:
                if not isinstance(bit, int) or loads.get(bit, 0) <= fanout:  # Constant ("0", "1", "x") or few loads
                    new.append(bit)
                    continue
                last  += 1
                count += 1
                cells[f"$ffbuf${count}"] = {"hide_name" : 1, "type" : "$_BUF_", "parameters" : {}, "attributes" : {},
                                            "port_directions" : {"A" : "input", "Y" : "output"},
                                            "connections" : {"A" : [bit], "Y" : [last]}}
                new.append(last)
            cell["connections"][pin] = new
    return count

#--------------------------------------------
#--------------------------------------------
def main():
    parser = argparse.ArgumentParser(description="One buffer on each flip-flop pin (asic flow of yosys_synth.mk)")
    parser.add_argument("netlist", help="Yosys JSON netlist, changed in place")
    parser.add_argument("--fanout", type=int, default=10, help="largest number of loads of a net left without buffer")
    args = parser.parse_args()

    with open(args.netlist) as file:
        netlist = json.load(file)
    count = sum(add_buffers(module, args.fanout) for module in netlist["modules"].values()
                if "blackbox" not in module.get("attributes", {}))
    with open(args.netlist, "w") as file:
        json.dump(netlist, file)
    print(f"yosys_ffbuf : {count} flip-flop pins buffered in {args.netlist} (nets of more than {args.fanout} loads)")

#--------------------------------------------
#--------------------------------------------
if __name__ == "__main__":
    main()
