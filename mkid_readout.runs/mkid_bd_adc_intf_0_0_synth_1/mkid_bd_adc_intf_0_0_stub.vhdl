-- Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
-- --------------------------------------------------------------------------------
-- Tool Version: Vivado v.2020.1 (lin64) Build 2902540 Wed May 27 19:54:35 MDT 2020
-- Date        : Fri Aug 14 20:31:38 2026
-- Host        : francoborg running 64-bit Debian GNU/Linux 12 (bookworm)
-- Command     : write_vhdl -force -mode synth_stub -rename_top decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix -prefix
--               decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_ mkid_bd_adc_intf_0_0_stub.vhdl
-- Design      : mkid_bd_adc_intf_0_0
-- Purpose     : Stub declaration of top-level module interface
-- Device      : xc7z010clg400-1
-- --------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix is
  Port ( 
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

end decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix;

architecture stub of decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix is
attribute syn_black_box : boolean;
attribute black_box_pad_pin : string;
attribute syn_black_box of stub : architecture is true;
attribute black_box_pad_pin of stub : architecture is "fclk,adc_clk_p,adc_clk_n,adc_dat_a[13:0],adc_dat_b[13:0],adc_clk_o[1:0],adc_cdcs_o,adc_i[13:0],adc_q[13:0]";
attribute x_core_info : string;
attribute x_core_info of stub : architecture is "adc_intf,Vivado 2020.1";
begin
end;
