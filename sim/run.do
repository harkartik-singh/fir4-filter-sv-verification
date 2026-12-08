# Questa / ModelSim (full version) script: VHDL design + SystemVerilog testbench.
# Run from the sim/ folder:   vsim -c -do run.do
# Change the number of random transactions with:  vsim -c -do "set N 5000; do run.do"
# (Quartus' free ModelSim-Altera / Questa Starter can't run this testbench:
#  they don't support randomization, assertions or coverage.)

if {![info exists N]} { set N 2000 }

vlib work

# Design: the original VHDL
vcom -2008 ../rtl/fir4.vhd

# Testbench: tb_top.sv pulls in the interface, package and assertions
vlog -sv +incdir+../tb ../tb/tb_top.sv

vsim -coverage work.tb_top +N=$N
run -all

# Functional coverage report (covergroups) to a text file
coverage report -cvg -details -file coverage_report.txt

quit -f
