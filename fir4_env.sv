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
