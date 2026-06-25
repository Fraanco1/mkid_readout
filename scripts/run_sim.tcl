open_project [file normalize "[file dirname [info script]]/../mkid_readout.xpr"]
set_property top tb_tone_gen_axi [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
launch_simulation
run all
close_sim
