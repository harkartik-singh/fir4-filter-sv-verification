`timescale 1ns/1ps
//------------------------------------------------------------------------------
// tb_top.sv
// Top level: clock, interface, DUT (the VHDL fir4 entity), assertions,
// and the class-based test environment.
//
// Number of random transactions: +N=<count> on the simulator command line
// (default 2000).
//------------------------------------------------------------------------------
`include "fir4_if.sv"
`include "fir4_tb_pkg.sv"
`ifndef NO_SVA
`include "fir4_sva.sv"
`endif

module tb_top;
    import fir4_tb_pkg::*;

    // 100 MHz clock
    logic clk = 0;
    always #5 clk = ~clk;

    fir4_if vif (clk);

    // DUT: the VHDL entity, instantiated directly from SystemVerilog.
    fir4 dut (
        .clk       (clk),
        .rst       (vif.rst),
        .en        (vif.en),
        .x_in      (vif.x_in),
        .y_out     (vif.y_out),
        .valid_out (vif.valid_out)
    );

    // Assertions watch the same pins.
    // Compile with +define+NO_SVA on simulators whose license blocks
    // concurrent assertions (e.g. Riviera-PRO EDU on EDA Playground).
`ifndef NO_SVA
    fir4_sva sva (
        .clk       (clk),
        .rst       (vif.rst),
        .en        (vif.en),
        .y_out     (vif.y_out),
        .valid_out (vif.valid_out)
    );
`endif

    // Waveform dump (EDA Playground shows it in EPWave).
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_top);
    end

    initial begin
        fir4_env env;
        int n;
        if (!$value$plusargs("N=%d", n)) n = 2000;
        env = new(vif, n);
        env.run();
        $finish;
    end

    // Safety net in case something hangs.
    initial begin
        #10ms;
        $fatal(1, "Timeout");
    end
endmodule
