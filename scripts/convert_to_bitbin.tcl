# Force-delete OOC synthesis DCPs that must not be cached between rebuilds.
# demod_axi: stream_en gate changes require fresh synthesis.
# hp1_smc:   replaced by acp_smc; stale DCP would confuse Vivado.
set proj_runs "[get_property DIRECTORY [current_project]]/mkid_readout.runs"
set bootgen_cmd "bootgen -image $bif_file -arch zynq -process_bitstream bin -o $bin_file -w"
puts "Running: $bootgen_cmd"
set rc [catch {exec {*}$bootgen_cmd} msg]
if {$rc == 0} {
    puts "Binary:   $bin_file"
    puts "Deploy:   scp $bin_file root@<ip>:/root/ && fpgautil -b /root/${top}.bit.bin"
} else {
    puts "WARNING: bootgen failed (is it in PATH?): $msg"
    puts "Run manually: $bootgen_cmd"
}
