//------------------------------------------------------------------------------
// fir4_coverage.sv
// Functional coverage collector. A uvm_subscriber gets every monitored item
// through its built-in analysis_export and its write() method.
//------------------------------------------------------------------------------

class fir4_coverage extends uvm_subscriber #(fir4_mon_item);
    `uvm_component_utils(fir4_coverage)

    int x_val, x_sign, y_val;
    bit en_val, rst_val;
    bit seen_reset;        // ignore cycles before the first reset

    // Input samples, counted only when the DUT accepts them.
    covergroup cg_input;
        cp_x: coverpoint x_val {
            bins min      = {-128};
            bins neg_big  = {[-127:-64]};
            bins neg      = {[-63:-2]};
            bins minus1   = {-1};
            bins zero     = {0};
            bins plus1    = {1};
            bins pos      = {[2:63]};
            bins pos_big  = {[64:126]};
            bins max      = {127};
        }
        // Sign changes between consecutive accepted samples.
        cp_sign_change: coverpoint x_sign {
            bins neg_to_pos  = (-1 => 1);
            bins pos_to_neg  = (1 => -1);
            bins zero_to_pos = (0 => 1);
            bins zero_to_neg = (0 => -1);
            bins pos_to_zero = (1 => 0);
            bins neg_to_zero = (-1 => 0);
        }
    endgroup

    // Outputs, counted only on cycles where valid_out is high.
    covergroup cg_output;
        cp_y: coverpoint y_val {
            bins min  = {Y_MIN};
            bins neg  = {[Y_MIN+1:-1]};
            bins zero = {0};
            bins pos  = {[1:Y_MAX-1]};
            bins max  = {Y_MAX};
        }
    endgroup

    // Control signals, every cycle.
    covergroup cg_control;
        cp_rst: coverpoint rst_val {
            bins idle          = {0};
            bins in_reset      = {1};
            bins reset_mid_run = (0 => 1);
        }
        cp_en: coverpoint en_val iff (!rst_val) {
            bins off          = {0};
            bins on           = {1};
            bins back_to_back = (1 [*4]);   // 4 samples in a row
            bins gap          = (1 => 0 => 1);
        }
    endgroup

    function new(string name, uvm_component parent);
        super.new(name, parent);
        cg_input   = new();
        cg_output  = new();
        cg_control = new();
    endfunction

    function void write(fir4_mon_item t);
        if (t.rst) seen_reset = 1;
        if (!seen_reset) return;

        rst_val = t.rst;
        en_val  = t.en;
        cg_control.sample();

        if (!t.rst && t.en) begin
            x_val  = t.x;
            x_sign = (t.x > 0) ? 1 : (t.x < 0) ? -1 : 0;
            cg_input.sample();
        end

        if (t.valid === 1'b1 && !$isunknown(t.y)) begin
            y_val = $signed(t.y);
            cg_output.sample();
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("COV", $sformatf("input %.2f%%, output %.2f%%, control %.2f%%",
                                   cg_input.get_coverage(), cg_output.get_coverage(),
                                   cg_control.get_coverage()), UVM_NONE)
    endfunction
endclass
