reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    error "Synthesis failed"
}
puts "Synthesis complete."

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    error "Implementation failed"
}
puts "Implementation and bitstream complete."

set bit [glob -nocomplain \
    "[get_property DIRECTORY [current_project]]/mkid_readout.runs/impl_1/*.bit"]
if {[llength $bit] > 0} {
    puts "Bitstream: [lindex $bit 0]"
} else {
    puts "WARNING: bitstream file not found"
}
