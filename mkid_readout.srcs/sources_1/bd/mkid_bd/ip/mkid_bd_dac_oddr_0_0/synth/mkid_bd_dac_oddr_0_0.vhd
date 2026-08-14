-- (c) Copyright 1995-2026 Xilinx, Inc. All rights reserved.
-- 
-- This file contains confidential and proprietary information
-- of Xilinx, Inc. and is protected under U.S. and
-- international copyright and other intellectual property
-- laws.
-- 
-- DISCLAIMER
-- This disclaimer is not a license and does not grant any
-- rights to the materials distributed herewith. Except as
-- otherwise provided in a valid license issued to you by
-- Xilinx, and to the maximum extent permitted by applicable
-- law: (1) THESE MATERIALS ARE MADE AVAILABLE "AS IS" AND
-- WITH ALL FAULTS, AND XILINX HEREBY DISCLAIMS ALL WARRANTIES
-- AND CONDITIONS, EXPRESS, IMPLIED, OR STATUTORY, INCLUDING
-- BUT NOT LIMITED TO WARRANTIES OF MERCHANTABILITY, NON-
-- INFRINGEMENT, OR FITNESS FOR ANY PARTICULAR PURPOSE; and
-- (2) Xilinx shall not be liable (whether in contract or tort,
-- including negligence, or under any other theory of
-- liability) for any loss or damage of any kind or nature
-- related to, arising under or in connection with these
-- materials, including for any direct, or any indirect,
-- special, incidental, or consequential loss or damage
-- (including loss of data, profits, goodwill, or any type of
-- loss or damage suffered as a result of any action brought
-- by a third party) even if such damage or loss was
-- reasonably foreseeable or Xilinx had been advised of the
-- possibility of the same.
-- 
-- CRITICAL APPLICATIONS
-- Xilinx products are not designed or intended to be fail-
-- safe, or for use in any application requiring fail-safe
-- performance, such as life-support or safety devices or
-- systems, Class III medical devices, nuclear facilities,
-- applications related to the deployment of airbags, or any
-- other applications that could lead to death, personal
-- injury, or severe property or environmental damage
-- (individually and collectively, "Critical
-- Applications"). Customer assumes the sole risk and
-- liability of any use of Xilinx products in Critical
-- Applications, subject only to applicable laws and
-- regulations governing limitations on product liability.
-- 
-- THIS COPYRIGHT NOTICE AND DISCLAIMER MUST BE RETAINED AS
-- PART OF THIS FILE AT ALL TIMES.
-- 
-- DO NOT MODIFY THIS FILE.

-- IP VLNV: xilinx.com:module_ref:dac_oddr:1.0
-- IP Revision: 1

LIBRARY ieee;
USE ieee.std_logic_1164.ALL;
USE ieee.numeric_std.ALL;

ENTITY mkid_bd_dac_oddr_0_0 IS
  PORT (
    clk : IN STD_LOGIC;
    clk_250 : IN STD_LOGIC;
    clk_250p : IN STD_LOGIC;
    rst_n : IN STD_LOGIC;
    i_in : IN STD_LOGIC_VECTOR(13 DOWNTO 0);
    q_in : IN STD_LOGIC_VECTOR(13 DOWNTO 0);
    dac_dat_o : OUT STD_LOGIC_VECTOR(13 DOWNTO 0);
    dac_clk_o : OUT STD_LOGIC;
    dac_wrt_o : OUT STD_LOGIC;
    dac_sel_o : OUT STD_LOGIC;
    dac_rst_o : OUT STD_LOGIC
  );
END mkid_bd_dac_oddr_0_0;

ARCHITECTURE mkid_bd_dac_oddr_0_0_arch OF mkid_bd_dac_oddr_0_0 IS
  ATTRIBUTE DowngradeIPIdentifiedWarnings : STRING;
  ATTRIBUTE DowngradeIPIdentifiedWarnings OF mkid_bd_dac_oddr_0_0_arch: ARCHITECTURE IS "yes";
  COMPONENT dac_oddr IS
    PORT (
      clk : IN STD_LOGIC;
      clk_250 : IN STD_LOGIC;
      clk_250p : IN STD_LOGIC;
      rst_n : IN STD_LOGIC;
      i_in : IN STD_LOGIC_VECTOR(13 DOWNTO 0);
      q_in : IN STD_LOGIC_VECTOR(13 DOWNTO 0);
      dac_dat_o : OUT STD_LOGIC_VECTOR(13 DOWNTO 0);
      dac_clk_o : OUT STD_LOGIC;
      dac_wrt_o : OUT STD_LOGIC;
      dac_sel_o : OUT STD_LOGIC;
      dac_rst_o : OUT STD_LOGIC
    );
  END COMPONENT dac_oddr;
  ATTRIBUTE X_CORE_INFO : STRING;
  ATTRIBUTE X_CORE_INFO OF mkid_bd_dac_oddr_0_0_arch: ARCHITECTURE IS "dac_oddr,Vivado 2020.1";
  ATTRIBUTE CHECK_LICENSE_TYPE : STRING;
  ATTRIBUTE CHECK_LICENSE_TYPE OF mkid_bd_dac_oddr_0_0_arch : ARCHITECTURE IS "mkid_bd_dac_oddr_0_0,dac_oddr,{}";
  ATTRIBUTE CORE_GENERATION_INFO : STRING;
  ATTRIBUTE CORE_GENERATION_INFO OF mkid_bd_dac_oddr_0_0_arch: ARCHITECTURE IS "mkid_bd_dac_oddr_0_0,dac_oddr,{x_ipProduct=Vivado 2020.1,x_ipVendor=xilinx.com,x_ipLibrary=module_ref,x_ipName=dac_oddr,x_ipVersion=1.0,x_ipCoreRevision=1,x_ipLanguage=VHDL,x_ipSimLanguage=MIXED}";
  ATTRIBUTE IP_DEFINITION_SOURCE : STRING;
  ATTRIBUTE IP_DEFINITION_SOURCE OF mkid_bd_dac_oddr_0_0_arch: ARCHITECTURE IS "module_ref";
  ATTRIBUTE X_INTERFACE_INFO : STRING;
  ATTRIBUTE X_INTERFACE_PARAMETER : STRING;
  ATTRIBUTE X_INTERFACE_PARAMETER OF rst_n: SIGNAL IS "XIL_INTERFACENAME rst_n, POLARITY ACTIVE_LOW, INSERT_VIP 0";
  ATTRIBUTE X_INTERFACE_INFO OF rst_n: SIGNAL IS "xilinx.com:signal:reset:1.0 rst_n RST";
  ATTRIBUTE X_INTERFACE_PARAMETER OF clk_250p: SIGNAL IS "XIL_INTERFACENAME clk_250p, FREQ_HZ 250000000, FREQ_TOLERANCE_HZ 0, PHASE -45.0, CLK_DOMAIN /clk_dac_clk_out1, INSERT_VIP 0";
  ATTRIBUTE X_INTERFACE_INFO OF clk_250p: SIGNAL IS "xilinx.com:signal:clock:1.0 clk_250p CLK";
  ATTRIBUTE X_INTERFACE_PARAMETER OF clk_250: SIGNAL IS "XIL_INTERFACENAME clk_250, FREQ_HZ 250000000, FREQ_TOLERANCE_HZ 0, PHASE 0.0, CLK_DOMAIN /clk_dac_clk_out1, INSERT_VIP 0";
  ATTRIBUTE X_INTERFACE_INFO OF clk_250: SIGNAL IS "xilinx.com:signal:clock:1.0 clk_250 CLK";
  ATTRIBUTE X_INTERFACE_PARAMETER OF clk: SIGNAL IS "XIL_INTERFACENAME clk, FREQ_HZ 125000000, ASSOCIATED_RESET rst_n, FREQ_TOLERANCE_HZ 0, PHASE 0.000, CLK_DOMAIN mkid_bd_ps7_0_FCLK_CLK0, INSERT_VIP 0";
  ATTRIBUTE X_INTERFACE_INFO OF clk: SIGNAL IS "xilinx.com:signal:clock:1.0 clk CLK";
BEGIN
  U0 : dac_oddr
    PORT MAP (
      clk => clk,
      clk_250 => clk_250,
      clk_250p => clk_250p,
      rst_n => rst_n,
      i_in => i_in,
      q_in => q_in,
      dac_dat_o => dac_dat_o,
      dac_clk_o => dac_clk_o,
      dac_wrt_o => dac_wrt_o,
      dac_sel_o => dac_sel_o,
      dac_rst_o => dac_rst_o
    );
END mkid_bd_dac_oddr_0_0_arch;
