# Creates or reconfigures the DDS Compiler IP used by tone_generator.sv.
# Safe to run multiple times.
# Usage (Vivado TCL console or batch):
#   source scripts/create_dds_ip.tcl

set ip_name dds_tone

# Find any existing DDS Compiler instance in the project
set existing [get_ips -quiet -filter {IPDEF =~ *xilinx.com:ip:dds_compiler*}]

if {[llength $existing] == 0} {
    puts "Creating DDS Compiler IP '$ip_name'..."
    create_ip \
        -name        dds_compiler \
        -vendor      xilinx.com   \
        -library     ip           \
        -version     6.0          \
        -module_name $ip_name
    set target_ip $ip_name
} else {
    set target_ip [lindex $existing 0]
    puts "DDS Compiler IP already exists as '$target_ip'. Updating configuration..."
}

set_property -dict [list \
    CONFIG.PartsPresent      {Phase_Generator_and_SIN_COS_LUT} \
    CONFIG.Phase_Increment   {Programmable}                     \
    CONFIG.Parameter_Entry   {Hardware_Parameters}              \
    CONFIG.Phase_Width       {32}                               \
    CONFIG.Output_Width      {14}                               \
    CONFIG.Output_Selection  {Sine_and_Cosine}                  \
    CONFIG.Noise_Shaping     {None}                             \
    CONFIG.Has_Phase_Out     {false}                            \
    CONFIG.S_CONFIG_Sync_Mode {Vector}                          \
    CONFIG.M_DATA_Has_TUSER  {Not_Required}                     \
    CONFIG.DATA_Has_TLAST    {Not_Required}                     \
] [get_ips $target_ip]

generate_target {instantiation_template} [get_ips $target_ip]

# Add tone_generator.sv to the project if not already present
set sv_file [file normalize \
    "[get_property DIRECTORY [current_project]]/mkid_readout.srcs/sources_1/new/tone_generator.sv"]
if {[llength [get_files -quiet $sv_file]] == 0} {
    add_files -norecurse $sv_file
    set_property FILE_TYPE {SystemVerilog} [get_files $sv_file]
    puts "Added tone_generator.sv to project."
} else {
    puts "tone_generator.sv already in project."
}

puts "Done. IP '$target_ip' and tone_generator.sv are ready."
