# Chi tiết Cấu trúc UVM Testbench - RISC-V Dual-core Verification

## 1. Cấu trúc Phân tầng (Hierarchy)
Môi trường kiểm thử được tổ chức theo cấu trúc phân tầng chuẩn UVM:
- **uvm_test_top**: Chứa kịch bản kiểm thử (Test Case).
- **uvm_test_top.env**: Chứa các Agent và Scoreboard.
- **Agents**: Quản lý giao tiếp với các Interface của CPU.

## 2. Các Agents và Interface
Hệ thống sử dụng cơ chế quan sát đa điểm để đảm bảo tính đúng đắn của dữ liệu:
- **imem_agt**: Giám sát luồng lệnh nạp vào CPU (Instruction Fetch).
- **axi4_agt (Passive)**: Giám sát các giao dịch đọc/ghi dữ liệu trên Bus AXI4. Sử dụng Monitor để bắt các gói tin (Sequences) mà không can thiệp vào luồng chạy tự nhiên của CPU.
- **dut_probe_if**: Đây là Interface đặc biệt, sử dụng lệnh `bind` của SystemVerilog để kết nối trực tiếp vào các thanh ghi nội bộ của DUT. Cách tiếp cận này cho phép Scoreboard kiểm tra trạng thái Register File sau mỗi lệnh mà không cần thêm các cổng debug vật lý vào CPU.

## 3. Cơ chế Kiểm tra và So sánh (Checking Mechanism)
- **Reference Model (`reference_model.sv`)**: Một lớp SystemVerilog mô phỏng hoạt động của CPU RISC-V. Nó duy trì một "Golden Register File" và "Golden Memory".
- **Scoreboard (`sb.sv`)**: 
    - Thu thập dữ liệu từ các Monitors.
    - Dự đoán kết quả bằng Reference Model.
    - So sánh kết quả dự đoán với dữ liệu thực tế từ DUT.
    - Báo cáo lỗi (Mismatch) kèm theo mã lệnh và giá trị sai lệch.

## 4. Quy trình Biên dịch và Tự động hóa (Makefile)
Makefile được xây dựng để hỗ trợ nhiều công cụ (QuestaSim, Xrun) và tự động hóa các bước:
- **Targets chính**:
    - `make gen`: Sinh tập lệnh ngẫu nhiên bằng Python script.
    - `make compile`: Biên dịch theo thứ tự phụ thuộc (Dependency-aware compilation).
    - `make all`: Quy trình khép kín từ Sinh lệnh -> Biên dịch -> Chạy mô phỏng.
- **Bisection Debugging**: Tích hợp công cụ bisection (`bisect_instr.py`) để tự động tìm kiếm lệnh gây lỗi trong một chuỗi lệnh dài bằng phương pháp chia đôi.

## 5. Phương pháp Capture Dữ liệu
- **Event-driven monitoring**: Monitor bắt dữ liệu dựa trên các sự kiện handshake (VALID/READY) của giao thức AXI4.
- **Register Commit Probing**: Dữ liệu thanh ghi được bắt tại thời điểm lệnh "Commit" ở stage cuối của pipeline, đảm bảo tính chính xác của dữ liệu sau khi đã giải quyết xong các xung đột (Hazards).
