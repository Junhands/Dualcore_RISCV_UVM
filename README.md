# Hệ thống Vi xử lý Dual-Core RISC-V (RV64IM + FPU) & Môi trường Kiểm thử UVM

Dự án này bao gồm thiết kế phần cứng vi xử lý Dual-Core RISC-V (hỗ trợ tập lệnh RV64IM và bộ tính toán dấu phẩy động FPU 64-bit) cùng môi trường kiểm thử tự động phân tầng nâng cao sử dụng **UVM (Universal Verification Methodology)** và các công cụ bổ trợ bằng Python.

---

## 1. Kiến trúc Hệ thống (System Architecture)

Hệ thống được thiết kế với cấu trúc Dual-Core, tích hợp các khối thành phần chính:
* **CPU Core**: Vi xử lý pipeline hỗ trợ tập lệnh chuẩn RISC-V 64-bit RV64IM (bao gồm ALU, đơn vị nhân/chia cứng, bộ quản lý hazard và pipeline stage registers).
* **FPU Core**: Bộ xử lý số thực dấu phẩy động 64-bit tương thích chuẩn IEEE 754.
* **MMU (Memory Management Unit)**: Bộ quản lý bộ nhớ phục vụ dịch địa chỉ và phân quyền truy cập.
* **Cache**: I-Cache (Instruction Cache) và D-Cache (Data Cache) riêng biệt cho mỗi core để tối ưu tốc độ truy cập.
* **AXI4 Interconnect**: Hệ thống bus kết nối nội bộ AXI4 hiệu năng cao, điều phối giao tiếp giữa các CPU Core, Cache, MMU và SDRAM ngoại vi.

---

## 2. Cấu trúc Thư mục Dự án

```text
Dualcore/
├── CPU/                        # Mã nguồn RTL của CPU Core (ALU, Control, Hazard Unit, Pipeline...)
├── FPU/ & Co_FPU64/            # Mã nguồn RTL của đơn vị xử lý số thực dấu phẩy động (FPU)
├── MMU/                        # Mã nguồn RTL của bộ quản lý bộ nhớ (Memory Management Unit)
├── AXI_4/                      # Mã nguồn hệ thống Bus và Interconnect chuẩn AXI4
├── Dual_core/                  # Module tích hợp cấp cao nhất của hệ thống Dual-Core
├── TB/                         # Môi trường kiểm thử UVM (Verification Environment)
│   ├── dut/                    # Wrapper và các header file kết nối DUT
│   ├── inf/                    # Các SystemVerilog Interface (imem_if, axi4_if, dut_probe_if...)
│   ├── mem/                    # Thư mục chứa chương trình máy chạy thực tế (imem.hex)
│   ├── gen/                    # Các script Python sinh test, bisection debug, và điều khiển hồi quy
│   │   ├── riscv_gen.py        # Sinh mã máy ngẫu nhiên có ràng buộc (Constrained Random Generator)
│   │   ├── riscv_asm.py        # Hỗ trợ dịch hợp ngữ assembly trực tiếp sang file hex
│   │   ├── bisect_instr.py     # Cô lập lỗi tự động bằng phương pháp chia đôi (Bisection Debugging)
│   │   ├── regression.py       # Chạy kiểm thử hồi quy hàng loạt với hạt giống (seed) ngẫu nhiên
│   │   └── cov_runner.py       # Quản lý chạy mô phỏng thu thập coverage tự động
│   ├── tb/                     # Các thành phần UVM Component (Agent, Env, Scoreboard, Model...)
│   │   ├── agt/                # Các UVM Agent (imem_agt, passive axi4_agt)
│   │   ├── chk/                # Scoreboard (sb.sv) & Reference Model (reference_model.sv)
│   │   ├── env/                # UVM Environment & Top-level simulation block (top.sv)
│   │   ├── tst/                # Các UVM Test Cases (test_pkg.svh)
│   │   └── udf/                # Định nghĩa kiểu dữ liệu chung và gói cấu hình (tb_udf_pkg.svh)
│   └── sim/                    # Thư mục chạy mô phỏng chính (chứa Makefile, sim.do...)
└── README.md                   # Tài liệu hướng dẫn sử dụng (File này)
```

---

## 3. Kiến trúc Môi trường Kiểm thử UVM (UVM Testbench)

Môi trường kiểm thử được thiết kế theo cấu trúc phân tầng chuẩn UVM kết hợp cơ chế **quan sát trực tiếp (Probing)** và **mô hình tham chiếu (Reference Model)** để đảm bảo tính chính xác tối đa.

### Sơ đồ khối cấu trúc Testbench (Block Diagram)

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

    classDef python fill:#f5f5f7,stroke:#666,stroke-width:1px,color:#333;
    classDef uvm fill:#eef2f7,stroke:#4a76a8,stroke-width:1px,color:#333;
    classDef interface fill:#fffdf0,stroke:#d4a373,stroke-width:1px,color:#333;
    classDef dut fill:#f0fbf0,stroke:#588157,stroke-width:1px,color:#333;
    
    class RG,BI,RE python;
    class SB,IM_MON,AXI_MON,RM UVM_Component;
    class IM_IF,AXI_IF,PR_IF interface;
    class DUT_System,DUT_CPU,DUT_CACHE,DUT_SDRAM,DUT_AXI dut;
```

### Các thành phần chính của Testbench

1. **`top.sv`**: Khối top-level chứa nguồn xung clock, reset, và thực hiện liên kết (binding) các tín hiệu phần cứng. Nó sử dụng `$readmemh` để nạp mã máy `imem.hex` vào bộ nhớ SDRAM mô phỏng và Reference Model.
2. **`dut_probe_if` (Probe Interface)**: Sử dụng cơ chế `bind` của SystemVerilog để đọc trực tiếp trạng thái Register File (CPU/FPU) và nội dung D-Cache từ sâu bên trong DUT mà không cần kéo chân vật lý ra ngoài. Dữ liệu được bắt tại thời điểm lệnh "Commit" ở stage cuối của pipeline.
3. **`axi4_agt` (Passive Agent)**: Chỉ hoạt động ở chế độ giám sát (Passive Monitor), thu thập các giao dịch đọc/ghi dữ liệu trên Bus AXI4 dựa trên các sự kiện handshake (VALID/READY).
4. **`reference_model.sv` (Golden Model)**: Mô phỏng hoạt động kiến trúc của CPU RISC-V RV64IM + FPU bằng SystemVerilog để duy trì trạng thái thanh ghi và bộ nhớ lý thuyết chuẩn.
5. **`sb.sv` (Scoreboard)**: Trong pha `check_phase`, Scoreboard chạy Reference Model, nhận dữ liệu thực tế từ DUT qua Probe Interface và so sánh 3 thành phần chính: **CPU Register File**, **FPU Register File**, và **D-Cache**. Mọi lỗi sai lệch (Mismatch) sẽ được báo cáo chi tiết kèm theo mã lệnh và giá trị sai lệch ra file `dual_core_v2_report.txt`.

---

## 4. Hướng dẫn Sử dụng (Usage Guide)

Các thao tác kiểm thử và mô phỏng được thực hiện thông qua `Makefile` trong thư mục `TB/sim`.

### 4.1. Thiết lập Môi trường (Environment Setup)

Trước khi chạy mô phỏng, bạn cần thiết lập biến môi trường `UVM_TB_DIR` trỏ tới thư mục `TB` của dự án.

* **Trên Linux (Bash)**:
  ```bash
  cd TB
  source env.sh
  ```
* **Trên Windows (PowerShell)**:
  ```powershell
  $env:UVM_TB_DIR="d:\VivadoDesigns\Dualcore\TB"
  cd d:\VivadoDesigns\Dualcore\TB\sim
  ```

---

### 4.2. Biên dịch và Chạy Mô phỏng Cơ bản

* **Biên dịch toàn bộ Testbench & DUT**:
  ```powershell
  make compile
  ```
* **Chạy mô phỏng ở chế độ dòng lệnh (Batch mode)**:
  ```powershell
  make run test_name=demo_test
  ```
* **Chạy mô phỏng và mở giao diện GUI của QuestaSim**:
  ```powershell
  make gui test_name=demo_test
  ```
* **Quy trình đầy đủ (Dịch + Chạy)**:
  ```powershell
  make all test_name=demo_test
  ```
* **Xóa các file tạm sinh ra trong quá trình mô phỏng**:
  ```powershell
  make clean
  ```

---

### 4.3. Sinh Test Case ngẫu nhiên (Random Instruction Generation)

Mã máy mô phỏng được sinh ngẫu nhiên thông qua bộ sinh lệnh Python (`riscv_gen.py`), tự động tránh các trường hợp chia cho 0, nhảy lệch địa chỉ (misaligned access), và kiểm soát hazard giữa các thanh ghi.

* **Sinh tập lệnh ngẫu nhiên chuẩn (50 lệnh)**:
  ```powershell
  make gen
  ```
* **Sinh tập lệnh ngẫu nhiên với hạt giống (seed) cố định**:
  ```powershell
  make gen_seed seed=12345
  ```
* **Sinh tập lệnh với mật độ xung đột dữ liệu cao (Hazard Stress Test)**:
  ```powershell
  make gen_stress
  ```
* **Sinh tập lệnh chứa nhiều nhánh rẽ (Branch-heavy instructions)**:
  ```powershell
  make gen_branch
  ```
* **Dịch một file hợp ngữ assembly viết tay (`TB/gen/assembly.txt`) thành hex**:
  ```powershell
  make asm asm_file=assembly.txt
  ```

---

### 4.4. Gỡ lỗi tự động với Bisection (Bisection Debugging)

Khi chạy một tập lệnh dài và gặp lỗi Mismatch, việc tìm kiếm lệnh đầu tiên gây lỗi rất mất thời gian. Công cụ `bisect_instr.py` sẽ tự động thực hiện chạy mô phỏng tăng dần (lệnh 1, lệnh 1-2, lệnh 1-3...) kèm lệnh `HALT` để cô lập chính xác dòng lệnh gây lỗi đầu tiên.

* **Chạy bisection kiểm tra toàn bộ**:
  ```powershell
  make bisect
  ```
* **Chạy bisection và dừng ngay khi phát hiện lỗi đầu tiên**:
  ```powershell
  make bisect_fast
  ```
* **Chạy hồi quy tự động kết hợp bisection nhiều lần**:
  ```powershell
  make regressive_bisect runs=10 num=50
  ```

---

## 5. Thu thập và Phân tích Functional Coverage

Hệ thống hỗ trợ thu thập độ bao phủ mã nguồn và chức năng (Functional Coverage) trên simulator Questasim.

### Sơ đồ Luồng hoạt động thu thập Coverage

```mermaid
sequenceDiagram
    autonumber
    actor Dev as Kỹ sư Kiểm thử
    participant Make as Makefile
    participant Runner as cov_runner.py
    participant Sim as Questasim (vsim)
    participant Merg as vcover merge

    Dev->>Make: make coverage runs=10
    Note over Make: Reset & Biên dịch lại với cờ +cover
    Make->>Runner: Kích hoạt chạy 10 hạt giống (seed) ngẫu nhiên
    loop Lặp lại 10 lần
        Runner->>Sim: Khởi chạy mô phỏng với seed ngẫu nhiên
        Note over Sim: Thực thi và tích lũy dữ liệu coverage
        Sim-->>Runner: Lưu database coverage riêng lẻ (run_i.ucdb)
    end
    Make->>Merg: Gọi lệnh vcover merge
    Merg-->>Make: Gộp tất cả run_*.ucdb thành database duy nhất top.ucdb
    Make-->>Dev: Báo cáo kết quả gộp hoàn tất
    Dev->>Make: make coverage_view
    Make->>Sim: Khởi chạy vsim -viewcov top.ucdb
    Note over Sim: Hiển thị giao diện GUI phân tích Coverage
```

### 5.1. Cơ chế cộng dồn Coverage (Accumulation vs Reset)

> [!IMPORTANT]
> **Giải đáp cơ chế cộng dồn coverage trong các kịch bản hồi quy (regression):**
> * **`make coverage` (Chạy mới hoàn toàn - Reset)**: Lệnh này sẽ thực hiện dọn dẹp các file `.ucdb` cũ, biên dịch lại DUT với cờ đo coverage, chạy mô phỏng `N` lần để sinh ra các file `run_*.ucdb` tương ứng với mỗi seed, sau đó gộp tất cả thành file database gộp `top.ucdb`. Mỗi lần chạy lệnh này, dữ liệu cũ sẽ bị **xóa và tính lại từ đầu**.
> * **`make coverage_accumulate` (Cộng dồn - Accumulate)**: Lệnh này sẽ chạy thêm các lượt mô phỏng mới với các hạt giống ngẫu nhiên khác nhau, sinh ra các file `run_*.ucdb` mới, sau đó thực hiện gộp trực tiếp dữ liệu mới này vào file `top.ucdb` đã có sẵn từ trước. Cách này giúp bạn **tăng dần coverage tích lũy** qua nhiều đợt kiểm thử mà không làm mất kết quả của các lần chạy trước đó.

---

### 5.2. Các lệnh thu thập và xem báo cáo Coverage

* **Biên dịch và chạy đo coverage mặc định (1 run, sinh `top.ucdb`)**:
  ```powershell
  make coverage
  ```
* **Chạy hồi quy đo coverage với số lượt chạy tùy chọn (ví dụ: 10 lượt, mỗi lượt 50 lệnh)**:
  ```powershell
  make coverage runs=10 num=50
  ```
* **Chạy thêm lượt mới và cộng dồn vào kết quả cũ**:
  ```powershell
  make coverage_accumulate runs=5 num=50
  ```
* **Xuất báo cáo chi tiết dưới dạng Text và giao diện HTML**:
  ```powershell
  make coverage_report
  ```
  * Kết quả báo cáo text được lưu tại: `TB/sim/coverage_report.txt`
  * Báo cáo HTML trực quan được lưu tại thư mục: `TB/sim/coverage_html/index.html`

* **Mở giao diện đồ họa (GUI) của Questasim để xem trực quan tỷ lệ phủ**:
  ```powershell
  make coverage_view
  ```
  *(Hoặc bạn có thể gõ trực tiếp lệnh thủ công: `vsim -viewcov top.ucdb`)*

* **Xóa tất cả dữ liệu coverage tạm và các file database `.ucdb`**:
  ```powershell
  make coverage_clean
  ```
