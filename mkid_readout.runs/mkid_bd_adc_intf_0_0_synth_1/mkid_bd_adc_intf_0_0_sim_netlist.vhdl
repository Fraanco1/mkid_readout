-- Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
-- --------------------------------------------------------------------------------
-- Tool Version: Vivado v.2020.1 (lin64) Build 2902540 Wed May 27 19:54:35 MDT 2020
-- Date        : Fri Aug 14 17:35:19 2026
-- Host        : francoborg running 64-bit Debian GNU/Linux 12 (bookworm)
-- Command     : write_vhdl -force -mode funcsim -rename_top decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix -prefix
--               decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_ mkid_bd_adc_intf_0_0_sim_netlist.vhdl
-- Design      : mkid_bd_adc_intf_0_0
-- Purpose     : This VHDL netlist is a functional simulation representation of the design and should not be modified or
--               synthesized. This netlist cannot be used for SDF annotated simulation.
-- Device      : xc7z010clg400-1
-- --------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
library UNISIM;
use UNISIM.VCOMPONENTS.ALL;
entity decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_adc_intf is
  port (
    adc_clk_o : out STD_LOGIC_VECTOR ( 1 downto 0 );
    adc_i : out STD_LOGIC_VECTOR ( 13 downto 0 );
    adc_q : out STD_LOGIC_VECTOR ( 13 downto 0 );
    adc_clk_p : in STD_LOGIC;
    adc_clk_n : in STD_LOGIC;
    fclk : in STD_LOGIC;
    adc_dat_a : in STD_LOGIC_VECTOR ( 13 downto 0 );
    adc_dat_b : in STD_LOGIC_VECTOR ( 13 downto 0 )
  );
end decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_adc_intf;

architecture STRUCTURE of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_adc_intf is
  signal adc_dat_a_iob : STD_LOGIC_VECTOR ( 13 downto 0 );
  signal adc_dat_b_iob : STD_LOGIC_VECTOR ( 13 downto 0 );
  signal NLW_ibufds_adc_clk_O_UNCONNECTED : STD_LOGIC;
  signal NLW_oddr_clk_n_R_UNCONNECTED : STD_LOGIC;
  signal NLW_oddr_clk_n_S_UNCONNECTED : STD_LOGIC;
  signal NLW_oddr_clk_p_R_UNCONNECTED : STD_LOGIC;
  signal NLW_oddr_clk_p_S_UNCONNECTED : STD_LOGIC;
  attribute IOB : string;
  attribute IOB of \adc_dat_a_iob_reg[0]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[10]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[11]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[12]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[13]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[1]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[2]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[3]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[4]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[5]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[6]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[7]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[8]\ : label is "TRUE";
  attribute IOB of \adc_dat_a_iob_reg[9]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[0]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[10]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[11]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[12]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[13]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[1]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[2]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[3]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[4]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[5]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[6]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[7]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[8]\ : label is "TRUE";
  attribute IOB of \adc_dat_b_iob_reg[9]\ : label is "TRUE";
  attribute BOX_TYPE : string;
  attribute BOX_TYPE of ibufds_adc_clk : label is "PRIMITIVE";
  attribute CAPACITANCE : string;
  attribute CAPACITANCE of ibufds_adc_clk : label is "DONT_CARE";
  attribute DONT_TOUCH : boolean;
  attribute DONT_TOUCH of ibufds_adc_clk : label is std.standard.true;
  attribute IBUF_DELAY_VALUE : string;
  attribute IBUF_DELAY_VALUE of ibufds_adc_clk : label is "0";
  attribute IFD_DELAY_VALUE : string;
  attribute IFD_DELAY_VALUE of ibufds_adc_clk : label is "AUTO";
  attribute BOX_TYPE of oddr_clk_n : label is "PRIMITIVE";
  attribute OPT_MODIFIED : string;
  attribute OPT_MODIFIED of oddr_clk_n : label is "MLO";
  attribute \__SRVAL\ : string;
  attribute \__SRVAL\ of oddr_clk_n : label is "TRUE";
  attribute BOX_TYPE of oddr_clk_p : label is "PRIMITIVE";
  attribute OPT_MODIFIED of oddr_clk_p : label is "MLO";
  attribute \__SRVAL\ of oddr_clk_p : label is "TRUE";
begin
\adc_dat_a_iob_reg[0]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(0),
      Q => adc_dat_a_iob(0),
      R => '0'
    );
\adc_dat_a_iob_reg[10]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(10),
      Q => adc_dat_a_iob(10),
      R => '0'
    );
\adc_dat_a_iob_reg[11]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(11),
      Q => adc_dat_a_iob(11),
      R => '0'
    );
\adc_dat_a_iob_reg[12]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(12),
      Q => adc_dat_a_iob(12),
      R => '0'
    );
\adc_dat_a_iob_reg[13]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(13),
      Q => adc_dat_a_iob(13),
      R => '0'
    );
\adc_dat_a_iob_reg[1]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(1),
      Q => adc_dat_a_iob(1),
      R => '0'
    );
\adc_dat_a_iob_reg[2]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(2),
      Q => adc_dat_a_iob(2),
      R => '0'
    );
\adc_dat_a_iob_reg[3]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(3),
      Q => adc_dat_a_iob(3),
      R => '0'
    );
\adc_dat_a_iob_reg[4]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(4),
      Q => adc_dat_a_iob(4),
      R => '0'
    );
\adc_dat_a_iob_reg[5]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(5),
      Q => adc_dat_a_iob(5),
      R => '0'
    );
\adc_dat_a_iob_reg[6]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(6),
      Q => adc_dat_a_iob(6),
      R => '0'
    );
\adc_dat_a_iob_reg[7]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(7),
      Q => adc_dat_a_iob(7),
      R => '0'
    );
\adc_dat_a_iob_reg[8]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(8),
      Q => adc_dat_a_iob(8),
      R => '0'
    );
\adc_dat_a_iob_reg[9]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a(9),
      Q => adc_dat_a_iob(9),
      R => '0'
    );
\adc_dat_b_iob_reg[0]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(0),
      Q => adc_dat_b_iob(0),
      R => '0'
    );
\adc_dat_b_iob_reg[10]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(10),
      Q => adc_dat_b_iob(10),
      R => '0'
    );
\adc_dat_b_iob_reg[11]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(11),
      Q => adc_dat_b_iob(11),
      R => '0'
    );
\adc_dat_b_iob_reg[12]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(12),
      Q => adc_dat_b_iob(12),
      R => '0'
    );
\adc_dat_b_iob_reg[13]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(13),
      Q => adc_dat_b_iob(13),
      R => '0'
    );
\adc_dat_b_iob_reg[1]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(1),
      Q => adc_dat_b_iob(1),
      R => '0'
    );
\adc_dat_b_iob_reg[2]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(2),
      Q => adc_dat_b_iob(2),
      R => '0'
    );
\adc_dat_b_iob_reg[3]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(3),
      Q => adc_dat_b_iob(3),
      R => '0'
    );
\adc_dat_b_iob_reg[4]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(4),
      Q => adc_dat_b_iob(4),
      R => '0'
    );
\adc_dat_b_iob_reg[5]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(5),
      Q => adc_dat_b_iob(5),
      R => '0'
    );
\adc_dat_b_iob_reg[6]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(6),
      Q => adc_dat_b_iob(6),
      R => '0'
    );
\adc_dat_b_iob_reg[7]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(7),
      Q => adc_dat_b_iob(7),
      R => '0'
    );
\adc_dat_b_iob_reg[8]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(8),
      Q => adc_dat_b_iob(8),
      R => '0'
    );
\adc_dat_b_iob_reg[9]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b(9),
      Q => adc_dat_b_iob(9),
      R => '0'
    );
\adc_i_reg[0]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(0),
      Q => adc_i(0),
      R => '0'
    );
\adc_i_reg[10]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(10),
      Q => adc_i(10),
      R => '0'
    );
\adc_i_reg[11]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(11),
      Q => adc_i(11),
      R => '0'
    );
\adc_i_reg[12]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(12),
      Q => adc_i(12),
      R => '0'
    );
\adc_i_reg[13]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(13),
      Q => adc_i(13),
      R => '0'
    );
\adc_i_reg[1]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(1),
      Q => adc_i(1),
      R => '0'
    );
\adc_i_reg[2]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(2),
      Q => adc_i(2),
      R => '0'
    );
\adc_i_reg[3]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(3),
      Q => adc_i(3),
      R => '0'
    );
\adc_i_reg[4]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(4),
      Q => adc_i(4),
      R => '0'
    );
\adc_i_reg[5]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(5),
      Q => adc_i(5),
      R => '0'
    );
\adc_i_reg[6]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(6),
      Q => adc_i(6),
      R => '0'
    );
\adc_i_reg[7]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(7),
      Q => adc_i(7),
      R => '0'
    );
\adc_i_reg[8]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(8),
      Q => adc_i(8),
      R => '0'
    );
\adc_i_reg[9]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_a_iob(9),
      Q => adc_i(9),
      R => '0'
    );
\adc_q_reg[0]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(0),
      Q => adc_q(0),
      R => '0'
    );
\adc_q_reg[10]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(10),
      Q => adc_q(10),
      R => '0'
    );
\adc_q_reg[11]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(11),
      Q => adc_q(11),
      R => '0'
    );
\adc_q_reg[12]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(12),
      Q => adc_q(12),
      R => '0'
    );
\adc_q_reg[13]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(13),
      Q => adc_q(13),
      R => '0'
    );
\adc_q_reg[1]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(1),
      Q => adc_q(1),
      R => '0'
    );
\adc_q_reg[2]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(2),
      Q => adc_q(2),
      R => '0'
    );
\adc_q_reg[3]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(3),
      Q => adc_q(3),
      R => '0'
    );
\adc_q_reg[4]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(4),
      Q => adc_q(4),
      R => '0'
    );
\adc_q_reg[5]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(5),
      Q => adc_q(5),
      R => '0'
    );
\adc_q_reg[6]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(6),
      Q => adc_q(6),
      R => '0'
    );
\adc_q_reg[7]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(7),
      Q => adc_q(7),
      R => '0'
    );
\adc_q_reg[8]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(8),
      Q => adc_q(8),
      R => '0'
    );
\adc_q_reg[9]\: unisim.vcomponents.FDRE
     port map (
      C => fclk,
      CE => '1',
      D => adc_dat_b_iob(9),
      Q => adc_q(9),
      R => '0'
    );
ibufds_adc_clk: unisim.vcomponents.IBUFDS
     port map (
      I => adc_clk_p,
      IB => adc_clk_n,
      O => NLW_ibufds_adc_clk_O_UNCONNECTED
    );
oddr_clk_n: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => fclk,
      CE => '1',
      D1 => '0',
      D2 => '1',
      Q => adc_clk_o(1),
      R => NLW_oddr_clk_n_R_UNCONNECTED,
      S => NLW_oddr_clk_n_S_UNCONNECTED
    );
oddr_clk_p: unisim.vcomponents.ODDR
    generic map(
      DDR_CLK_EDGE => "SAME_EDGE",
      INIT => '0',
      IS_C_INVERTED => '0',
      IS_D1_INVERTED => '0',
      IS_D2_INVERTED => '0',
      SRTYPE => "SYNC"
    )
        port map (
      C => fclk,
      CE => '1',
      D1 => '1',
      D2 => '0',
      Q => adc_clk_o(0),
      R => NLW_oddr_clk_p_R_UNCONNECTED,
      S => NLW_oddr_clk_p_S_UNCONNECTED
    );
end STRUCTURE;
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
library UNISIM;
use UNISIM.VCOMPONENTS.ALL;
entity decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix is
  port (
    fclk : in STD_LOGIC;
    adc_clk_p : in STD_LOGIC;
    adc_clk_n : in STD_LOGIC;
    adc_dat_a : in STD_LOGIC_VECTOR ( 13 downto 0 );
    adc_dat_b : in STD_LOGIC_VECTOR ( 13 downto 0 );
    adc_clk_o : out STD_LOGIC_VECTOR ( 1 downto 0 );
    adc_cdcs_o : out STD_LOGIC;
    adc_i : out STD_LOGIC_VECTOR ( 13 downto 0 );
    adc_q : out STD_LOGIC_VECTOR ( 13 downto 0 )
  );
  attribute NotValidForBitStream : boolean;
  attribute NotValidForBitStream of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is true;
  attribute CHECK_LICENSE_TYPE : string;
  attribute CHECK_LICENSE_TYPE of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "mkid_bd_adc_intf_0_0,adc_intf,{}";
  attribute downgradeipidentifiedwarnings : string;
  attribute downgradeipidentifiedwarnings of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "yes";
  attribute ip_definition_source : string;
  attribute ip_definition_source of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "module_ref";
  attribute x_core_info : string;
  attribute x_core_info of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix : entity is "adc_intf,Vivado 2020.1";
end decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix;

architecture STRUCTURE of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix is
  signal \<const1>\ : STD_LOGIC;
  attribute x_interface_info : string;
  attribute x_interface_info of adc_clk_n : signal is "xilinx.com:signal:clock:1.0 adc_clk_n CLK";
  attribute x_interface_parameter : string;
  attribute x_interface_parameter of adc_clk_n : signal is "XIL_INTERFACENAME adc_clk_n, FREQ_HZ 100000000, FREQ_TOLERANCE_HZ 0, PHASE 0.000, INSERT_VIP 0";
  attribute x_interface_info of adc_clk_p : signal is "xilinx.com:signal:clock:1.0 adc_clk_p CLK";
  attribute x_interface_parameter of adc_clk_p : signal is "XIL_INTERFACENAME adc_clk_p, FREQ_HZ 100000000, FREQ_TOLERANCE_HZ 0, PHASE 0.000, INSERT_VIP 0";
begin
  adc_cdcs_o <= \<const1>\;
U0: entity work.decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_adc_intf
     port map (
      adc_clk_n => adc_clk_n,
      adc_clk_o(1 downto 0) => adc_clk_o(1 downto 0),
      adc_clk_p => adc_clk_p,
      adc_dat_a(13 downto 0) => adc_dat_a(13 downto 0),
      adc_dat_b(13 downto 0) => adc_dat_b(13 downto 0),
      adc_i(13 downto 0) => adc_i(13 downto 0),
      adc_q(13 downto 0) => adc_q(13 downto 0),
      fclk => fclk
    );
VCC: unisim.vcomponents.VCC
     port map (
      P => \<const1>\
    );
end STRUCTURE;
