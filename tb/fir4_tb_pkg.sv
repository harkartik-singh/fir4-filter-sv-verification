//------------------------------------------------------------------------------
// fir4_tb_pkg.sv
// Class-based testbench for the 4-tap FIR filter.
//
//   generator --mailbox--> driver --> DUT --> monitor --mailbox--> scoreboard
//                                               |
//                                               +--> coverage
//
// The scoreboard holds a reference model of the filter and checks every
// output cycle against it.
//------------------------------------------------------------------------------
package fir4_tb_pkg;

    // Filter coefficients. Must match h0..h3 in fir4.vhd.
    localparam int H [4] = '{1, 2, 3, 4};
    localparam int H_SUM = 10;                   // 1+2+3+4
    localparam int Y_MAX = 127  * H_SUM;         //  1270, all taps at +127
    localparam int Y_MIN = -128 * H_SUM;         // -1280, all taps at -128

    //--------------------------------------------------------------------------
    // Transaction: what happens on the inputs in one clock cycle.
    //--------------------------------------------------------------------------
    class fir4_txn;
        rand bit              rst;
        rand bit              en;
        rand bit signed [7:0] x;

        // Reset is rare, en is usually on, and x is weighted toward the
        // corner values where arithmetic bugs (sign, overflow) tend to hide.
        constraint c_rst { rst dist {1 := 1, 0 := 49}; }
        constraint c_en  { en  dist {1 := 85, 0 := 15}; }
        constraint c_x   {
            x dist { -128 := 8, 127 := 8, 0 := 6, -1 := 4, 1 := 4,
                     [-127:-2] :/ 35, [2:126] :/ 35 };
        }

        function string str();
            return $sformatf("rst=%0b en=%0b x=%0d", rst, en, x);
        endfunction
    endclass

    //--------------------------------------------------------------------------
    // What the monitor sees on every rising edge.
    //--------------------------------------------------------------------------
    class fir4_obs;
        bit              rst;
        bit              en;
        bit signed [7:0] x;
        logic     [17:0] y;       // logic, so X/Z stays visible
        logic            valid;
    endclass

    //--------------------------------------------------------------------------
    // Generator: directed sequences first, then constrained-random ones.
    //--------------------------------------------------------------------------
    class fir4_generator;
        mailbox #(fir4_txn) gen2drv;
        int num_random;
        int num_sent;          // total transactions handed to the driver
        bit done;              // set when generation is finished

        function new(mailbox #(fir4_txn) gen2drv, int num_random);
            this.gen2drv    = gen2drv;
            this.num_random = num_random;
        endfunction

        // Send one sample with en=1 and no reset.
        task send(int val);
            fir4_txn t = new();
            t.rst = 0;
            t.en  = 1;
            t.x   = val;
            gen2drv.put(t);
            num_sent++;
        endtask

        task send_seq(int vals[$]);
            foreach (vals[i]) send(vals[i]);
        endtask

        task run();
            // Directed tests: known answers, and the extreme outputs that
            // random stimulus would almost never reach.
            send_seq({1, 0, 0, 0, 0});                        // impulse  -> 1,2,3,4,0
            send_seq({1, 1, 1, 1, 1});                        // step     -> 1,3,6,10,10
            send_seq({127, 127, 127, 127, 127});              // max      -> +1270
            send_seq({-128, -128, -128, -128, -128});         // min      -> -1280
            send_seq({127, -128, 127, -128, 127, -128});      // alternating signs
            send_seq({0, 0, 0, 0, 0});                        // flush to zero

            // Constrained-random tests.
            repeat (num_random) begin
                fir4_txn t = new();
                if (!t.randomize())
                    $fatal(1, "randomize() failed");
                gen2drv.put(t);
                num_sent++;
            end
            done = 1;
        endtask
    endclass

    //--------------------------------------------------------------------------
    // Driver: puts one transaction on the pins per clock cycle.
    //--------------------------------------------------------------------------
    class fir4_driver;
        virtual fir4_if vif;
        mailbox #(fir4_txn) gen2drv;
        int num_driven;

        function new(virtual fir4_if vif, mailbox #(fir4_txn) gen2drv);
            this.vif     = vif;
            this.gen2drv = gen2drv;
        endfunction

        // Hold reset for 3 cycles before any stimulus.
        task reset();
            vif.drv_cb.rst  <= 1;
            vif.drv_cb.en   <= 0;
            vif.drv_cb.x_in <= '0;
            repeat (3) @(vif.drv_cb);
            vif.drv_cb.rst <= 0;
        endtask

        task run();
            fir4_txn t;
            forever begin
                gen2drv.get(t);
                @(vif.drv_cb);
                vif.drv_cb.rst  <= t.rst;
                vif.drv_cb.en   <= t.en;
                vif.drv_cb.x_in <= t.x;
                num_driven++;
            end
        endtask
    endclass

    //--------------------------------------------------------------------------
    // Monitor: samples every pin on every rising edge.
    //--------------------------------------------------------------------------
    class fir4_monitor;
        virtual fir4_if vif;
        mailbox #(fir4_obs) mon2sb;

        function new(virtual fir4_if vif, mailbox #(fir4_obs) mon2sb);
            this.vif    = vif;
            this.mon2sb = mon2sb;
        endfunction

        task run();
            forever begin
                fir4_obs o = new();
                @(vif.mon_cb);
                o.rst   = vif.mon_cb.rst;
                o.en    = vif.mon_cb.en;
                o.x     = vif.mon_cb.x_in;
                o.y     = vif.mon_cb.y_out;
                o.valid = vif.mon_cb.valid_out;
                mon2sb.put(o);
            end
        endtask
    endclass

    //--------------------------------------------------------------------------
    // Functional coverage: did the stimulus reach the cases we care about?
    //--------------------------------------------------------------------------
    class fir4_coverage;
        int x_val, x_sign, y_val;
        bit en_val, rst_val;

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
                bins min      = {Y_MIN};
                bins neg      = {[Y_MIN+1:-1]};
                bins zero     = {0};
                bins pos      = {[1:Y_MAX-1]};
                bins max      = {Y_MAX};
            }
        endgroup

        // Control signals, every cycle.
        covergroup cg_control;
            cp_rst: coverpoint rst_val {
                bins idle      = {0};
                bins in_reset  = {1};
                bins reset_mid_run = (0 => 1);
            }
            cp_en: coverpoint en_val iff (!rst_val) {
                bins off          = {0};
                bins on           = {1};
                bins back_to_back = (1 [*4]);   // 4 samples in a row
                bins gap          = (1 => 0 => 1);
            }
        endgroup

        function new();
            cg_input   = new();
            cg_output  = new();
            cg_control = new();
        endfunction

        function void sample(fir4_obs o);
            rst_val = o.rst;
            en_val  = o.en;
            cg_control.sample();

            if (!o.rst && o.en) begin
                x_val  = o.x;
                x_sign = (o.x > 0) ? 1 : (o.x < 0) ? -1 : 0;
                cg_input.sample();
            end

            if (o.valid === 1'b1 && !$isunknown(o.y)) begin
                y_val = $signed(o.y);
                cg_output.sample();
            end
        endfunction

        function void report();
            $display("  Coverage  input   : %6.2f %%", cg_input.get_coverage());
            $display("  Coverage  output  : %6.2f %%", cg_output.get_coverage());
            $display("  Coverage  control : %6.2f %%", cg_control.get_coverage());
        endfunction
    endclass

    //--------------------------------------------------------------------------
    // Scoreboard: reference model + checker.
    //
    // The monitor samples just before each rising edge, so on every edge we
    // see (a) the inputs about to be clocked in and (b) the outputs produced
    // by the previous edge. So each cycle we first check the outputs against
    // what the model predicted last cycle, then feed the new inputs to the model.
    //--------------------------------------------------------------------------
    class fir4_scoreboard;
        mailbox #(fir4_obs) mon2sb;
        fir4_coverage cov;

        // Reference model state
        int taps [3];          // x[n-1], x[n-2], x[n-3]
        int exp_y;
        bit exp_valid;
        bit model_ready;       // false until the first reset is seen

        int num_checks, num_errors, num_outputs;

        function new(mailbox #(fir4_obs) mon2sb, fir4_coverage cov);
            this.mon2sb = mon2sb;
            this.cov    = cov;
        endfunction

        function void check(fir4_obs o);
            num_checks++;
            if (o.valid !== exp_valid) begin
                num_errors++;
                $error("[SB] valid_out=%b, expected %b at %0t", o.valid, exp_valid, $time);
            end
            if ($isunknown(o.y) || $signed(o.y) != exp_y) begin
                num_errors++;
                $error("[SB] y_out=%0d, expected %0d at %0t", $signed(o.y), exp_y, $time);
            end
            if (o.valid === 1'b1) num_outputs++;
        endfunction

        function void update_model(fir4_obs o);
            if (o.rst) begin
                taps        = '{0, 0, 0};
                exp_y       = 0;
                exp_valid   = 0;
                model_ready = 1;
            end
            else if (o.en) begin
                exp_y     = H[0]*o.x + H[1]*taps[0] + H[2]*taps[1] + H[3]*taps[2];
                exp_valid = 1;
                taps[2]   = taps[1];
                taps[1]   = taps[0];
                taps[0]   = o.x;
            end
            else begin
                exp_valid = 0;   // y_out holds its last value
            end
        endfunction

        task run();
            fir4_obs o;
            forever begin
                mon2sb.get(o);
                if (model_ready) check(o);
                update_model(o);
                if (model_ready) cov.sample(o);
            end
        endtask

        function void report();
            $display("  Cycles checked    : %0d", num_checks);
            $display("  Outputs checked   : %0d (valid_out = 1)", num_outputs);
            $display("  Mismatches        : %0d", num_errors);
        endfunction
    endclass

    //--------------------------------------------------------------------------
    // Environment: builds everything, runs the test, prints the summary.
    //--------------------------------------------------------------------------
    class fir4_env;
        mailbox #(fir4_txn) gen2drv = new();
        mailbox #(fir4_obs) mon2sb  = new();

        fir4_generator  gen;
        fir4_driver     drv;
        fir4_monitor    mon;
        fir4_scoreboard sb;
        fir4_coverage   cov;
        virtual fir4_if vif;
        int num_random;

        function new(virtual fir4_if vif, int num_random);
            this.vif        = vif;
            this.num_random = num_random;
            cov = new();
            gen = new(gen2drv, num_random);
            drv = new(vif, gen2drv);
            mon = new(vif, mon2sb);
            sb  = new(mon2sb, cov);
        endfunction

        task run();
            fork
                mon.run();
                sb.run();
            join_none

            drv.reset();

            fork
                gen.run();
                drv.run();
            join_none

            // Wait until every transaction has been driven, then give the
            // last outputs a few cycles to reach the scoreboard.
            wait (gen.done && drv.num_driven == gen.num_sent);
            repeat (5) @(vif.mon_cb);

            report();
        endtask

        function void report();
            $display("");
            $display("================ fir4 testbench summary ================");
            $display("  Transactions      : %0d (%0d directed + %0d random)",
                     drv.num_driven, drv.num_driven - num_random, num_random);
            sb.report();
            cov.report();
            // PASS needs zero mismatches AND real outputs checked, so a
            // testbench that never drives the DUT can't pass by accident.
            if (sb.num_errors == 0 && sb.num_outputs > 0)
                $display("  RESULT            : PASS");
            else
                $display("  RESULT            : FAIL");
            $display("========================================================");
        endfunction
    endclass

endpackage
