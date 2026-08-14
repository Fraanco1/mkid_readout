# Disable phase dithering in dds_tone, regenerate IP outputs, and rebuild.
# Usage:
#   vivado -mode batch -source scripts/regen_dds_and_build.tcl mkid_readout.xpr

set ip [get_ips dds_tone]

# The IP is locked because the .xml is stale after our manual XCI edit.
# reset_target deletes the stale generated outputs, which clears the lock
# so set_property can run. Then generate_target rebuilds everything from
# the updated XCI.
reset_target all $ip
set_property CONFIG.Noise_Shaping {None} $ip
puts "INFO: Noise_Shaping set to None"

generate_target all $ip

# Verify latency didn't change. Disabling dithering can reduce the pipeline
# depth; if it does, DDS_LAT in demod_core.sv must be updated to match or
# the ADC delay line will be wrong and demodulation will produce zeros everywhere.
set lat [get_property CONFIG.C_LATENCY $ip]
puts "INFO: dds_tone latency = $lat (was 8)"
if {$lat != 8} {
    puts "ERROR: latency changed to $lat — update DDS_LAT in demod_core.sv before building"
    exit 1
}

source [file join [file dirname [info script]] build_bitstream.tcl]
