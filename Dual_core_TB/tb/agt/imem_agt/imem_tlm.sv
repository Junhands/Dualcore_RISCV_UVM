// =============================================================
// imem_tlm.sv — IMEM Fetch Transaction Item
// =============================================================

class imem_tlm extends uvm_sequence_item;
    `uvm_object_utils(imem_tlm)

    logic [31:0]  addr;
    logic [255:0] rdata;

    // Extracted individual instructions (8 x 32-bit from 256-bit cache line)
    logic [31:0]  instrs [8];

    // Number of valid (non-X) instructions in this cache line
    int valid_count;

    function new(string name = "imem_tlm");
        super.new(name);
        valid_count = 0;
    endfunction

    // Extract 8 instructions from 256-bit cache line
    // and count how many are valid (non-X)
    function void extract_instrs();
        valid_count = 0;
        for (int i = 0; i < 8; i++) begin
            instrs[i] = rdata[(7-i)*32 +: 32];
            if (!$isunknown(instrs[i]))
                valid_count++;
        end
    endfunction

    // Check if the first instruction is valid (non-X)
    // If instrs[0] is X, the entire cache line is past the program
    function bit is_valid();
        return !$isunknown(instrs[0]);
    endfunction

    function string convert2string();
        return $sformatf("IMEM_TLM: addr=0x%08h valid=%0d/8 rdata=0x%064h",
                         addr, valid_count, rdata);
    endfunction

endclass : imem_tlm
