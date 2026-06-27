
# Close any open BD
catch { close_bd_design [get_bd_designs] }

# Remove existing BD files
set bd_file [get_files -quiet "mkid_bd.bd"]
if {$bd_file ne ""} {
    remove_files -fileset sources_1 $bd_file
    file delete -force [file dirname $bd_file]
}

set gen_dir "[get_property DIRECTORY [current_project]]/mkid_readout.gen/sources_1/bd/mkid_bd"
if {[file exists $gen_dir]} { file delete -force $gen_dir }

foreach f [get_files -quiet "*mkid_bd_wrapper*"] { remove_files $f }

# Recreate the block design
source [get_property DIRECTORY [current_project]]/scripts/create_bd.tcl

# Generate the HDL wrapper
make_wrapper -files [get_files "mkid_bd.bd"] -top
set wrapper [glob -nocomplain \
    "[get_property DIRECTORY [current_project]]/mkid_readout.gen/sources_1/bd/mkid_bd/hdl/mkid_bd_wrapper.v"]
if {$wrapper ne ""} {
    add_files -norecurse $wrapper
    set_property top mkid_bd_wrapper [current_fileset]
    puts "Wrapper added and set as top: $wrapper"
} else {
    puts "WARNING: wrapper file not found after make_wrapper"
}

save_bd_design
puts "Done."
