# Adds the testbench to sim_1 and sets it as the simulation top.
# Usage (Vivado TCL console):
#   source scripts/add_sim.tcl

set tb_file [file normalize \
    "[get_property DIRECTORY [current_project]]/mkid_readout.srcs/sim_1/new/tb_tone_gen_axi.sv"]

if {[llength [get_files -quiet -of_objects [get_filesets sim_1] $tb_file]] == 0} {
    add_files -fileset sim_1 -norecurse $tb_file
    set_property FILE_TYPE {SystemVerilog} [get_files -of_objects [get_filesets sim_1] $tb_file]
    puts "Added tb_tone_gen_axi.sv to sim_1."
} else {
    puts "tb_tone_gen_axi.sv already in sim_1."
}

set_property TOP            tb_tone_gen_axi [get_filesets sim_1]
set_property TOP_AUTO_SET   0               [get_filesets sim_1]

puts "sim_1 top is now: [get_property TOP [get_filesets sim_1]]"
puts "Run simulation with: launch_simulation"
