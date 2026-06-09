// =============================================================
// axi4_tlm.sv — AXI4 Transaction Item
// Captures complete AXI4 read/write transactions
// =============================================================

class axi4_tlm extends uvm_sequence_item;
    `uvm_object_utils(axi4_tlm)

    // ---- Transaction type ----
    axi4_tlm_type_e   tlm_type;

    // ---- Write Address Channel ----
    logic [31:0]      awaddr;
    logic [7:0]       awlen;
    logic [2:0]       awsize;
    axi4_burst_type_e awburst;
    logic [3:0]       awid;

    // ---- Write Data Channel ----
    logic [255:0]     wdata;
    logic [31:0]      wstrb;
    logic             wlast;
    logic [3:0]       wid;

    // ---- Write Response Channel ----
    axi4_resp_e       bresp;
    logic [3:0]       bid;

    // ---- Read Address Channel ----
    logic [63:0]      araddr;      // [63:32] = i-mem, [31:0] = d-mem
    logic [7:0]       arlen;
    logic [2:0]       arsize;
    axi4_burst_type_e arburst;
    logic [3:0]       arid;

    // ---- Read Data Channel ----
    logic [511:0]     rdata;       // [511:256] = i-mem, [255:0] = d-mem
    axi4_resp_e       rresp;
    logic             rlast;
    logic [3:0]       rid;

    // ---- Timestamps ----
    time              start_time;
    time              end_time;

    function new(string name = "axi4_tlm");
        super.new(name);
    endfunction

    // ---- Helper: Get address region ----
    function addr_region_e get_write_region();
        // Write always goes to d-mem (based on DUT design)
        return ADDR_REGION_DMEM;
    endfunction

    function bit is_imem_read();
        return (araddr[63:32] != 32'd0);
    endfunction

    function bit is_dmem_read();
        return (araddr[31:0] != 32'd0);
    endfunction

    // ---- Pretty print ----
    function string convert2string();
        if (tlm_type == AXI_WRITE)
            return $sformatf(
                "AXI4_WR: addr=0x%08h data=0x%064h strb=0x%08h id=%0d burst=%s len=%0d size=%0d resp=%s [%0t→%0t]",
                awaddr, wdata, wstrb, awid, awburst.name(), awlen, awsize, bresp.name(), start_time, end_time);
        else
            return $sformatf(
                "AXI4_RD: araddr=0x%016h rdata=0x%0128h id=%0d burst=%s len=%0d size=%0d resp=%s last=%0b [%0t→%0t]",
                araddr, rdata, arid, arburst.name(), arlen, arsize, rresp.name(), rlast, start_time, end_time);
    endfunction

endclass : axi4_tlm
