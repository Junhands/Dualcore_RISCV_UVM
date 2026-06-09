# Báo cáo Tổng kết Quá trình Debug & Tối ưu hóa RISC-V Dual-core Pipeline

## 1. Mục tiêu nhiệm vụ
Giải quyết các lỗi sai lệch kết quả (Mismatch) giữa phần cứng (DUT) và mô hình tham chiếu (Reference Model) trong môi trường kiểm thử UVM, đảm bảo pipeline xử lý đúng các lệnh tập lệnh RISC-V (RV64IM) và quản lý tốt các xung đột dữ liệu (Data Hazards).

---

## 2. Các vấn đề kỹ thuật và Giải pháp đã thực hiện

### A. Sửa lỗi logic chức năng trong ALU (Arithmetic Logic Unit)
*   **Vấn đề:** Lệnh `SLTU` (Set Less Than Unsigned) trả về kết quả sai khi hai toán hạng bằng nhau (ví dụ: `0 < 0` trả về `1` thay vì `0`).
*   **Nguyên nhân:** Logic thủ công sử dụng bit mượn (`uc[64]`) bị sai trong trường hợp cân bằng.
*   **Giải pháp:** Thay thế logic xử lý bit thủ công bằng các toán tử so sánh chuẩn của SystemVerilog (`$signed`, `<`).
*   **Kết quả:** Sửa triệt để lỗi so sánh cho các lệnh `SLT`, `SLTU`, `SLTI`, `SLTIU`.

### B. Giải quyết xung đột Pipeline (Data Hazard Mitigation)
*   **Vấn đề:** Xảy ra lỗi **Load-Use Hazard** và **WAR (Write After Read) Hazard**. Dữ liệu từ bộ nhớ chưa kịp nạp vào thanh ghi hoặc lệnh Store chưa kịp đọc thanh ghi thì đã bị lệnh ALU phía sau ghi đè.
*   **Nguyên nhân:** Module `pre_decoder` không nhận diện đúng các lệnh "dài" (Long commands), khiến Reservation Station không thực hiện Stall (dừng) pipeline đúng lúc.
*   **Giải pháp:** 
    *   Cập nhật bảng mã lệnh trong `pre_decoder.sv` để nhận diện đúng lệnh `OP` (R-type) và `AUIPC`.
    *   Đánh dấu lệnh `LOAD` (0x03) và `STORE` (0x23) là `long_cmd` để ép pipeline phải chờ kết quả từ bộ nhớ.
*   **Kết quả:** Loại bỏ hiện tượng "lỗi nhấp nháy" (lúc PASS lúc FAIL) và ngăn chặn việc ghi đè sai địa chỉ bộ nhớ.

### C. Đồng bộ hóa Môi trường Kiểm thử (UVM Testbench)
*   **Vấn đề:** Scoreboard báo lỗi `SLTIU` dù kết quả tính toán có vẻ đúng.
*   **Nguyên nhân:** Mismatch trong việc mở rộng dấu (Sign-extension) cho Immediate giữa phần cứng (64-bit) và Reference Model (32-bit).
*   **Giải pháp:** Đồng bộ hóa logic `imm_decode` trong `reference_model.sv` để thực hiện mở rộng dấu 64-bit đúng chuẩn RISC-V.

---

## 3. Công cụ và Phương pháp đã sử dụng
1.  **Instruction Bisection (Bisect Tool):** Sử dụng script `bisect_instr.py` để cô lập chính xác lệnh gây lỗi đầu tiên trong chuỗi 51 lệnh, giúp phát hiện ra các lỗi Hazard ẩn.
2.  **UVM Scoreboard & Monitor:** Phân tích log từ Monitor để theo dõi quá trình Writeback vào Register File.
3.  **AXI4 Protocol Debugging:** Theo dõi các Warning vi phạm giao thức AXI4 (như ARVALID dropped prematurely) để đánh giá độ ổn định của hệ thống Bus.

---

## 4. Kết quả đạt được
*   Vượt qua bài test với tập lệnh ngẫu nhiên phức tạp (`make gen`).
*   Pipeline hoạt động ổn định, không còn bị xung đột dữ liệu giữa các lệnh tính toán và lệnh truy cập bộ nhớ.
*   Hệ thống kiểm thử (Scoreboard) khớp 100% với Hardware cho các tập lệnh cơ bản của RV64IM.
