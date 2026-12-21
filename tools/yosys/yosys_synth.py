#!/usr/bin/env python3
#-----------------------------------------------------------------------------
# Title      : Summary of the Yosys synthesis reports
# Project    : Asylum
#-----------------------------------------------------------------------------
# File       : yosys_synth.py
# Author     : mrosiere
#-----------------------------------------------------------------------------
# Description: Called by yosys_synth.mk (syn_* targets) in the fusesoc
#              work_root. The toplevel was synthesized inside <toplevel>_io
#              (yosys_io.py : the toplevel between registers, <toplevel>_io.json)
#              as a separate module : the cells and the area are the ones of
#              the module <toplevel> alone. Reads, for each technology and
#              each objective (area, speed) :
#              - asic : <toplevel>_asic_<objective>_<script>.json (stat -json
#                       -liberty, one per ABC script) and .sta (OpenSTA :
#                       minimum period of the clock) ; area : the smallest
#                       area of the scripts, speed : the highest maximum
#                       frequency (the smallest area on a tie) ; area (um2),
#                       area in kGE (NAND2 equivalents, area of the
#                       reference cell read in the liberty), number of
#                       cells ; the cells of unknown area (not in the
#                       liberty, e.g. a $mem_v2 that could not become
#                       flip-flops) are listed : their area is missing from
#                       the figure (the $_TBUF_ of the pads have no area by
#                       design)
#              - ecp5 : <toplevel>_ecp5_<objective>.json (stat -json) : the
#                       ECP5 cells ; <toplevel>_ecp5_<objective>_seed<seed>.log
#                       (nextpnr-ecp5) : maximum frequency of the clock after
#                       place and route, the best of the seeds
#              Without timing (<toplevel>_<technology>.skip : no clock port,
#              no timing tool), only the area objective, without maximum
#              frequency. A toplevel without cell (wires only) has no
#              maximum frequency (the one of a wire between two registers). Writes the summary <toplevel>_syn.json and prints it.
#-----------------------------------------------------------------------------
# Copyright (c) 2026
#-----------------------------------------------------------------------------
# Revisions  :
# Date        Version  Author   Description
# 2026-11-20  1.0      mrosiere Created
# 2026-11-21  1.1      mrosiere Comments : INV merged by yosys_synth.mk
# 2026-11-23  1.2      mrosiere xc7 : TBUF (tristate buffers of the pads)
# 2026-11-27  1.3      mrosiere asic : cells of unknown area listed
# 2026-12-19  1.4      mrosiere asic : best of N ABC scripts (--abc-scripts)
#-----------------------------------------------------------------------------

import argparse
import json
import os
import re

# Objectives of the flows : area first (the only one without timing)
OBJECTIVES = ["area", "speed"]

# ECP5 cells of synth_ecp5 counted in each resource (the other cell types of
# the netlist are listed with their count)
ECP5_RESOURCES = {
    "LUT4"   : ["LUT4"],
    "FF"     : ["TRELLIS_FF"],
    "CCU2C"  : ["CCU2C"],
    "LUTRAM" : ["TRELLIS_DPR16X4"],
    "MUX"    : ["PFUMX", "L6MUX21"],
    "BRAM"   : ["DP16KD", "PDPW16KD"],
    "DSP"    : ["MULT18X18D", "ALU54B"],
}

# asic cells without area by design : the tristate buffers of the pads (I/O
# cells, not standard cells)
ASIC_NO_AREA = {"$_TBUF_"}

#--------------------------------------------
#--------------------------------------------
def read_stat(path, module):
    """
    Statistics of a module in a report of "stat -json".

    :param path: report file
    :param module: module name (the toplevel, kept as a separate module)
    :return: statistics of the module (num_cells, num_cells_by_type, area)
    :raises KeyError: module not in the report
    """
    with open(path) as file:
        report = json.load(file)

    for name, stat in report.get("modules", {}).items():
        if name.lstrip("\\").lower() == module.lower():  # VHDL names : any case
            return stat

    raise KeyError(f"{path} : no module {module}")

#--------------------------------------------
#--------------------------------------------
def read_skip(toplevel, technology):
    """
    Reason why a technology has no timing (<toplevel>_<technology>.skip).

    :return: the reason, None when the technology has its timing
    """
    path = f"{toplevel}_{technology}.skip"
    if not os.path.exists(path):
        return None
    with open(path) as file:
        return file.read().strip()

#--------------------------------------------
#--------------------------------------------
def cell_area(liberty, cell):
    """
    Area of a cell in a liberty file.

    :param liberty: liberty file
    :param cell: cell name (e.g. sky130_fd_sc_hd__nand2_1)
    :return: area of the cell (um2)
    :raises ValueError: cell or area not found
    """
    with open(liberty) as file:
        text = file.read()

    match = re.search(r'cell\s*\(\s*"?' + re.escape(cell) + r'"?\s*\).*?\barea\s*:\s*([0-9.]+)', text, re.S)
    if not match:
        raise ValueError(f"{liberty} : no area for the cell {cell}")

    return float(match.group(1))

#--------------------------------------------
#--------------------------------------------
def read_sta(path):
    """
    Maximum frequency in a report of yosys_sta.tcl (report_clock_min_period).

    :param path: report file
    :return: maximum frequency (MHz)
    :raises ValueError: no figure in the report
    """
    with open(path) as file:
        match = re.search(r"period_min\s*=\s*[0-9.]+\s+fmax\s*=\s*([0-9.]+)", file.read())
    if not match:
        raise ValueError(f"{path} : no maximum frequency")

    return float(match.group(1))

#--------------------------------------------
#--------------------------------------------
def summary_asic(toplevel, objective, scripts, nand2_area, timing):
    """
    One objective of the asic flow : best of the ABC scripts.

    :param toplevel: reads <toplevel>_asic_<objective>_<script>.json and .sta
    :param objective: area (smallest area) or speed (highest frequency)
    :param scripts: names of the ABC scripts (ASIC_ABC_SCRIPTS of yosys_synth.mk)
    :param nand2_area: area of the NAND2 reference cell (um2)
    :param timing: the .sta reports exist
    :return: dictionary with area_um2, kge (area in thousands of NAND2),
             cells, unknown_area (cell type : count of the cells not in the
             liberty, missing from the area), fmax_mhz (None without timing),
             abc_script (the best) and scripts (script : area_um2, fmax_mhz)
    """
    stats   = {script : read_stat(f"{toplevel}_asic_{objective}_{script}.json", toplevel) for script in scripts}
    figures = {script : {"area_um2" : round(stat.get("area", 0), 2),
                         "fmax_mhz" : read_sta(f"{toplevel}_asic_{objective}_{script}.sta") if timing else None}
               for script, stat in stats.items()}
    if stats[scripts[0]]["num_cells"] == 0:  # No logic : a wire between two port registers
        figures = {script : dict(figure, fmax_mhz=None) for script, figure in figures.items()}
    if objective == "area":
        best = min(scripts, key=lambda script : figures[script]["area_um2"])  # The first one on a tie
    else:
        best = max(scripts, key=lambda script : (figures[script]["fmax_mhz"] or 0, -figures[script]["area_um2"]))

    stat    = stats[best]
    area    = stat.get("area", 0)
    unknown = {cell : count for cell, count in stat["num_cells_by_type"].items()
               if cell.startswith("$") and cell not in ASIC_NO_AREA}

    return {"area_um2"     : round(area, 2),
            "kge"          : round(area / nand2_area / 1000, 3),
            "cells"        : stat["num_cells"],
            "unknown_area" : unknown,
            "fmax_mhz"     : figures[best]["fmax_mhz"],
            "abc_script"   : best,
            "scripts"      : figures}

#--------------------------------------------
#--------------------------------------------
def summary_ecp5(toplevel, objective, seeds, clock, timing):
    """
    One objective of the ecp5 flow : cells, best of the seeds.

    :param toplevel: reads <toplevel>_ecp5_<objective>.json and
                     <toplevel>_ecp5_<objective>_seed<seed>.log
    :param objective: area or speed
    :param seeds: seeds of nextpnr-ecp5 (ECP5_SEEDS of yosys_synth.mk)
    :param clock: clock port (the clock net of nextpnr-ecp5)
    :param timing: the nextpnr-ecp5 logs exist
    :return: dictionary : cells (resource : count), fmax_mhz (best seed, None
             without timing), seed_fmax_mhz (seed : MHz, None when the log
             has no figure)
    :raises ValueError: no maximum frequency in any log
    """
    cells  = read_stat(f"{toplevel}_ecp5_{objective}.json", toplevel)["num_cells_by_type"]
    counts = {resource : sum(cells.get(cell, 0) for cell in types) for resource, types in ECP5_RESOURCES.items()}
    known  = {cell for types in ECP5_RESOURCES.values() for cell in types}
    counts.update({cell : count for cell, count in sorted(cells.items()) if cell not in known})
    result = {"cells" : counts, "fmax_mhz" : None}
    if not timing or not cells:  # No logic : a wire between two port registers
        return result

    # Last report of each log (after routing), the clock net of the clock port
    seed_fmax = {}
    for seed in seeds:
        fmax = None
        path = f"{toplevel}_ecp5_{objective}_seed{seed}.log"
        if os.path.exists(path):
            with open(path) as file:
                for match in re.finditer(r"Max frequency for clock\s+'([^']*)':\s+([0-9.]+) MHz", file.read()):
                    if clock in match.group(1):
                        fmax = float(match.group(2))
        seed_fmax[seed] = fmax
    found = [fmax for fmax in seed_fmax.values() if fmax is not None]
    if not found:
        raise ValueError(f"ecp5 : no maximum frequency of the clock {clock} in {toplevel}_ecp5_{objective}_seed*.log")

    result["fmax_mhz"]      = max(found)
    result["seed_fmax_mhz"] = seed_fmax
    return result

#--------------------------------------------
#--------------------------------------------
def fmax_text(fmax):
    """
    Maximum frequency for the log : "Fmax <f> MHz" or "no Fmax".
    """
    return "no Fmax" if fmax is None else f"Fmax {fmax:g} MHz"

#--------------------------------------------
#--------------------------------------------
def main():
    parser = argparse.ArgumentParser(description="Summary of the Yosys synthesis reports of yosys_synth.mk")
    parser.add_argument("toplevel", help="toplevel : reads the reports of the flows, writes <toplevel>_syn.json")
    parser.add_argument("--liberty", required=True, help="liberty file of the asic flow")
    parser.add_argument("--nand2", required=True, help="NAND2 reference cell of the gate equivalent")
    parser.add_argument("--abc-scripts", nargs="+", default=["default"], help="ABC scripts of the asic flow (best of N)")
    parser.add_argument("--ecp5-seeds", nargs="+", default=["1"], help="seeds of nextpnr-ecp5 in the ecp5 flow (best of N)")
    parser.add_argument("--ecp5-target", default="ECP5", help="device of the ecp5 flow (printed)")
    args   = parser.parse_args()
    top    = args.toplevel

    with open(f"{top}_io.json") as file:
        io = json.load(file)
    nand2  = cell_area(args.liberty, args.nand2)
    liberty = os.path.splitext(os.path.basename(args.liberty))[0]
    summary = {"clock" : io["clock"], "registered_bits" : io["registered_bits"], "asic" : {}, "ecp5" : {}}

    for technology in ["asic", "ecp5"]:
        skip = read_skip(top, technology)
        for objective in OBJECTIVES:
            if skip is not None and objective != "area":
                summary[technology][objective] = {"skip" : skip}
            elif technology == "asic":
                summary[technology][objective] = summary_asic(top, objective, args.abc_scripts, nand2, skip is None)
            else:
                summary[technology][objective] = summary_ecp5(top, objective, args.ecp5_seeds, io["clock"], skip is None)
        if skip is not None:
            summary[technology]["skip"] = skip

    with open(f"{top}_syn.json", "w") as file:
        json.dump(summary, file, indent=2)
        file.write("\n")

    if io["clock"] is None:
        print("yosys_synth : toplevel without register on its ports (no clock port)")
    else:
        print(f"yosys_synth : toplevel between registers ({io['registered_bits']} port bits, clock {io['clock']}), cells of the toplevel alone")
    for technology in ["asic", "ecp5"]:
        for objective in OBJECTIVES:
            result = summary[technology][objective]
            label  = f"yosys_synth : {technology} {objective:5} :"
            if "skip" in result:
                print(f"{label} no figure ({result['skip']})")
            elif technology == "asic":
                if len(result["scripts"]) > 1:
                    best = f"best of {len(result['scripts'])} ABC scripts by {'area' if objective == 'area' else 'Fmax'} : {result['abc_script']} ; " \
                         + ", ".join(f"{name} {fig['area_um2']:g}" + ("" if fig["fmax_mhz"] is None else f"/{fig['fmax_mhz']:g}")
                                     for name, fig in result["scripts"].items())
                else:
                    best = f"ABC script {result['abc_script']}"
                print(f"{label} {result['area_um2']:g} um2, {result['kge']:.3f} kGE, {result['cells']} cells, {fmax_text(result['fmax_mhz'])} "
                      f"({liberty}, {best})")
                if result["unknown_area"]:
                    cells = ", ".join(f"{cell} x{count}" for cell, count in sorted(result["unknown_area"].items()))
                    print(f"{label} WARNING : cells of unknown area, not in the area above : {cells}")
            else:
                cells = ", ".join(f"{resource} {count:g}" for resource, count in result["cells"].items())
                if result["fmax_mhz"] is None:
                    print(f"{label} {cells}, no Fmax ({args.ecp5_target})")
                else:
                    seeds = " ".join("-" if fmax is None else f"{fmax:g}" for fmax in result["seed_fmax_mhz"].values())
                    print(f"{label} {cells}, {fmax_text(result['fmax_mhz'])} ({args.ecp5_target}, best of {len(result['seed_fmax_mhz'])} seeds : {seeds})")
    print(f"yosys_synth : PASS (reports {top}_syn.json, {top}_asic.log, {top}_ecp5.log)")

#--------------------------------------------
#--------------------------------------------
if __name__ == "__main__":
    main()
