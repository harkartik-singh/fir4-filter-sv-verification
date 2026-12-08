//------------------------------------------------------------------------------
// fir4_sva.sv
// SystemVerilog Assertions: protocol and timing rules fir4 must always follow.
// These run alongside the scoreboard. The scoreboard checks the maths,
// the assertions check the cycle-by-cycle behaviour of the control signals.
//------------------------------------------------------------------------------
module fir4_sva (
    input logic        clk,
    input logic        rst,
    input logic        en,
    input logic [17:0] y_out,
    input logic        valid_out
);

    localparam int Y_MAX =  1270;   // 127  * (1+2+3+4)
    localparam int Y_MIN = -1280;   // -128 * (1+2+3+4)

    // 1. Reset clears the outputs on the next clock.
    a_reset_clears: assert property (@(posedge clk)
        rst |=> (y_out == '0 && valid_out == 1'b0))
        else $error("[SVA] outputs not cleared after reset");

    // 2. Each accepted sample produces valid_out one clock later.
    a_valid_follows_en: assert property (@(posedge clk) disable iff (rst)
        en |=> valid_out)
        else $error("[SVA] valid_out did not follow en");

    // 3. No sample, no valid_out.
    a_no_spurious_valid: assert property (@(posedge clk) disable iff (rst)
        !en |=> !valid_out)
        else $error("[SVA] valid_out high without a sample");

    // 4. When no sample is taken, y_out holds its value.
    a_hold_when_idle: assert property (@(posedge clk) disable iff (rst)
        !en |=> $stable(y_out))
        else $error("[SVA] y_out changed while idle");

    // 5. Outputs are never X or Z once out of reset.
    a_no_unknowns: assert property (@(posedge clk) disable iff (rst)
        !$isunknown({y_out, valid_out}))
        else $error("[SVA] X/Z on outputs");

    // 6. y_out always stays within the filter's possible range.
    a_output_in_range: assert property (@(posedge clk) disable iff (rst)
        valid_out |-> ($signed(y_out) >= Y_MIN && $signed(y_out) <= Y_MAX))
        else $error("[SVA] y_out out of range: %0d", $signed(y_out));

    // Cover properties: prove these situations actually happened.
    c_four_in_a_row: cover property (@(posedge clk) disable iff (rst) en [*4]);
    c_idle_gap:      cover property (@(posedge clk) disable iff (rst) en ##1 !en ##1 en);

endmodule
