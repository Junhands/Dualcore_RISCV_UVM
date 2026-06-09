// =============================================================
// axi4_monitor.sv — AXI4 Bus Monitor (Passive)
// Observes all 5 AXI4 channels and publishes transactions
// =============================================================

class axi4_monitor extends uvm_monitor;
    `uvm_component_utils(axi4_monitor)

    virtual axi4_if.monitor_mp vif;
    uvm_analysis_port #(axi4_tlm) ap;

    // Transaction counters
    int write_tlm_count;
    int read_tlm_count;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
        write_tlm_count = 0;
        read_tlm_count  = 0;

        if (!uvm_config_db #(virtual axi4_if.monitor_mp)::get(this, "", "axi4_vif", vif))
            `uvm_fatal("axi4_monitor", "Failed to get axi4_vif from config_db")
    endfunction

    task run_phase(uvm_phase phase);
        // Wait for reset de-assertion
        wait (vif.rst_n === 1'b1);
        @(vif.monitor_cb);

        fork
            monitor_write_channel();
            monitor_read_channel();
        join
    endtask

    // ============================================================
    // Write transaction monitor (AW → W → B)
    // ============================================================
    task monitor_write_channel();
        forever begin
            axi4_tlm tlm;
            tlm = axi4_tlm::type_id::create("axi4_wr_tlm");
            tlm.tlm_type = AXI_WRITE;

            // Wait for AW handshake
            do @(vif.monitor_cb);
            while (!(vif.monitor_cb.awvalid && vif.monitor_cb.awready));

            tlm.start_time = $time;
            tlm.awaddr     = vif.monitor_cb.awaddr;
            tlm.awlen      = vif.monitor_cb.awlen;
            tlm.awsize     = vif.monitor_cb.awsize;
            tlm.awburst    = axi4_burst_type_e'(vif.monitor_cb.awburst);
            tlm.awid       = vif.monitor_cb.awid;

            `uvm_info("axi4_monitor", $sformatf(
                "AW handshake: addr=0x%08h id=%0d len=%0d size=%0d burst=%s",
                tlm.awaddr, tlm.awid, tlm.awlen, tlm.awsize, tlm.awburst.name()), UVM_NONE)

            // Wait for W handshake (with WLAST)
            do @(vif.monitor_cb);
            while (!(vif.monitor_cb.wvalid && vif.monitor_cb.wready));

            tlm.wdata = vif.monitor_cb.wdata;
            tlm.wstrb = vif.monitor_cb.wstrb;
            tlm.wlast = vif.monitor_cb.wlast;
            tlm.wid   = vif.monitor_cb.wid;

            // Wait for B handshake
            do @(vif.monitor_cb);
            while (!(vif.monitor_cb.bvalid && vif.monitor_cb.bready));

            tlm.bresp    = axi4_resp_e'(vif.monitor_cb.bresp);
            tlm.bid      = vif.monitor_cb.bid;
            tlm.end_time = $time;

            write_tlm_count++;

            `uvm_info("axi4_monitor", $sformatf(
                "WRITE complete #%0d: addr=0x%08h resp=%s",
                write_tlm_count, tlm.awaddr, tlm.bresp.name()), UVM_NONE)

            ap.write(tlm);
        end
    endtask

    // ============================================================
    // Read transaction monitor (AR → R)
    // ============================================================
    task monitor_read_channel();
        forever begin
            axi4_tlm tlm;
            tlm = axi4_tlm::type_id::create("axi4_rd_tlm");
            tlm.tlm_type = AXI_READ;

            // Wait for AR handshake
            do @(vif.monitor_cb);
            while (!(vif.monitor_cb.arvalid && vif.monitor_cb.arready));

            tlm.start_time = $time;
            tlm.araddr     = vif.monitor_cb.araddr;
            tlm.arlen      = vif.monitor_cb.arlen;
            tlm.arsize     = vif.monitor_cb.arsize;
            tlm.arburst    = axi4_burst_type_e'(vif.monitor_cb.arburst);
            tlm.arid       = vif.monitor_cb.arid;

            `uvm_info("axi4_monitor", $sformatf(
                "AR handshake: araddr=0x%016h id=%0d len=%0d size=%0d burst=%s",
                tlm.araddr, tlm.arid, tlm.arlen, tlm.arsize, tlm.arburst.name()), UVM_NONE)

            // Wait for R handshake with RLAST
            do @(vif.monitor_cb);
            while (!(vif.monitor_cb.rvalid && vif.monitor_cb.rready && vif.monitor_cb.rlast));

            tlm.rdata    = vif.monitor_cb.rdata;
            tlm.rresp    = axi4_resp_e'(vif.monitor_cb.rresp);
            tlm.rlast    = vif.monitor_cb.rlast;
            tlm.rid      = vif.monitor_cb.rid;
            tlm.end_time = $time;

            read_tlm_count++;

            `uvm_info("axi4_monitor", $sformatf(
                "READ complete #%0d: araddr=0x%016h imem=%0b dmem=%0b resp=%s",
                read_tlm_count, tlm.araddr, tlm.is_imem_read(), tlm.is_dmem_read(), tlm.rresp.name()), UVM_NONE)

            ap.write(tlm);
        end
    endtask

    // ============================================================
    // Report summary
    // ============================================================
    function void report_phase(uvm_phase phase);
        `uvm_info("axi4_monitor", $sformatf(
            "AXI4 Monitor Summary: %0d writes, %0d reads",
            write_tlm_count, read_tlm_count), UVM_NONE)
    endfunction

endclass : axi4_monitor
