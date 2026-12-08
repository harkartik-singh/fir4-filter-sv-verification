//------------------------------------------------------------------------------
// fir4_if.sv
// Interface bundling every fir4 pin, plus two clocking blocks:
//   drv_cb : the driver uses it to change inputs just after each rising edge
//   mon_cb : the monitor uses it to sample all pins just before each rising edge
// Using clocking blocks avoids races between the testbench and the DUT.
//------------------------------------------------------------------------------
interface fir4_if (input logic clk);

    logic        rst = 1'b1;   // start in reset so the outputs never sit at X
    logic        en  = 1'b0;
    logic [7:0]  x_in = '0;
    logic [17:0] y_out;
    logic        valid_out;

    // Inputs are driven 1 ns after the rising edge.
    clocking drv_cb @(posedge clk);
        default output #1;
        output rst, en, x_in;
    endclocking

    // Everything is sampled in the step just before the rising edge
    // (#1step), so we see the values the DUT is about to clock in.
    clocking mon_cb @(posedge clk);
        default input #1step;
        input rst, en, x_in, y_out, valid_out;
    endclocking

endinterface
