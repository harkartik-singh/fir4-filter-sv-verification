//------------------------------------------------------------------------------
// fir4_scoreboard.sv
// Reference model + checker. Receives every monitored cycle through an
// analysis export.
//
// The monitor samples just before each rising edge, so each item holds
// (a) the inputs about to be clocked in and (b) the outputs produced by the
// previous edge. So for each item we first check the outputs against what
// the model predicted last cycle, then feed the new inputs to the model.
//------------------------------------------------------------------------------

class fir4_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(fir4_scoreboard)

    uvm_analysis_imp #(fir4_mon_item, fir4_scoreboard) analysis_export;

    // Reference model state
    int taps [3];          // x[n-1], x[n-2], x[n-3]
    int exp_y;
    bit exp_valid;
    bit model_ready;       // false until the first reset is seen

    int num_checks, num_errors, num_outputs;

    function new(string name, uvm_component parent);
        super.new(name, parent);
        analysis_export = new("analysis_export", this);
    endfunction

    function void write(fir4_mon_item item);
        if (model_ready) check_item(item);
        update_model(item);
    endfunction

    function void check_item(fir4_mon_item item);
        num_checks++;
        if (item.valid !== exp_valid) begin
            num_errors++;
            `uvm_error("SB", $sformatf("valid_out=%b, expected %b", item.valid, exp_valid))
        end
        if ($isunknown(item.y) || $signed(item.y) != exp_y) begin
            num_errors++;
            `uvm_error("SB", $sformatf("y_out=%0d, expected %0d", $signed(item.y), exp_y))
        end
        if (item.valid === 1'b1) num_outputs++;
    endfunction

    function void update_model(fir4_mon_item item);
        if (item.rst) begin
            taps        = '{0, 0, 0};
            exp_y       = 0;
            exp_valid   = 0;
            model_ready = 1;
        end
        else if (item.en) begin
            exp_y     = H[0]*item.x + H[1]*taps[0] + H[2]*taps[1] + H[3]*taps[2];
            exp_valid = 1;
            taps[2]   = taps[1];
            taps[1]   = taps[0];
            taps[0]   = item.x;
        end
        else begin
            exp_valid = 0;   // y_out holds its last value
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SB", $sformatf("cycles checked: %0d, outputs checked: %0d, mismatches: %0d",
                                  num_checks, num_outputs, num_errors), UVM_NONE)
        // A run that never checked an output is a broken test, not a pass.
        if (num_outputs == 0)
            `uvm_error("SB", "no outputs were checked")
    endfunction
endclass
