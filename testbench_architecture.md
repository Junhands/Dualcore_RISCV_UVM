# Kiến trúc và Luồng Hoạt động của Testbench (Dualcore_TB_V2)

Tài liệu này cung cấp sơ đồ khối cấu trúc và sơ đồ luồng hoạt động của hệ thống Testbench kiểm thử bộ vi xử lý Dual-Core (RV64IM + FPU). Các sơ đồ được thiết kế đơn giản, rõ ràng, sử dụng định dạng Mermaid để dễ dàng chèn trực tiếp vào báo cáo kỹ thuật hoặc tài liệu Markdown.

---

## 1. Sơ đồ khối cấu trúc Testbench (Block Diagram)

Sơ đồ dưới đây thể hiện sự tương tác giữa môi trường Python (dùng để sinh test và điều khiển mô phỏng) với môi trường SystemVerilog/UVM Testbench và thiết kế đang được kiểm thử (DUT).

```mermaid
graph TB
    subgraph Python_Env["Môi trường Python (Tạo & Điều khiển)"]
        RG["riscv_gen.py<br/>(Sinh tập lệnh ngẫu nhiên)"]
        BI["bisect_instr.py<br/>(Debug từng bước - Bisection)"]
        RE["regression.py<br/>(Chạy hồi quy tự động)"]
    end

    subgraph SV_UVM_TB["SystemVerilog / UVM Testbench"]
        TOP["top.sv<br/>(Khối liên kết Top-level)"]
        
        subgraph UVM_Component["UVM Environment"]
            SB["Scoreboard (sb.sv)<br/>(So sánh & Đánh giá)"]
            IM_MON["imem_monitor<br/>(Giám sát instruction fetch)"]
            AXI_MON["axi4_monitor<br/>(Giám sát giao tiếp Bus)"]
            RM["dual_core_model (reference_model.sv)<br/>(Golden Model)"]
        end

        subgraph Interfaces["Interfaces & Probes"]
            IM_IF["imem_if"]
            AXI_IF["axi4_if"]
            PR_IF["dut_probe_if<br/>(Dò tín hiệu nội bộ DUT)"]
        end
    end

    subgraph DUT_System["Thiết kế được kiểm thử (DUT - dual_top)"]
        DUT_CPU["CPU & FPU Cores"]
        DUT_CACHE["I-Cache & D-Cache"]
        DUT_SDRAM["SDRAM Wrapper"]
        DUT_AXI["AXI Interconnect"]
    end

    %% Luồng dữ liệu và điều khiển
    RE -->|Gọi sinh test| RG
    BI -->|Cắt ngắn lệnh + HALT| RG
    RG -->|Ghi file| IMEM_HEX["imem.hex"]
    
    RE -->|Kích hoạt mô phỏng| TOP
    BI -->|Kích hoạt mô phỏng| TOP
    IMEM_HEX -.->|$readmemh| DUT_SDRAM
    IMEM_HEX -.->|$readmemh| RM

    TOP --> DUT_System
    
    DUT_SDRAM ===>|Tín hiệu bộ nhớ| IM_IF
    DUT_AXI ===>|Giao dịch AXI| AXI_IF
    DUT_CPU -.->|Dữ liệu RF / Cache| PR_IF
    
    IM_IF --> IM_MON
    AXI_IF --> AXI_MON
    
    IM_MON -->|imem_tlm| SB
    AXI_MON -->|axi4_tlm| SB
    
    PR_IF -.->|Đọc trực tiếp CPU_RF/FPU_RF/D-Cache| SB
    
    SB -->|Kích hoạt mô hình chạy| RM
    RM -.->|Dữ liệu kết quả| SB
    
    SB -->|Xuất file báo cáo| REP["dual_core_v2_report.txt"]
    
    %% Styling đơn giản, trang nhã cho báo cáo
    classDef python fill:#f5f5f7,stroke:#666,stroke-width:1px,color:#333;
    classDef uvm fill:#eef2f7,stroke:#4a76a8,stroke-width:1px,color:#333;
    classDef interface fill:#fffdf0,stroke:#d4a373,stroke-width:1px,color:#333;
    classDef dut fill:#f0fbf0,stroke:#588157,stroke-width:1px,color:#333;
    
    class RG,BI,RE python;
    class SB,IM_MON,AXI_MON,RM UVM_Component;
    class IM_IF,AXI_IF,PR_IF interface;
    class DUT_System,DUT_CPU,DUT_CACHE,DUT_SDRAM,DUT_AXI dut;
```

---

## 2. Luồng hoạt động của hệ thống (Activity & Simulation Flow)

Sơ đồ tuần tự thể hiện cách thức môi trường kiểm thử tương tác tự động để phát hiện lỗi lệnh (Instruction Bisection Debugging Flow):

```mermaid
sequenceDiagram
    autonumber
    actor Dev as Người dùng / Regression Script
    participant Bisect as bisect_instr.py
    participant Gen as riscv_gen.py
    participant Top as top.sv (Simulation Top)
    participant RM as Reference Model (SV Class)
    participant DUT as DUT (CPU / FPU / Memory)
    participant SB as Scoreboard (sb.sv)

    Dev->>Bisect: Kích hoạt debug bisection
    loop Thử nghiệm tăng dần từ 1 đến N lệnh
        Bisect->>Gen: Yêu cầu sinh file hex với N lệnh + HALT (NOP)
        Gen-->>Bisect: Tạo/ghi đè file imem.hex
        Bisect->>Top: Chạy mô phỏng (gọi `make run`)
        Top->>DUT: Nạp imem.hex vào bộ nhớ SDRAM
        Top->>RM: Nạp imem.hex vào bộ nhớ tham chiếu của Reference Model
        DUT->>DUT: Thực thi lệnh trong pipeline cho đến khi gặp HALT
        Note over DUT: Monitor ghi nhận các giao dịch qua Interface
        Top->>SB: Kết thúc pha chạy mô phỏng (check_phase)
        SB->>RM: Thực thi ref_model.main_phase() để tính toán trạng thái Golden
        SB->>DUT: Đọc trực tiếp CPU RF, FPU RF, D-Cache thông qua dut_probe_if
        SB->>SB: So sánh kết quả thực tế (DUT) vs lý thuyết (Golden)
        SB-->>Bisect: Trả về kết quả PASS / FAIL chi tiết
        break Nếu phát hiện lỗi đầu tiên & stop-on-fail
            Bisect->>Dev: Báo cáo chính xác lệnh gây lỗi và sự khác biệt thanh ghi
        end
    end
```

---

## 3. Giải thích chức năng các thành phần chính

### A. Các Script Python (Phần sinh dữ liệu & Điều khiển)
1. **`riscv_gen.py`**:
   - Bộ sinh lệnh ngẫu nhiên có ràng buộc (Constrained Random Instruction Generator) cho tập lệnh RV64IM.
   - Hạn chế các trường hợp chia cho 0, nhảy ra ngoài vùng nhớ bộ nhớ lệnh (misaligned access), kiểm soát hazard giữa các thanh ghi.
   - Xuất ra file `imem.hex` chứa mã máy (hex) kèm theo chú thích hợp ngữ (disassembly).
2. **`bisect_instr.py`**:
   - Công cụ gỡ lỗi gia số (Incremental instruction debugger).
   - Tự động hóa quá trình chạy mô phỏng với tập con tăng dần: Chạy lệnh 1, sau đó lệnh 1-2, lệnh 1-3,..., lệnh 1-N. Mỗi bước đều gắn thêm lệnh `HALT` (dạng `nop`) để dừng CPU đúng thời điểm.
   - Phân tích log để chỉ ra chính xác dòng lệnh nào đầu tiên gây ra sự sai lệch kết quả thanh ghi hoặc cache.
3. **`regression.py`**:
   - Trình chạy kiểm thử hồi quy. Chạy mô phỏng lặp lại nhiều lần với các hạt giống (seed) ngẫu nhiên để tăng độ bao phủ (coverage).

### B. Môi trường SystemVerilog / UVM Testbench
1. **`top.sv`**:
   - Khối top-level chứa nguồn xung clock, reset, thực hiện liên kết (binding) các probe từ module con bên trong DUT ra các interface của testbench.
   - Nạp file `imem.hex` vào SDRAM mô phỏng thông qua lệnh `$readmemh`.
2. **`dut_probe_if` (Probe Interface)**:
   - Giao tiếp đặc biệt cho phép Scoreboard truy cập trực tiếp (read-back) trạng thái các thanh ghi CPU (`registers[0]`), thanh ghi FPU (`regs[0]`), và nội dung D-Cache từ sâu bên trong DUT mà không cần kéo chân vật lý ra ngoài top-level.
3. **`dual_core_model` (`reference_model.sv`)**:
   - Mô hình tham chiếu kiến trúc (Golden Software Reference Model) viết bằng SystemVerilog.
   - Mô phỏng chính xác hành vi thực thi từng lệnh của RV64IM và FPU theo chuẩn kiến trúc, đóng vai trò làm mẫu để đối chiếu.
4. **Scoreboard (`sb.sv`)**:
   - Nhận thông tin phân tích giao dịch từ bộ giám sát (monitor).
   - Trong pha `check_phase`, chạy mô hình tham chiếu lý thuyết, đọc dữ liệu thanh ghi thực tế từ DUT qua probe, thực hiện so so sánh 3 thành phần: **CPU Register File**, **FPU Register File**, và **D-Cache**.
   - Xuất báo cáo mô phỏng ra file `dual_core_v2_report.txt`.
