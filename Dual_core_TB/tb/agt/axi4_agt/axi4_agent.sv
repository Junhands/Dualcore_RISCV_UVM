// =============================================================
// axi4_agent.sv — AXI4 Passive VIP Agent
// Passive mode: monitor + coverage only (no driver/sequencer)
// =============================================================

class axi4_agent extends uvm_agent;
    `uvm_component_utils(axi4_agent)

    axi4_monitor  monitor;
    axi4_coverage coverage;

    // Configuration
    bit has_coverage = 1;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        // ---- Always PASSIVE — no driver, no sequencer ----
        is_active = UVM_PASSIVE;

        // Create monitor
        monitor = axi4_monitor::type_id::create("monitor", this);

        // Create coverage collector (optional)
        if (has_coverage) begin
            coverage = axi4_coverage::type_id::create("coverage", this);
        end
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);

        // Connect monitor → coverage
        if (has_coverage && coverage != null) begin
            monitor.ap.connect(coverage.analysis_export);
        end
    endfunction

endclass : axi4_agent
