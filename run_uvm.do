# Questa script for the UVM testbench (VHDL design + UVM testbench).
# Run from the sim/ folder:   vsim -c -do run_uvm.do
# Pick a test / random count:  vsim -c -do "set TEST fir4_directed_test; set N 5000; do run_uvm.do"

if {![info exists TEST]} { set TEST fir4_random_test }
if {![info exists N]}    { set N 2000 }

vlib work

# Design: the original VHDL
vcom -2008 ../rtl/fir4.vhd

# UVM testbench (Questa finds its built-in UVM library automatically)
vlog -sv +incdir+../tb +incdir+../uvm ../uvm/tb_top_uvm.sv

vsim -coverage work.tb_top_uvm +UVM_TESTNAME=$TEST +N=$N
run -all
coverage report -cvg -details -file coverage_report_uvm.txt
quit -f
