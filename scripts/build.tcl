# Vivado 2018.2 batch build for sobel_edge.
# Run from anywhere:
#   C:\Xilinx\Vivado\2018.2\bin\vivado.bat -mode batch -source scripts\build.tcl
#
# Only commands available in 2018.2 are used. No IP.
# Real board build: top-level 'top' with the Cmod A7 pin assignments and the
# 12 MHz clock in constraints/sobel_edge.xdc.

set root     [file normalize [file join [file dirname [info script]] ..]]
set projdir  [file join $root build vivado]
set repdir   [file join $root reports]
set part     xc7a35tcpg236-1     ;# generic Artix-7

file mkdir $repdir

create_project -force sobel_edge_proj $projdir -part $part

foreach f {sobel_edge.v uart_rx.v uart_tx.v byte_fifo.v top.v} {
    add_files -norecurse [file join $root rtl $f]
}
set_property top top [current_fileset]

# Pin assignments and clock.
add_files -fileset constrs_1 -norecurse [file join $root constraints sobel_edge.xdc]

# ---- synthesis ----
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] ne "100%"} {
    puts "ERROR: synthesis failed: [get_property STATUS [get_runs synth_1]]"
    exit 1
}
open_run synth_1 -name synth_1
report_utilization    -file [file join $repdir utilization_synth.rpt]
report_timing_summary -file [file join $repdir timing_synth.rpt]
close_design

# ---- implementation ----
launch_runs impl_1 -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
    puts "ERROR: implementation failed: [get_property STATUS [get_runs impl_1]]"
    exit 1
}
open_run impl_1 -name impl_1
report_utilization    -file [file join $repdir utilization_impl.rpt]
report_timing_summary -file [file join $repdir timing_impl.rpt]

# ---- bitstream ----
write_bitstream -force [file join $repdir top.bit]

puts "Build finished. Reports are in $repdir"
exit 0
