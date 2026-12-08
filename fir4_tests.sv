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
