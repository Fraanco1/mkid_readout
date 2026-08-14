-- Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
-- --------------------------------------------------------------------------------
-- Tool Version: Vivado v.2020.1 (lin64) Build 2902540 Wed May 27 19:54:35 MDT 2020
-- Date        : Fri Aug 14 17:35:18 2026
-- Host        : francoborg running 64-bit Debian GNU/Linux 12 (bookworm)
-- Command     : write_vhdl -force -mode funcsim -rename_top decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix -prefix
--               decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_ mkid_bd_dac_oddr_0_0_sim_netlist.vhdl
-- Design      : mkid_bd_dac_oddr_0_0
-- Purpose     : This VHDL netlist is a functional simulation representation of the design and should not be modified or
--               synthesized. This netlist cannot be used for SDF annotated simulation.
-- Device      : xc7z010clg400-1
-- --------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
library UNISIM;
use UNISIM.VCOMPONENTS.ALL;
entity decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_dac_oddr is
  port (
    dac_clk_o : out STD_LOGIC;
    dac_wrt_o : out STD_LOGIC;
    dac_sel_o : out STD_LOGIC;
    dac_rst_o : out STD_LOGIC;
    dac_dat_o : out STD_LOGIC_VECTOR ( 13 downto 0 );
    clk_250p : in STD_LOGIC;
    clk_250 : in STD_LOGIC;
    clk : in STD_LOGIC;
    q_in : in STD_LOGIC_VECTOR ( 13 downto 0 );
    i_in : in STD_LOGIC_VECTOR ( 13 downto 0 );
    rst_n : in STD_LOGIC
  );
end decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_dac_oddr;

architecture STRUCTURE of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_dac_oddr is
  signal rst : STD_LOGIC;
  signal \NLW_g_dat[0].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[10].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[11].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[12].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[13].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[1].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[2].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[3].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[4].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[5].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[6].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[7].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[8].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal \NLW_g_dat[9].u_dat_S_UNCONNECTED\ : STD_LOGIC;
  signal NLW_u_clk_R_UNCONNECTED : STD_LOGIC;
  signal NLW_u_clk_S_UNCONNECTED : STD_LOGIC;
  signal NLW_u_rst_R_UNCONNECTED : STD_LOGIC;
  signal NLW_u_rst_S_UNCONNECTED : STD_LOGIC;
  signal NLW_u_sel_S_UNCONNECTED : STD_LOGIC;
  signal NLW_u_wrt_R_UNCONNECTED : STD_LOGIC;
  signal NLW_u_wrt_S_UNCONNECTED : STD_LOGIC;
  attribute BOX_TYPE : string;
  attribute BOX_TYPE of \g_dat[0].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED : string;
  attribute OPT_MODIFIED of \g_dat[0].u_dat\ : label is "MLO";
  attribute \__SRVAL\ : string;
  attribute \__SRVAL\ of \g_dat[0].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[10].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[10].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[10].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[11].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[11].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[11].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[12].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[12].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[12].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[13].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[13].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[13].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[1].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[1].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[1].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[2].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[2].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[2].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[3].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[3].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[3].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[4].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[4].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[4].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[5].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[5].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[5].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[6].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[6].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[6].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[7].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[7].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[7].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[8].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[8].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[8].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of \g_dat[9].u_dat\ : label is "PRIMITIVE";
  attribute OPT_MODIFIED of \g_dat[9].u_dat\ : label is "MLO";
  attribute \__SRVAL\ of \g_dat[9].u_dat\ : label is "FALSE";
  attribute BOX_TYPE of u_clk : label is "PRIMITIVE";
  attribute OPT_MODIFIED of u_clk : label is "MLO";
  attribute \__SRVAL\ of u_clk : label is "TRUE";
  attribute BOX_TYPE of u_rst : label is "PRIMITIVE";
  attribute OPT_MODIFIED of u_rst : label is "MLO";
  attribute \__SRVAL\ of u_rst : label is "TRUE";
  attribute BOX_TYPE of u_sel : label is "PRIMITIVE";
  attribute OPT_MODIFIED of u_sel : label is "MLO";
  attribute \__SRVAL\ of u_sel : label is "FALSE";
  attribute BOX_TYPE of u_wrt : label is "PRIMITIVE";
  attribute OPT_MODIFIED of u_wrt : label is "MLO";
  attribute \__SRVAL\ of u_wrt : label is "TRUE";
begin
\g_dat[0].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(0),
      D2 => i_in(0),
      Q => dac_dat_o(0),
      R => rst,
      S => \NLW_g_dat[0].u_dat_S_UNCONNECTED\
    );
\g_dat[10].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(10),
      D2 => i_in(10),
      Q => dac_dat_o(10),
      R => rst,
      S => \NLW_g_dat[10].u_dat_S_UNCONNECTED\
    );
\g_dat[11].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(11),
      D2 => i_in(11),
      Q => dac_dat_o(11),
      R => rst,
      S => \NLW_g_dat[11].u_dat_S_UNCONNECTED\
    );
\g_dat[12].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(12),
      D2 => i_in(12),
      Q => dac_dat_o(12),
      R => rst,
      S => \NLW_g_dat[12].u_dat_S_UNCONNECTED\
    );
\g_dat[13].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(13),
      D2 => i_in(13),
      Q => dac_dat_o(13),
      R => rst,
      S => \NLW_g_dat[13].u_dat_S_UNCONNECTED\
    );
\g_dat[13].u_dat_i_1\: unisim.vcomponents.LUT1
    generic map(
      INIT => X"1"
    )
        port map (
      I0 => rst_n,
      O => rst
    );
\g_dat[1].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(1),
      D2 => i_in(1),
      Q => dac_dat_o(1),
      R => rst,
      S => \NLW_g_dat[1].u_dat_S_UNCONNECTED\
    );
\g_dat[2].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(2),
      D2 => i_in(2),
      Q => dac_dat_o(2),
      R => rst,
      S => \NLW_g_dat[2].u_dat_S_UNCONNECTED\
    );
\g_dat[3].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(3),
      D2 => i_in(3),
      Q => dac_dat_o(3),
      R => rst,
      S => \NLW_g_dat[3].u_dat_S_UNCONNECTED\
    );
\g_dat[4].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(4),
      D2 => i_in(4),
      Q => dac_dat_o(4),
      R => rst,
      S => \NLW_g_dat[4].u_dat_S_UNCONNECTED\
    );
\g_dat[5].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(5),
      D2 => i_in(5),
      Q => dac_dat_o(5),
      R => rst,
      S => \NLW_g_dat[5].u_dat_S_UNCONNECTED\
    );
\g_dat[6].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(6),
      D2 => i_in(6),
      Q => dac_dat_o(6),
      R => rst,
      S => \NLW_g_dat[6].u_dat_S_UNCONNECTED\
    );
\g_dat[7].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(7),
      D2 => i_in(7),
      Q => dac_dat_o(7),
      R => rst,
      S => \NLW_g_dat[7].u_dat_S_UNCONNECTED\
    );
\g_dat[8].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(8),
      D2 => i_in(8),
      Q => dac_dat_o(8),
      R => rst,
      S => \NLW_g_dat[8].u_dat_S_UNCONNECTED\
    );
\g_dat[9].u_dat\: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => q_in(9),
      D2 => i_in(9),
      Q => dac_dat_o(9),
      R => rst,
      S => \NLW_g_dat[9].u_dat_S_UNCONNECTED\
    );
u_clk: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk_250p,
      CE => '1',
      D1 => '0',
      D2 => '1',
      Q => dac_clk_o,
      R => NLW_u_clk_R_UNCONNECTED,
      S => NLW_u_clk_S_UNCONNECTED
    );
u_rst: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '1',
      IS_D2_INVERTED => '1',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => rst_n,
      D2 => rst_n,
      Q => dac_rst_o,
      R => NLW_u_rst_R_UNCONNECTED,
      S => NLW_u_rst_S_UNCONNECTED
    );
u_sel: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk,
      CE => '1',
      D1 => '1',
      D2 => '0',
      Q => dac_sel_o,
      R => rst,
      S => NLW_u_sel_S_UNCONNECTED
    );
u_wrt: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => clk_250,
      CE => '1',
      D1 => '0',
      D2 => '1',
      Q => dac_wrt_o,
      R => NLW_u_wrt_R_UNCONNECTED,
      S => NLW_u_wrt_S_UNCONNECTED
    );
end STRUCTURE;
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
library UNISIM;
use UNISIM.VCOMPONENTS.ALL;
entity decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix is
  port (
    clk : in STD_LOGIC;
    clk_250 : in STD_LOGIC;
    clk_250p : in STD_LOGIC;
    rst_n : in STD_LOGIC;
    i_in : in STD_LOGIC_VECTOR ( 13 downto 0 );
    q_in : in STD_LOGIC_VECTOR ( 13 downto 0 );
    dac_dat_o : out STD_LOGIC_VECTOR ( 13 downto 0 );
    dac_clk_o : out STD_LOGIC;
    dac_wrt_o : out STD_LOGIC;
    dac_sel_o : out STD_LOGIC;
    dac_rst_o : out STD_LOGIC
  );
  attribute NotValidForBitStream : boolean;
  attribute NotValidForBitStream of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is true;
  attribute CHECK_LICENSE_TYPE : string;
  attribute CHECK_LICENSE_TYPE of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "mkid_bd_dac_oddr_0_0,dac_oddr,{}";
  attribute downgradeipidentifiedwarnings : string;
  attribute downgradeipidentifiedwarnings of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "yes";
  attribute ip_definition_source : string;
  attribute ip_definition_source of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "module_ref";
  attribute x_core_info : string;
  attribute x_core_info of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "dac_oddr,Vivado 2020.1";
end decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix;

architecture STRUCTURE of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix is
  attribute x_interface_info : string;
  attribute x_interface_info of clk : signal is "xilinx.com:signal:clock:1.0 clk CLK";
  attribute x_interface_parameter : string;
  attribute x_interface_parameter of clk : signal is "FREQ_HZ 125000000, ASSOCIATED_RESET rst_n";
  attribute x_interface_info of clk_250 : signal is "xilinx.com:signal:clock:1.0 clk_250 CLK";
  attribute x_interface_parameter of clk_250 : signal is "FREQ_HZ 250000000";
  attribute x_interface_info of clk_250p : signal is "xilinx.com:signal:clock:1.0 clk_250p CLK";
  attribute x_interface_parameter of clk_250p : signal is "FREQ_HZ 250000000";
  attribute x_interface_info of rst_n : signal is "xilinx.com:signal:reset:1.0 rst_n RST";
  attribute x_interface_parameter of rst_n : signal is "XIL_INTERFACENAME rst_n, POLARITY ACTIVE_LOW, INSERT_VIP 0";
begin
U0: entity work.decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_dac_oddr
     port map (
      clk => clk,
      clk_250 => clk_250,
      clk_250p => clk_250p,
      dac_clk_o => dac_clk_o,
      dac_dat_o(13 downto 0) => dac_dat_o(13 downto 0),
      dac_rst_o => dac_rst_o,
      dac_sel_o => dac_sel_o,
      dac_wrt_o => dac_wrt_o,
      i_in(13 downto 0) => i_in(13 downto 0),
      q_in(13 downto 0) => q_in(13 downto 0),
      rst_n => rst_n
    );
end STRUCTURE;
