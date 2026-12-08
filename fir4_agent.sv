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
