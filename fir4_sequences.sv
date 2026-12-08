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
