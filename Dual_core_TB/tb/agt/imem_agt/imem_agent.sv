// =============================================================
// imem_agent.sv — IMEM Passive Agent
// =============================================================

class imem_agent extends uvm_agent;
    `uvm_component_utils(imem_agent)

    imem_monitor monitor;
    instruction_coverage coverage;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        // Always passive — no driver, no sequencer
        is_active = UVM_PASSIVE;
        monitor = imem_monitor::type_id::create("monitor", this);
        coverage = instruction_coverage::type_id::create("coverage", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        monitor.ap.connect(coverage.analysis_export);
    endfunction

endclass : imem_agent
