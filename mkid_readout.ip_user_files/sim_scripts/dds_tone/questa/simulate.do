onbreak {quit -f}
onerror {quit -f}

vsim -lib xil_defaultlib dds_tone_opt

do {wave.do}

view wave
view structure
view signals

do {dds_tone.udo}

run -all

quit -force
