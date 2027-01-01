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
#              - STA_NETLIST : Verilog netlists written by Yosys (the
#                              toplevel, then the memories synthesized alone)
#              - STA_TOP     : toplevel of the netlist (<toplevel>_io)
#              - STA_CLOCK   : clock port (the clock of the port registers)
#              - STA_CLOCK_INT : internal clock (optional) : a net of the
#                              toplevel (instance dut of <toplevel>_io)
#              Static timing analysis before placement : ideal clock, wire
#              load model of the liberty, no input or output delay (the
#              ports of <toplevel>_io go to and come from registers, the
#              ports that are not registered are not timed). The other
#              clocks are not declared : their registers are not timed.
#              Prints the minimum period of the clock (report_clock_min_period)
#              and its critical path.
#              With an internal clock (a net of the toplevel driven by a
#              cell, e.g. the register of a clock divider) : a second clock
#              clk_int on the driver of this net ; the minimum period and
#              the critical path are the ones of clk_int (the paths between
#              the two clocks are not timed). Without such a net, or when
#              it is the clock port itself (no cell drives it) : as without
#              internal clock.
#-----------------------------------------------------------------------------
# Copyright (c) 2026
#-----------------------------------------------------------------------------
# Revisions  :
# Date        Version  Author   Description
# 2026-12-21  1.0      mrosiere Created
# 2026-12-22  1.1      mrosiere STA_CLOCK_INT : internal clock
# 2027-01-01  1.2      mrosiere STA_NETLIST : several netlists
#-----------------------------------------------------------------------------

read_liberty $::env(STA_LIBERTY)
foreach netlist $::env(STA_NETLIST) {
  read_verilog $netlist
}
link_design  $::env(STA_TOP)

# The period does not matter : the minimum period is computed from the paths
create_clock -name clk -period 10 [get_ports $::env(STA_CLOCK)]

# Internal clock : the output pin of the cell that drives the net
set clock clk
if {[info exists ::env(STA_CLOCK_INT)] && $::env(STA_CLOCK_INT) ne ""} {
  set nets [get_nets -quiet dut/$::env(STA_CLOCK_INT)]
  if {[llength $nets] == 1} {
    set drivers [get_pins -quiet -of_objects $nets -filter "direction == output"]
    if {[llength $drivers] == 1} {
      create_clock -name clk_int -period 10 $drivers
      set_clock_groups -asynchronous -group clk -group clk_int
      set clock clk_int
    }
  }
}

report_clock_min_period -clocks $clock
report_checks -path_delay max -group_path_count 1 -path_group $clock -fields {fanout} -digits 3
