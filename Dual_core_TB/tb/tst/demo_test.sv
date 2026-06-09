// =============================================================
// demo_test.sv — Demo/Sanity Test
// Basic test using imem.hex — verifies end-to-end flow
// =============================================================

class demo_test extends base_test;
    `uvm_component_utils(demo_test)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        `uvm_info(get_name(), "Demo test: using default imem.hex", UVM_LOW)
    endfunction

endclass : demo_test
