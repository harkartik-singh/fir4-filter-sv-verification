`timescale 1ns/1ps
//------------------------------------------------------------------------------
// tb_top_uvm.sv
// UVM top level: clock, interface, DUT, assertions. Hands the interface to
// the UVM components through uvm_config_db, then calls run_test().
//
// Reuses the interface and assertions from ../tb.
//------------------------------------------------------------------------------
`include "fir4_if.sv"
`ifndef NO_SVA
`include "fir4_sva.sv"
`endif
`include "fir4_uvm_pkg.sv"

module tb_top_uvm;
    import uvm_pkg::*;
    import fir4_uvm_pkg::*;

    // 100 MHz clock
    logic clk = 0;
    always #5 clk = ~clk;

    fir4_if vif (clk);

    fir4 dut (
        .clk       (clk),
        .rst       (vif.rst),
        .en        (vif.en),
        .x_in      (vif.x_in),
        .y_out     (vif.y_out),
        .valid_out (vif.valid_out)
    );

`ifndef NO_SVA
    fir4_sva sva (
        .clk       (clk),
        .rst       (vif.rst),
        .en        (vif.en),
        .y_out     (vif.y_out),
        .valid_out (vif.valid_out)
    );
`endif

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_top_uvm);
    end

    initial begin
        // Every component under uvm_test_top can now get("vif").
        uvm_config_db #(virtual fir4_if)::set(null, "uvm_test_top*", "vif", vif);
        run_test("fir4_random_test");    // default; override with +UVM_TESTNAME
    end
endmodule
