//------------------------------------------------------------------------------
// fir4_uvm_pkg.sv
// Package holding every UVM class for the fir4 testbench, in dependency order.
//------------------------------------------------------------------------------
package fir4_uvm_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    // Filter coefficients. Must match h0..h3 in fir4.vhd.
    localparam int H [4] = '{1, 2, 3, 4};
    localparam int H_SUM = 10;              // 1+2+3+4
    localparam int Y_MAX = 127  * H_SUM;    //  1270, all taps at +127
    localparam int Y_MIN = -128 * H_SUM;    // -1280, all taps at -128

    `include "fir4_seq_item.sv"
    `include "fir4_sequences.sv"
    `include "fir4_agent.sv"
    `include "fir4_scoreboard.sv"
    `include "fir4_coverage.sv"
    `include "fir4_env.sv"
    `include "fir4_tests.sv"
endpackage
