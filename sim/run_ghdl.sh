#!/usr/bin/env bash
# Runs the directed VHDL testbench with GHDL (free) and writes a waveform file.
# Run from the sim/ folder:  bash run_ghdl.sh
# Open the waveform with:    gtkwave fir4.vcd
set -e
ghdl -a --std=08 ../rtl/fir4.vhd ../tb/fir4_tb.vhd
ghdl -e --std=08 fir4_tb
ghdl -r --std=08 fir4_tb --stop-time=300ns --vcd=fir4.vcd
