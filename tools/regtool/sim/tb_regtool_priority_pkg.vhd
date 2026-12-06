-------------------------------------------------------------------------------
-- Title      : tb_regtool_priority_pkg
-- Project    : regtool
-------------------------------------------------------------------------------
-- File       : tb_regtool_priority_pkg.vhd
-- Author     : Mathieu Rosiere
-- Company    :
-- Created    : 2026-12-04
-- Platform   :
-- Standard   : VHDL'08
-------------------------------------------------------------------------------
-- Description:
--  Scenario priority of the regtool testbenches (tb_regtool_<interface>),
--  from reset : a software write and a one cycle hardware write of the same
--  register, the hardware pulse swept from 0 to C_DELAY_MAX cycles after
--  the request, the software access C_WRITE_DELAY cycles after it. The
--  value read back depends on the
--  order of the two writes, measured by the monitors of tb_regtool_hw :
--  pulse before, in the same cycle as, or after the software write.
--  - irq    (rw1c, priority sw) : the clear wins, the event of the same
--                                 cycle is lost ;
--  - irqhw  (rw1c, priority hw) : the set wins ;
--  - irq0hw (rw0c, priority hw) : the set wins ;
--  - datahw (rw  , priority hw) : the hardware value wins.
--  Each of the three orders is reached at least once per register.
-------------------------------------------------------------------------------
-- Copyright (c) 2026
-------------------------------------------------------------------------------
-- Revisions  :
-- Date        Version  Author   Description
-- 2026-12-04  1.0      mrosiere Created
-------------------------------------------------------------------------------

library ieee;
use     ieee.std_logic_1164.all;
use     ieee.numeric_std.all;

library uvvm_util;
context uvvm_util.uvvm_util_context;

library asylum;
use     asylum.tbcsr_csr_pkg.all;
use     asylum.tb_regtool_bfm_pkg.all;

package tb_regtool_priority_pkg is

  -- Same cycle software and hardware writes : software and hardware priority
  procedure run
    (signal   clk      : in    std_logic
    ;signal   bus_if   : inout t_tb_bus_if
    ;constant config   : in    t_tb_bus_config
    ;signal   sw2hw    : in    tbcsr_sw2hw_t
    ;signal   hw_ctrl  : inout t_tb_hw_ctrl
    ;signal   hw_mon   : in    t_tb_hw_mon
    );

end package tb_regtool_priority_pkg;

package body tb_regtool_priority_pkg is

  -- Hardware pulse from 0 to C_DELAY_MAX cycles after the request, software
  -- access C_WRITE_DELAY cycles after it : pulses before, in the cycle of and
  -- after the software write, for every interface
  constant C_DELAY_MAX   : natural := 15;
  constant C_WRITE_DELAY : natural := 3;

  -----------------------------------------------------------------------------
  -- Sweep of the hardware pulse of reg around the software write of
  -- sw_data ; the value read back is exp_before, exp_same or exp_after ;
  -- clean_data clears the register after each check
  -----------------------------------------------------------------------------
  procedure sweep
    (constant name       : in    string
    ;constant reg        : in    natural
    ;constant addr       : in    unsigned
    ;constant sw_data    : in    std_logic_vector
    ;constant exp_before : in    std_logic_vector
    ;constant exp_same   : in    std_logic_vector
    ;constant exp_after  : in    std_logic_vector
    ;constant clean_data : in    std_logic_vector
    ;signal   clk        : in    std_logic
    ;signal   bus_if     : inout t_tb_bus_if
    ;constant config     : in    t_tb_bus_config
    ;signal   hw_ctrl    : inout t_tb_hw_ctrl
    ;signal   hw_mon     : in    t_tb_hw_mon
    ) is
    variable v_order  : integer;                          -- Pulse cycle - write cycle (16 bits, wrap safe)
    variable v_before : natural := 0;
    variable v_same   : natural := 0;
    variable v_after  : natural := 0;
  begin
    for delay in 0 to C_DELAY_MAX loop
      hw_ctrl.pulse_reg   <= reg;
      hw_ctrl.pulse_delay <= delay;
      hw_ctrl.pulse       <= not hw_ctrl.pulse;
      wait_num_rising_edge(clk, C_WRITE_DELAY);
      tb_write(addr, sw_data, name & " : write, pulse " & to_string(delay) & " cycles later", clk, bus_if, config);
      wait_num_rising_edge(clk, C_DELAY_MAX + 2);         -- The pulse is done

      v_order := to_integer(signed(hw_mon.pulse_cyc - hw_mon.write_cyc));
      if    v_order < 0
      then
        v_before := v_before + 1;
        tb_check(addr, exp_before, name & " : pulse before the write"         , clk, bus_if, config);
      elsif v_order = 0
      then
        v_same   := v_same   + 1;
        tb_check(addr, exp_same  , name & " : pulse in the cycle of the write", clk, bus_if, config);
      else
        v_after  := v_after  + 1;
        tb_check(addr, exp_after , name & " : pulse after the write"          , clk, bus_if, config);
      end if;
      tb_write(addr, clean_data, name & " : cleared", clk, bus_if, config);
    end loop;

    check_value(v_before > 0, TB_ERROR, name & " : a pulse before the write"         , C_REGTOOL_SCOPE);
    check_value(v_same   > 0, TB_ERROR, name & " : a pulse in the cycle of the write", C_REGTOOL_SCOPE);
    check_value(v_after  > 0, TB_ERROR, name & " : a pulse after the write"          , C_REGTOOL_SCOPE);
  end procedure sweep;

  procedure run
    (signal   clk      : in    std_logic
    ;signal   bus_if   : inout t_tb_bus_if
    ;constant config   : in    t_tb_bus_config
    ;signal   sw2hw    : in    tbcsr_sw2hw_t
    ;signal   hw_ctrl  : inout t_tb_hw_ctrl
    ;signal   hw_mon   : in    t_tb_hw_mon
    ) is
  begin
    tb_check(TBCSR_IRQHW , x"0000_0000", "irqhw reset value" , clk, bus_if, config);
    tb_check(TBCSR_IRQ0HW, x"0000_0000", "irq0hw reset value", clk, bus_if, config);
    tb_check(TBCSR_DATAHW, x"0000_0000", "datahw reset value", clk, bus_if, config);

    --    name                          reg             addr          sw_data      before       same         after        clean
    sweep("irq (rw1c, priority sw)"   , C_PULSE_IRQ   , TBCSR_IRQ   , x"0000_0001", x"0000_0000", x"0000_0000", x"0000_0001", x"0000_000F", clk, bus_if, config, hw_ctrl, hw_mon);
    sweep("irqhw (rw1c, priority hw)" , C_PULSE_IRQHW , TBCSR_IRQHW , x"0000_0001", x"0000_0000", x"0000_0001", x"0000_0001", x"0000_000F", clk, bus_if, config, hw_ctrl, hw_mon);
    sweep("irq0hw (rw0c, priority hw)", C_PULSE_IRQ0HW, TBCSR_IRQ0HW, x"FFFF_FFFE", x"0000_0000", x"0000_0001", x"0000_0001", x"0000_0000", clk, bus_if, config, hw_ctrl, hw_mon);
    sweep("datahw (rw, priority hw)"  , C_PULSE_DATAHW, TBCSR_DATAHW, x"0000_005A", x"0000_005A", x"0000_00A5", x"0000_00A5", x"0000_0000", clk, bus_if, config, hw_ctrl, hw_mon);
  end procedure run;

end package body tb_regtool_priority_pkg;
