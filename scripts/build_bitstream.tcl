# Force-delete OOC synthesis DCPs that must not be cached between rebuilds.
# demod_axi: stream_en gate changes require fresh synthesis.
# hp1_smc:   replaced by acp_smc; stale DCP would confuse Vivado.
set proj_runs "[get_property DIRECTORY [current_project]]/mkid_readout.runs"
foreach ooc_run {
    mkid_bd_demod_axi_0_0_synth_1
    mkid_bd_acp_smc_0_synth_1
    mkid_bd_sg_smc_0_synth_1
    mkid_bd_axi_dma_0_0_synth_1
} {
    set ooc_dir "$proj_runs/$ooc_run"
    if {[file exists $ooc_dir]} {
        foreach f [glob -nocomplain "$ooc_dir/*.dcp"] {
            file delete -force $f
            puts "Deleted OOC DCP: $f"
        }
    }
}

# Reset all runs (top-level and OOC block-design sub-runs)
foreach r [get_runs] { catch { reset_run $r } }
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

set impl_dir "[get_property DIRECTORY [current_project]]/mkid_readout.runs/impl_1"
set top [get_property top [current_fileset]]
set bit_file "$impl_dir/${top}.bit"
set bin_file "$impl_dir/${top}.bit.bin"

if {[file exists $bit_file]} {
    puts "Bitstream: $bit_file"
} else {
    puts "WARNING: bitstream file not found"
}

# Generate .bit.bin for fpgautil / FPGA Manager on RedPitaya OS 2.00+
set bif_file "$impl_dir/${top}.bif"
set f [open $bif_file w]
puts $f "all:{ $bit_file }"
close $f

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
