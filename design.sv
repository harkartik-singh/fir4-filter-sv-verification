//------------------------------------------------------------------------------
// fir4.sv
// SystemVerilog port of fir4.vhd, cycle-for-cycle identical.
// Provided for simulators that cannot mix VHDL and SystemVerilog
// (e.g. EDA Playground, where both panes must use the same language).
//
// 4-tap FIR filter:  y[n] = h0*x[n] + h1*x[n-1] + h2*x[n-2] + h3*x[n-3]
// Fully parallel (4 multipliers + adder tree), one sample per cycle with en.
// Latency: y_out is valid 1 clock after each accepted sample.
//------------------------------------------------------------------------------
`timescale 1ns/1ps

module fir4 (
    input  logic        clk,
    input  logic        rst,        // synchronous, active high
    input  logic        en,         // 1 = accept a new input sample
    input  logic [7:0]  x_in,       // signed sample
    output logic [17:0] y_out,      // signed filtered output
    output logic        valid_out   // 1 the cycle y_out is updated
);

    // Coefficients (signed). Must match h0..h3 in fir4.vhd.
    localparam logic signed [7:0] H0 = 8'sd1;
    localparam logic signed [7:0] H1 = 8'sd2;
    localparam logic signed [7:0] H2 = 8'sd3;
    localparam logic signed [7:0] H3 = 8'sd4;

    // Delay line: d0 = x[n-1], d1 = x[n-2], d2 = x[n-3]
    logic signed [7:0]  d0, d1, d2;
    logic signed [7:0]  xs;
    logic signed [17:0] acc;

    assign xs = x_in;

    // Adder tree over the four 16-bit products, widened to 18 bits so the
    // 4-way sum cannot overflow.
    assign acc = 18'(H0 * xs) + 18'(H1 * d0) + 18'(H2 * d1) + 18'(H3 * d2);

    always_ff @(posedge clk) begin
        if (rst) begin
            d0        <= '0;
            d1        <= '0;
            d2        <= '0;
            y_out     <= '0;
            valid_out <= 1'b0;
        end
        else if (en) begin
            y_out     <= acc;
            valid_out <= 1'b1;
            d2 <= d1;
            d1 <= d0;
            d0 <= xs;
        end
        else begin
            valid_out <= 1'b0;   // no new sample this cycle
        end
    end

endmodule
