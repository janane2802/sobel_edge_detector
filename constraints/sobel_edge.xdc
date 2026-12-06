# Digilent Cmod A7 pin assignments, from the official Digilent master XDC
# (github.com/Digilent/digilent-xdc, Cmod-A7-Master.xdc, rev. B).
# Same pinout for the 15T and 35T variants (both cpg236 package).
# Port names match rtl/top.v.

# 12 MHz board clock
set_property -dict { PACKAGE_PIN L17 IOSTANDARD LVCMOS33 } [get_ports { sysclk }]
create_clock -add -name sys_clk_pin -period 83.333 -waveform {0 41.667} [get_ports { sysclk }]

# Reset: BTN0 (active high)
set_property -dict { PACKAGE_PIN A18 IOSTANDARD LVCMOS33 } [get_ports { btn0 }]

# USB-UART bridge. Names are from the host/bridge side, as in the Digilent XDC:
#   uart_txd_in  = bridge TX -> FPGA input  (our uart_rx)
#   uart_rxd_out = FPGA output -> bridge RX (our uart_tx)
set_property -dict { PACKAGE_PIN J17 IOSTANDARD LVCMOS33 } [get_ports { uart_txd_in }]
set_property -dict { PACKAGE_PIN J18 IOSTANDARD LVCMOS33 } [get_ports { uart_rxd_out }]

# Status LEDs (single green LEDs, Digilent XDC names led[0] / led[1])
#   led[0] = heartbeat (1 Hz), led[1] = frame sent back over UART
set_property -dict { PACKAGE_PIN A17 IOSTANDARD LVCMOS33 } [get_ports { led[0] }]
set_property -dict { PACKAGE_PIN C16 IOSTANDARD LVCMOS33 } [get_ports { led[1] }]

# Configuration voltage (bank 0 at 3.3 V)
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

# Asynchronous button / UART input: no meaningful I/O timing
set_false_path -from [get_ports { btn0 uart_txd_in }]
set_false_path -to   [get_ports { uart_rxd_out led[*] }]
