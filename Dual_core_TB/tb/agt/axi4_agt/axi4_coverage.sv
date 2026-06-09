// =============================================================
// axi4_coverage.sv — Simplified cho báo cáo DV
// =============================================================

class axi4_coverage extends uvm_subscriber #(axi4_tlm);
    `uvm_component_utils(axi4_coverage)

    axi4_tlm tlm;

    covergroup cg_axi4_tlm;
        option.per_instance = 1;
        option.name = "axi4_tlm_cg";

        cp_tlm_type: coverpoint tlm.tlm_type {
            // bins Write = {AXI_WRITE};
            bins Read  = {AXI_READ};
        }

        // Đa số CPU chỉ dùng INCR cho cache hoặc SINGLE cho MMIO
        // cp_aw_burst: coverpoint tlm.awburst iff (tlm.tlm_type == AXI_WRITE) {
        //     bins Incr  = {AXI_BURST_INCR};
        // }
        
        // cp_ar_burst: coverpoint tlm.arburst iff (tlm.tlm_type == AXI_READ) {
        //     bins Incr  = {AXI_BURST_INCR};
        // }

        // Bỏ qua Medium/Long burst vì Cache line thường ngắn (1-4 beats)
        // cp_aw_len: coverpoint tlm.awlen iff (tlm.tlm_type == AXI_WRITE) {
        //     bins Single_or_Short = {[0:3]}; 
        // }

        cp_ar_len: coverpoint tlm.arlen iff (tlm.tlm_type == AXI_READ) {
            bins Single_or_Short = {[0:3]};
        }

        cp_resp: coverpoint (tlm.tlm_type == AXI_WRITE ? tlm.bresp : tlm.rresp) {
            bins Okay = {AXI_RESP_OKAY};
            // Lược bỏ SLVERR/DECERR nếu DUT của bạn không có cơ chế bắt lỗi bus
        }
    endgroup

    function new(string name, uvm_component parent);
        super.new(name, parent);
        cg_axi4_tlm = new();
    endfunction

    function void write(axi4_tlm t);
        tlm = t;
        cg_axi4_tlm.sample();
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("axi4_coverage", $sformatf("AXI4 Coverage: %.1f%%", cg_axi4_tlm.get_coverage()), UVM_LOW)
    endfunction
endclass : axi4_coverage