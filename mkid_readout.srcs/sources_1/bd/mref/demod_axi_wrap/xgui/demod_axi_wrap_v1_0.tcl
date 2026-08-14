# Definitional proc to organize widgets for parameters.
proc init_gui { IPINST } {
  ipgui::add_param $IPINST -name "Component_Name"
  #Adding Page
  set Page_0 [ipgui::add_page $IPINST -name "Page 0"]
  ipgui::add_param $IPINST -name "ADC_W" -parent ${Page_0}
  ipgui::add_param $IPINST -name "N_TONES" -parent ${Page_0}


}

proc update_PARAM_VALUE.ADC_W { PARAM_VALUE.ADC_W } {
	# Procedure called to update ADC_W when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.ADC_W { PARAM_VALUE.ADC_W } {
	# Procedure called to validate ADC_W
	return true
}

proc update_PARAM_VALUE.N_TONES { PARAM_VALUE.N_TONES } {
	# Procedure called to update N_TONES when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.N_TONES { PARAM_VALUE.N_TONES } {
	# Procedure called to validate N_TONES
	return true
}


proc update_MODELPARAM_VALUE.N_TONES { MODELPARAM_VALUE.N_TONES PARAM_VALUE.N_TONES } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.N_TONES}] ${MODELPARAM_VALUE.N_TONES}
}

proc update_MODELPARAM_VALUE.ADC_W { MODELPARAM_VALUE.ADC_W PARAM_VALUE.ADC_W } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.ADC_W}] ${MODELPARAM_VALUE.ADC_W}
}

