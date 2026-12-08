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
