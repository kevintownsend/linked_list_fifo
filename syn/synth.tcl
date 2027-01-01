# Synthesizes the design on its own and reports its size and speed. Run it with `make synth`.
set part xc7a200tfbg676-2
set out build/synth

file mkdir $out
read_verilog -sv rtl/linked_list_fifo.sv
synth_design -mode out_of_context -top linked_list_fifo -part $part \
  -generic WIDTH=32 -generic DEPTH=1024 -generic FIFOS=8
create_clock -name clk -period 4.0 [get_ports clk]
report_utilization -file $out/utilization.rpt
report_timing_summary -file $out/timing_summary.rpt
report_timing -from [all_registers] -to [all_registers] -file $out/worst_path.rpt
