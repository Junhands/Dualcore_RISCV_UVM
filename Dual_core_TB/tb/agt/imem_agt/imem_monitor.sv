// =============================================================
// imem_monitor.sv — IMEM Fetch Monitor (Passive)
// Observes I-cache line fetches from SDRAM
// =============================================================

class imem_monitor extends uvm_monitor;
    `uvm_component_utils(imem_monitor)

    virtual imem_if.monitor_mp vif;
    uvm_analysis_port #(imem_tlm) ap;

    int fetch_count;       // Number of cache line fetches (valid only)
    int instr_count;       // Total valid instructions captured
    int num_lines;         // Expected number of instructions (from config_db)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap = new("ap", this);
        fetch_count = 0;
        instr_count = 0;
        num_lines   = 0;
        if (!uvm_config_db #(virtual imem_if.monitor_mp)::get(this, "", "imem_vif", vif))
            `uvm_fatal("imem_monitor", "Failed to get imem_vif from config_db")
        // Get expected instruction count so we know when to stop
        if (!uvm_config_db #(int)::get(null, "uvm_test_top.env.scoreboard", "num_lines", num_lines))
            `uvm_warning("imem_monitor", "Could not get num_lines from config_db, will rely on X-detection only")
    endfunction

    task run_phase(uvm_phase phase);
        logic prev_ren = 0;
        bit   done     = 0;

        forever begin
            @(vif.monitor_cb);

            if (done) continue;
            // Rising-edge detection: capture only on 0→1 transition
            if (vif.monitor_cb.i_mem_ren && !prev_ren) begin
                imem_tlm tlm = imem_tlm::type_id::create("imem_tlm");
                tlm.addr  = vif.monitor_cb.i_mem_addr;
                tlm.rdata = vif.monitor_cb.i_mem_rdata;
                tlm.extract_instrs();
                // Stop if first instruction is X (past program end)
                if (!tlm.is_valid()) begin
                    `uvm_info("imem_monitor", $sformatf(
                        "End of program detected at addr=0x%08h (instrs contain X). Stopping capture.",
                        tlm.addr), UVM_LOW)
                    done = 1;
                end
                else begin
                    string msg;
                    int remaining;
                    fetch_count++;

                    // Clamp valid_count so we never exceed expected total
                    remaining = num_lines - instr_count;
                    if (num_lines > 0 && tlm.valid_count > remaining)
                        tlm.valid_count = remaining;

                    instr_count += tlm.valid_count;

                    msg = { "\n",
                            "================================================================\n",
                            $sformatf("  IMEM Fetch #%0d: addr=0x%08h (%0d valid instrs)\n", fetch_count, tlm.addr, tlm.valid_count),
                            "----------------------------------------------------------------\n" };
                    for (int i = 0; i < tlm.valid_count; i++) begin
                        msg = { msg, $sformatf("  [%0d] addr=0x%08h : instr=0x%08h\n", i, tlm.addr + i*4, tlm.instrs[i]) };
                    end
                    msg = { msg, $sformatf("  ---- cumulative: %0d / %0d instructions\n", instr_count, num_lines) };
                    msg = { msg, "================================================================" };
                    `uvm_info("imem_monitor", msg, UVM_LOW)
                    ap.write(tlm);

                    // Stop if we've captured all expected instructions
                    if (num_lines > 0 && instr_count >= num_lines) begin
                        `uvm_info("imem_monitor", $sformatf(
                            "All %0d expected instructions captured. Stopping.", num_lines), UVM_LOW)
                        done = 1;
                    end
                end
            end
            prev_ren = vif.monitor_cb.i_mem_ren;
        end
    endtask

    function void report_phase(uvm_phase phase);
        `uvm_info("imem_monitor", $sformatf(
            "Total: %0d cache-line fetches, %0d valid instructions",
            fetch_count, instr_count), UVM_LOW)
    endfunction

endclass : imem_monitor
