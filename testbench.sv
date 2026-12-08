`timescale 1ns/1ps
//------------------------------------------------------------------------------
// EDA Playground version of the UVM testbench, all in one file.
// Paste into the Testbench (left) pane; paste rtl/fir4.sv into the Design pane.
// Settings: SystemVerilog/Verilog, UVM 1.2 library, Siemens Questa.
// The repo keeps the same code split into uvm/*.sv.
//------------------------------------------------------------------------------

// ===== fir4_if.sv =====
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

`ifndef NO_SVA
// ===== fir4_sva.sv =====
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
`endif  // NO_SVA

// ===== fir4_uvm_pkg.sv =====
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

// ===== fir4_seq_item.sv =====
//------------------------------------------------------------------------------
// fir4_seq_item.sv
// Two transaction types:
//   fir4_seq_item : what the sequence asks the driver to put on the inputs
//                   for one clock cycle (randomizable)
//   fir4_mon_item : what the monitor saw on every pin in one clock cycle
//------------------------------------------------------------------------------

class fir4_seq_item extends uvm_sequence_item;
    `uvm_object_utils(fir4_seq_item)

    rand bit              rst;
    rand bit              en;
    rand bit signed [7:0] x;

    // Same distributions as the class-based testbench: rare reset, mostly
    // enabled, input weighted toward the corner values.
    constraint c_rst { rst dist {1 := 1, 0 := 49}; }
    constraint c_en  { en  dist {1 := 85, 0 := 15}; }
    constraint c_x   {
        x dist { -128 := 8, 127 := 8, 0 := 6, -1 := 4, 1 := 4,
                 [-127:-2] :/ 35, [2:126] :/ 35 };
    }

    function new(string name = "fir4_seq_item");
        super.new(name);
    endfunction

    virtual function string convert2string();
        return $sformatf("rst=%0b en=%0b x=%0d", rst, en, x);
    endfunction
endclass


class fir4_mon_item extends uvm_sequence_item;
    `uvm_object_utils(fir4_mon_item)

    bit              rst;
    bit              en;
    bit signed [7:0] x;
    logic     [17:0] y;       // logic, so X/Z stays visible
    logic            valid;

    function new(string name = "fir4_mon_item");
        super.new(name);
    endfunction

    virtual function string convert2string();
        return $sformatf("rst=%0b en=%0b x=%0d | y=%0d valid=%b",
                         rst, en, x, $signed(y), valid);
    endfunction
endclass


// ===== fir4_sequences.sv =====
//------------------------------------------------------------------------------
// fir4_sequences.sv
// Sequences generate the stimulus. Each one is a separate, reusable test
// scenario that a test can start on the agent's sequencer.
//------------------------------------------------------------------------------

// Base: helper to send one enabled sample with a fixed value.
class fir4_base_seq extends uvm_sequence #(fir4_seq_item);
    `uvm_object_utils(fir4_base_seq)

    function new(string name = "fir4_base_seq");
        super.new(name);
    endfunction

    task send_sample(int val);
        fir4_seq_item item = fir4_seq_item::type_id::create("item");
        start_item(item);
        // randomize() with inline constraints pins the fields we care about
        if (!item.randomize() with { rst == 0; en == 1; x == val; })
            `uvm_fatal("SEQ", "randomize() with fixed values failed")
        finish_item(item);
    endtask

    task send_seq(string label, int vals[$]);
        `uvm_info("SEQ", $sformatf("directed: %s", label), UVM_MEDIUM)
        foreach (vals[i]) send_sample(vals[i]);
    endtask
endclass


// Directed sequence: known answers plus the extreme outputs that random
// stimulus would almost never reach.
class fir4_directed_seq extends fir4_base_seq;
    `uvm_object_utils(fir4_directed_seq)

    function new(string name = "fir4_directed_seq");
        super.new(name);
    endfunction

    task body();
        send_seq("impulse  -> 1,2,3,4,0",  {1, 0, 0, 0, 0});
        send_seq("step     -> 1,3,6,10,10", {1, 1, 1, 1, 1});
        send_seq("all +127 -> +1270",      {127, 127, 127, 127, 127});
        send_seq("all -128 -> -1280",      {-128, -128, -128, -128, -128});
        send_seq("alternating signs",      {127, -128, 127, -128, 127, -128});
        send_seq("flush to zero",          {0, 0, 0, 0, 0});
    endtask
endclass


// Constrained-random sequence: num_items fully randomized cycles.
class fir4_random_seq extends uvm_sequence #(fir4_seq_item);
    `uvm_object_utils(fir4_random_seq)

    int unsigned num_items = 2000;

    function new(string name = "fir4_random_seq");
        super.new(name);
    endfunction

    task body();
        `uvm_info("SEQ", $sformatf("random: %0d items", num_items), UVM_MEDIUM)
        repeat (num_items) begin
            fir4_seq_item item = fir4_seq_item::type_id::create("item");
            start_item(item);
            if (!item.randomize())
                `uvm_fatal("SEQ", "randomize() failed")
            finish_item(item);
        end
    endtask
endclass


// ===== fir4_agent.sv =====
//------------------------------------------------------------------------------
// fir4_agent.sv
// The agent bundles everything that talks to the DUT's pins:
//   sequencer : passes sequence items to the driver
//   driver    : turns each item into pin activity for one clock
//   monitor   : watches the pins and broadcasts what it saw
//------------------------------------------------------------------------------

typedef uvm_sequencer #(fir4_seq_item) fir4_sequencer;


class fir4_driver extends uvm_driver #(fir4_seq_item);
    `uvm_component_utils(fir4_driver)

    virtual fir4_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual fir4_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for driver")
    endfunction

    task run_phase(uvm_phase phase);
        // Hold reset for 3 cycles before taking any items.
        vif.drv_cb.rst  <= 1;
        vif.drv_cb.en   <= 0;
        vif.drv_cb.x_in <= '0;
        repeat (3) @(vif.drv_cb);
        vif.drv_cb.rst <= 0;

        forever begin
            seq_item_port.get_next_item(req);
            @(vif.drv_cb);
            vif.drv_cb.rst  <= req.rst;
            vif.drv_cb.en   <= req.en;
            vif.drv_cb.x_in <= req.x;
            seq_item_port.item_done();
        end
    endtask
endclass


class fir4_monitor extends uvm_monitor;
    `uvm_component_utils(fir4_monitor)

    virtual fir4_if vif;
    uvm_analysis_port #(fir4_mon_item) ap;   // broadcast to scoreboard + coverage

    function new(string name, uvm_component parent);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual fir4_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for monitor")
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            fir4_mon_item item = fir4_mon_item::type_id::create("item");
            @(vif.mon_cb);
            item.rst   = vif.mon_cb.rst;
            item.en    = vif.mon_cb.en;
            item.x     = vif.mon_cb.x_in;
            item.y     = vif.mon_cb.y_out;
            item.valid = vif.mon_cb.valid_out;
            ap.write(item);
        end
    endtask
endclass


class fir4_agent extends uvm_agent;
    `uvm_component_utils(fir4_agent)

    fir4_sequencer sqr;
    fir4_driver    drv;
    fir4_monitor   mon;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        mon = fir4_monitor::type_id::create("mon", this);
        // A passive agent (e.g. reused at chip level) only monitors.
        if (get_is_active() == UVM_ACTIVE) begin
            sqr = fir4_sequencer::type_id::create("sqr", this);
            drv = fir4_driver::type_id::create("drv", this);
        end
    endfunction

    function void connect_phase(uvm_phase phase);
        if (get_is_active() == UVM_ACTIVE)
            drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
endclass


// ===== fir4_scoreboard.sv =====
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


// ===== fir4_coverage.sv =====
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


// ===== fir4_env.sv =====
//------------------------------------------------------------------------------
// fir4_env.sv
// The environment builds the agent, scoreboard and coverage collector and
// connects the monitor's analysis port to both subscribers.
//------------------------------------------------------------------------------

class fir4_env extends uvm_env;
    `uvm_component_utils(fir4_env)

    fir4_agent      agent;
    fir4_scoreboard sb;
    fir4_coverage   cov;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agent = fir4_agent::type_id::create("agent", this);
        sb    = fir4_scoreboard::type_id::create("sb", this);
        cov   = fir4_coverage::type_id::create("cov", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        agent.mon.ap.connect(sb.analysis_export);
        agent.mon.ap.connect(cov.analysis_export);
    endfunction
endclass


// ===== fir4_tests.sv =====
//------------------------------------------------------------------------------
// fir4_tests.sv
// Tests choose which sequences run. Pick one at run time with
//   +UVM_TESTNAME=fir4_directed_test   (directed sequences only)
//   +UVM_TESTNAME=fir4_random_test     (directed + constrained-random, default)
// and set the random count with +N=<count>.
//------------------------------------------------------------------------------

class fir4_base_test extends uvm_test;
    `uvm_component_utils(fir4_base_test)

    fir4_env env;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = fir4_env::type_id::create("env", this);
    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
        uvm_root::get().print_topology();   // prints the component tree at start-up
    endfunction

    // Each test overrides this to run its own sequences.
    virtual task run_sequences();
    endtask

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);     // keep the simulation running
        run_sequences();
        #100ns;                          // let the last outputs reach the scoreboard
        phase.drop_objection(this);      // nothing left to do: end the test
    endtask

    // Final PASS/FAIL line based on the UVM error count.
    function void report_phase(uvm_phase phase);
        uvm_report_server srv = uvm_report_server::get_server();
        int errs = srv.get_severity_count(UVM_ERROR) + srv.get_severity_count(UVM_FATAL);
        `uvm_info("TEST", (errs == 0) ? "RESULT: PASS" : $sformatf("RESULT: FAIL (%0d errors)", errs), UVM_NONE)
    endfunction
endclass


class fir4_directed_test extends fir4_base_test;
    `uvm_component_utils(fir4_directed_test)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual task run_sequences();
        fir4_directed_seq seq = fir4_directed_seq::type_id::create("seq");
        seq.start(env.agent.sqr);
    endtask
endclass


class fir4_random_test extends fir4_base_test;
    `uvm_component_utils(fir4_random_test)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual task run_sequences();
        fir4_directed_seq dseq = fir4_directed_seq::type_id::create("dseq");
        fir4_random_seq   rseq = fir4_random_seq::type_id::create("rseq");
        int n;
        if ($value$plusargs("N=%d", n)) rseq.num_items = n;

        dseq.start(env.agent.sqr);
        rseq.start(env.agent.sqr);
    endtask
endclass

endpackage

// ===== tb_top_uvm.sv =====
//------------------------------------------------------------------------------
// tb_top_uvm.sv
// UVM top level: clock, interface, DUT, assertions. Hands the interface to
// the UVM components through uvm_config_db, then calls run_test().
//
// Reuses the interface and assertions from ../tb.
//------------------------------------------------------------------------------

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
