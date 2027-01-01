-------------------------------------------------------------------------------
-- Title      : csr_reg
-- Project    : regtool
-------------------------------------------------------------------------------
-- File       : csr_reg.vhd
-- Author     : Mathieu Rosiere
-- Company    : 
-- Created    : 2025-02-09
-- Platform   : 
-- Standard   : VHDL'93/02
-------------------------------------------------------------------------------
-- Description:
--  Macro from https://opentitan.org/book/util/reggen/index.html
--  Wait states (RD_WAIT_STATE, WR_WAIT_STATE) : a software access lasts
--  1+<N> cycles, held by the bus while sw_rbusy_o / sw_wbusy_o = '1'.
--  The write is done once, in the first cycle of the access (hw_sw_we_o
--  the cycle after it, during the access if WR_WAIT_STATE > 0) ; the read
--  data and the read side effects are those of the last cycle (hw_sw_re_o
--  the cycle after the access).
--  Priority (PRIORITY) when the software and the hardware write in the same
--  cycle : "sw" (default, as OpenTitan) the software write wins ; "hw"
--  (MODEL "rw", "rw1c" or "rw0c" only) the hardware wins : "rw" takes
--  hw_wd_i, "rw1c" / "rw0c" take hw_wd_i as a mask of bits to set (the
--  hardware can only set) and a bit set in the cycle of a software clear
--  stays set (no event lost, for the interrupt status registers).
-------------------------------------------------------------------------------
-- Copyright (c) 2017 
-------------------------------------------------------------------------------
-- Revisions  :
-- Date        Version  Author   Description
-- 2025-02-09  1.0      mrosiere Created
-- 2026-10-05  1.1      mrosiere Add "wo" model (same storage as "rw",
--                               software read data masked by regtool)
-- 2026-11-16  1.2      mrosiere Add RD_WAIT_STATE / WR_WAIT_STATE (thermometer
--                               shift register per direction)
-- 2026-12-04  1.3      mrosiere Add PRIORITY ("sw" / "hw")
-- 2027-01-01  1.4      mrosiere busy of the wait states does not depend on
--                               sw_we_i / sw_re_i
-------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity csr_reg is
  
  generic (
    WIDTH         : positive := 1;                      -- Register Width
    INIT          : std_logic_vector;                   -- Reset
    MODEL         : string;                             -- "ro", "rw", "wo", "rw1c", "rw0c", "rw1s", "rw0s", "rsw1c", "rcw1s", "rsw0c"
    RD_WAIT_STATE : natural  := 0;                      -- Software read  : wait states (access of 1+RD_WAIT_STATE cycles)
    WR_WAIT_STATE : natural  := 0;                      -- Software write : wait states (access of 1+WR_WAIT_STATE cycles)
    PRIORITY      : string   := "sw"                    -- Same cycle write : "sw" the software wins, "hw" the hardware wins ("rw", "rw1c", "rw0c")
                              
    ); 

  port (
    -- Clock & Reset
    clk_i         : in  std_logic;                            -- Clock
    arst_b_i      : in  std_logic;                            -- Asynchronous Reset active low
    -- Software Side
    sw_wd_i       : in  std_logic_vector(WIDTH-1 downto 0);  -- Software Side Write Data
    sw_rd_o       : out std_logic_vector(WIDTH-1 downto 0);  -- Software Side Read  Data
    sw_we_i       : in  std_logic;                           -- Software Side Write Enable
    sw_re_i       : in  std_logic;                           -- Software Side Read  Enable
    sw_rbusy_o    : out std_logic;                           -- Software Side Read  Busy
    sw_wbusy_o    : out std_logic;                           -- Software Side Write Busy
    -- Hardware Side
    hw_wd_i       : in  std_logic_vector(WIDTH-1 downto 0);  -- Hardware Side Write Data
    hw_rd_o       : out std_logic_vector(WIDTH-1 downto 0);  -- Hardware Side Read  Data
    hw_we_i       : in  std_logic;                           -- Hardware Side Write Enable
    hw_sw_re_o    : out std_logic;                           -- Hardware Side CSR was Read
    hw_sw_we_o    : out std_logic                            -- Hardware Side CSR was Write
    );
end entity csr_reg;

architecture rtl of csr_reg is

  signal q_r       : std_logic_vector(WIDTH-1 downto 0);
  signal q_sw_we_r : std_logic;
  signal q_sw_re_r : std_logic;
  signal q_r_next  : std_logic_vector(WIDTH-1 downto 0);
  signal d_hw      : std_logic_vector(WIDTH-1 downto 0);
  signal d_sw      : std_logic_vector(WIDTH-1 downto 0);
  signal d_rd      : std_logic_vector(WIDTH-1 downto 0);
  signal wr_first  : std_logic;                         -- Software write, first cycle of the access
  signal rd_last   : std_logic;                         -- Software read , last  cycle of the access
  
begin  -- architecture rtl

  assert PRIORITY = "sw" or (PRIORITY = "hw" and (MODEL = "rw" or MODEL = "rw1c" or MODEL = "rw0c"))
    report "csr_reg : PRIORITY must be sw, or hw with the MODEL rw, rw1c or rw0c"
    severity failure;

  -- Wait states : the bus holds sw_we_i / sw_re_i while busy = '1'.
  -- One thermometer shift register per direction : bit i = '1' when the
  -- cycle i of the access is done. It is cleared after the last cycle
  -- (back to back accesses) or when the access is aborted.
  -- busy comes from this register only (no path from the bus to its ready) :
  -- it is also '1' out of an access, where the bus ignores it.
  -- WAIT_STATE = 0 : no register, no busy.
  gen_wr_wait: if WR_WAIT_STATE > 0
  generate
    signal wsr_r : std_logic_vector(WR_WAIT_STATE-1 downto 0); -- Software write, cycles of the access done
  begin
    process (clk_i, arst_b_i) is
    begin  -- process
      if arst_b_i = '0' then              -- asynchronous reset (active low)
        wsr_r <= (others => '0');
      elsif clk_i'event and clk_i = '1' then  -- rising clock edge
        if sw_we_i = '1' and wsr_r(WR_WAIT_STATE-1) = '0' then
          wsr_r <= wsr_r(WR_WAIT_STATE-2 downto 0) & '1';   -- WR_WAIT_STATE = 1 : "1"
        else
          wsr_r <= (others => '0');
        end if;
      end if;
    end process;

    wr_first   <= sw_we_i and not wsr_r(0);
    sw_wbusy_o <= not wsr_r(WR_WAIT_STATE-1);
  end generate gen_wr_wait;

  gen_wr_wait_b: if WR_WAIT_STATE = 0
  generate
    wr_first   <= sw_we_i;
    sw_wbusy_o <= '0';
  end generate gen_wr_wait_b;

  gen_rd_wait: if RD_WAIT_STATE > 0
  generate
    signal rsr_r : std_logic_vector(RD_WAIT_STATE-1 downto 0); -- Software read, cycles of the access done
  begin
    process (clk_i, arst_b_i) is
    begin  -- process
      if arst_b_i = '0' then              -- asynchronous reset (active low)
        rsr_r <= (others => '0');
      elsif clk_i'event and clk_i = '1' then  -- rising clock edge
        if sw_re_i = '1' and rsr_r(RD_WAIT_STATE-1) = '0' then
          rsr_r <= rsr_r(RD_WAIT_STATE-2 downto 0) & '1';   -- RD_WAIT_STATE = 1 : "1"
        else
          rsr_r <= (others => '0');
        end if;
      end if;
    end process;

    rd_last    <= sw_re_i and     rsr_r(RD_WAIT_STATE-1);
    sw_rbusy_o <= not rsr_r(RD_WAIT_STATE-1);
  end generate gen_rd_wait;

  gen_rd_wait_b: if RD_WAIT_STATE = 0
  generate
    rd_last    <= sw_re_i;
    sw_rbusy_o <= '0';
  end generate gen_rd_wait_b;

  gen_ro: if MODEL="ro" 
  generate
    q_r_next <= hw_wd_i         when hw_we_i = '1' else
                q_r;
  end generate gen_ro;

  gen_rw: if MODEL="rw" and PRIORITY="sw"
  generate
    q_r_next <= sw_wd_i         when wr_first = '1' else
                hw_wd_i         when hw_we_i  = '1' else
                q_r;
  end generate gen_rw;

  -- Hardware priority : the hardware write wins
  gen_rw_hw: if MODEL="rw" and PRIORITY="hw"
  generate
    q_r_next <= hw_wd_i         when hw_we_i  = '1' else
                sw_wd_i         when wr_first = '1' else
                q_r;
  end generate gen_rw_hw;

  -- Write only : the register stores the software writes like "rw";
  -- regtool does not connect sw_rd_o to the read data bus (reads return 0)
  gen_wo: if MODEL="wo" 
  generate
    q_r_next <= sw_wd_i         when wr_first = '1' else
                hw_wd_i         when hw_we_i  = '1' else
                q_r;
  end generate gen_wo;

  gen_rw1c: if MODEL="rw1c" and PRIORITY="sw"
  generate
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                q_r;
    d_sw     <= not sw_wd_i     when wr_first = '1' else
                (others => '1');
    
    q_r_next <= d_hw and d_sw;
  end generate gen_rw1c;

  -- Hardware priority : hw_wd_i is a mask of bits to set, a set wins over
  -- the software clear of the same cycle
  gen_rw1c_hw: if MODEL="rw1c" and PRIORITY="hw"
  generate
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                (others => '0');
    d_sw     <= not sw_wd_i     when wr_first = '1' else
                (others => '1');
    
    q_r_next <= (q_r and d_sw) or d_hw;
  end generate gen_rw1c_hw;

  gen_rw0c: if MODEL="rw0c" and PRIORITY="sw"
  generate
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                q_r;
    d_sw     <= sw_wd_i         when wr_first = '1' else
                (others => '1');
    
    q_r_next <= d_hw and d_sw;
  end generate gen_rw0c;

  -- Hardware priority : as "rw1c" with a software clear by writing 0
  gen_rw0c_hw: if MODEL="rw0c" and PRIORITY="hw"
  generate
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                (others => '0');
    d_sw     <= sw_wd_i         when wr_first = '1' else
                (others => '1');
    
    q_r_next <= (q_r and d_sw) or d_hw;
  end generate gen_rw0c_hw;

  gen_rw1s: if MODEL="rw1s" 
  generate
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                q_r;
    d_sw     <= sw_wd_i         when wr_first = '1' else
                (others => '0');
    
    q_r_next <= d_hw or d_sw;
  end generate gen_rw1s;

  gen_rw0s: if MODEL="rw0s" 
  generate
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                q_r;
    d_sw     <= not sw_wd_i     when wr_first = '1' else
                (others => '0');
    
    q_r_next <= d_hw or d_sw;
  end generate gen_rw0s;

  gen_rsw1c: if MODEL="rsw1c" 
  generate
    -- Hardware Write, then
    -- Software Read  (set the bits read at 0, even if hw_we_i = '1'), then
    -- Software Write (clear)

    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                q_r;
    d_rd     <= not q_r         when rd_last = '1' else
                (others => '0');
    d_sw     <= not sw_wd_i     when wr_first = '1' else
                (others => '1');
    
    q_r_next <= (d_hw or d_rd) and d_sw;
  end generate gen_rsw1c;

  gen_rcw1s: if MODEL="rcw1s" 
  generate
    -- Hardware Write, then
    -- Software Read  (clear the bits read at 1, even if hw_we_i = '1' :
    --                 a bit set by the hardware during the read is kept), then
    -- Software Write (set)
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                q_r;
    d_rd     <= not q_r         when rd_last = '1' else
                (others => '1');
    d_sw     <= sw_wd_i         when wr_first = '1' else
                (others => '0');
    
    q_r_next <= (d_hw and d_rd) or d_sw;
  end generate gen_rcw1s;

  gen_rsw0c: if MODEL="rsw0c" 
  generate
    -- Hardware Write, then
    -- Software Read  (set the bits read at 0, even if hw_we_i = '1'), then
    -- Software Write (clear)
    d_hw     <= hw_wd_i         when hw_we_i = '1' else
                q_r;
    d_rd     <= not q_r         when rd_last = '1' else
                (others => '0');
    d_sw     <= sw_wd_i         when wr_first = '1' else
                (others => '1');
    
    q_r_next <= (d_hw or d_rd) and d_sw;
  end generate gen_rsw0c;

process (clk_i, arst_b_i) is
  begin  -- process
    if arst_b_i = '0' then              -- asynchronous reset (active low)
      q_r       <= INIT;
      q_sw_we_r <= '0';
      q_sw_re_r <= '0';
    elsif clk_i'event and clk_i = '1' then  -- rising clock edge
      q_r       <= q_r_next;
      q_sw_we_r <= wr_first;
      q_sw_re_r <= rd_last;
    end if;
  end process;

  hw_sw_re_o <= q_sw_re_r;
  hw_sw_we_o <= q_sw_we_r;
  hw_rd_o    <= q_r      ;
  sw_rd_o    <= q_r      ;
  
end architecture rtl;
