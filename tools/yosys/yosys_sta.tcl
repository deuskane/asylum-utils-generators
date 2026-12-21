#-----------------------------------------------------------------------------
# Title      : Maximum frequency of an asic netlist of yosys_synth (OpenSTA)
# Project    : Asylum
#-----------------------------------------------------------------------------
# File       : yosys_sta.tcl
# Author     : mrosiere
#-----------------------------------------------------------------------------
# Description: Called by yosys_synth.mk (flow asic, syn_* targets) in the
#              fusesoc work_root : sta -no_splash -exit yosys_sta.tcl, with
#              the environment variables
#              - STA_LIBERTY : liberty file of the netlist
#              - STA_NETLIST : Verilog netlist written by Yosys
#              - STA_TOP     : toplevel of the netlist (<toplevel>_io)
#              - STA_CLOCK   : clock port (the clock of the port registers)
#              Static timing analysis before placement : ideal clock, wire
#              load model of the liberty, no input or output delay (the
#              ports of <toplevel>_io go to and come from registers, the
#              ports that are not registered are not timed). The other
#              clocks are not declared : their registers are not timed.
#              Prints the minimum period of the clock (report_clock_min_period)
#              and its critical path.
#-----------------------------------------------------------------------------
# Copyright (c) 2026
#-----------------------------------------------------------------------------
# Revisions  :
# Date        Version  Author   Description
# 2026-12-21  1.0      mrosiere Created
#-----------------------------------------------------------------------------

read_liberty $::env(STA_LIBERTY)
read_verilog $::env(STA_NETLIST)
link_design  $::env(STA_TOP)

# The period does not matter : the minimum period is computed from the paths
create_clock -name clk -period 10 [get_ports $::env(STA_CLOCK)]

report_clock_min_period -clocks clk
report_checks -path_delay max -group_path_count 1 -fields {fanout} -digits 3
