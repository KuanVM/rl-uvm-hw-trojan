# Tracklist tổng thể: RL-UVM Hardware Trojan

> **Mục đích:** theo dõi toàn bộ dự án từ đầu tới khi được coi là hoàn thành (scope §17), gồm cả việc đã xong.
> **Cập nhật lần cuối:** 2026-12-03 (tối), `main` @ `e567f06`; PR #10, #11, #12 đang chờ merge.
> **Quan hệ với tài liệu khác:** lab notebook §1 là tracklist chi tiết theo tuần; file này là bản tổng thể. Mỗi hạng mục ghi rõ nó giải quyết vấn đề gì, dẫn chiếu tới đúng mục trong `docs/`.

## Cách đọc

**Trạng thái:** ✅ xong · 🔄 đang làm · ⬜ chưa bắt đầu · ⛔ bị chặn (ghi rõ chặn bởi gì) · ⚠️ quá hạn

**Người phụ trách:**

| Tên | Vai trò |
|---|---|
| **Quân** | Admin repo; Blue: spec, testbench viết tay, checker, tài liệu |
| **Đức** | Blue: knob, agent RL, reward, script RL |
| **Red** | Người thứ ba (DEC-017), **chưa có người**: Trojan, oracle, screening, chạy campaign test-split |
| **Thầy** | TS. Nguyễn Hoàng Dũng: duyệt quyết định, ký G0, kiểm toán oracle |
| **Nhóm** | Quân + Đức (+ Red khi có) |

"(đề xuất)" sau tên nghĩa là việc đã đề xuất cho người đó nhưng họ chưa xác nhận nhận việc.

**Ký hiệu dẫn chiếu:** `01` = scope & threat model, `02` = literature review, `03` = experiment protocol, `04` = lab notebook, `FIFO plan` = `uvm/doc/FIFO_VERIFICATION_PLAN.md`.

---

## Tổng quan tiến độ

| Giai đoạn | Số hạng mục | ✅ Xong | 🔄 Đang làm | ⬜ Chưa bắt đầu | ⛔ Bị chặn | trong đó ⚠️ quá hạn |
|---|---:|---:|---:|---:|---:|---:|
| Giai đoạn 0. Định hướng nghiên cứu và tài liệu nền (09/2026) | 5 | 4 | 0 | 1 | 0 | 0 |
| Giai đoạn 1. Hạ tầng FIFO: RTL, testbench, vòng lặp RL (10–12/2026) | 12 | 12 | 0 | 0 | 0 | 0 |
| Giai đoạn 2. Phương pháp đánh giá và các quyết định (11–12/2026) | 13 | 9 | 1 | 2 | 1 | 0 |
| Giai đoạn 3. Hoàn thiện FIFO tới G0 | 21 | 9 | 4 | 8 | 0 | 0 |
| Giai đoạn 4. Mở rộng lên 3 DUT (chương 2) | 8 | 0 | 0 | 6 | 2 | 0 |
| Giai đoạn 5. Bộ Trojan (việc của Red, sau G0) | 6 | 0 | 1 | 0 | 5 | 0 |
| Giai đoạn 6. Pilot G2 và sẵn sàng G3 | 4 | 0 | 0 | 0 | 4 | 0 |
| Giai đoạn 7. Campaign chính | 6 | 0 | 0 | 0 | 6 | 0 |
| Giai đoạn 8. Phân tích, kiểm toán, công bố | 8 | 0 | 1 | 0 | 7 | 0 |
| **Tổng** | **83** | **34** | **7** | **17** | **25** | **0** |

**Đang ở đâu:** xong giai đoạn 1; giai đoạn 2 gần xong (còn gửi thư cho thầy, chờ thầy duyệt, Đức nhận việc, học phần 5–7). Phần của Quân ở giai đoạn 3 đã xong, chỉ còn các việc chung với Đức và bản nháp G0 chờ quyết định. G0 chưa đóng băng được vì còn chờ Đức (knob, reward), thầy (ngưỡng, N/B) và Red (chia dev/test). Hạng mục "chỉ khi cần" (4.9) không tính.

---

## Giai đoạn 0. Định hướng nghiên cứu và tài liệu nền (09/2026)

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 0.1 | Scope & threat model v0.1, literature review v0.1 (6 bài), FIFO plan v1.0 | Quân | ✅ | 2026-09-17 | Xác định đề tài: RL trong UVM để kích hoạt và phát hiện Trojan có trigger hiếm (`01` §1.1) | Change log của `01`, `02` |
| 0.2 | Thầy phản biện tài liệu v0.1 | Thầy | ✅ | 2026-09-23 | Chỉ ra: FIFO chỉ là MVP, AES không phù hợp, rò rỉ oracle qua rare-bin, TTD ≈ TTA, quá ít tài liệu tham khảo (`04` §J; `01` §0) | `04` §J |
| 0.3 | Viết lại tài liệu v0.2: benchmark 2 tầng, knob chung cho mọi DUT, độ hiếm thực nghiệm, pre-registration, payload P0–P4, khoảng 40 tài liệu | Quân | ✅ | 2026-09-25 | Trả lời từng điểm phản biện (`01` §0, §3, §5, §6.5, §9; `02` §4, §6) | commit `89ae1f3` |
| 0.4 | Ghi quyết định DEC-001…DEC-013 | Quân | ✅ | 2026-09-25 | Lưu lý do của các lựa chọn phương pháp (`04` §C1) | `04` §C1 |
| 0.5 | Thầy xác nhận DEC-003…DEC-013 | Thầy | ⬜ | Chưa có hạn | Các quyết định nền (benchmark, knob, độ hiếm, baseline) chưa chính thức (`04` §C1, §1.2) | |

## Giai đoạn 1. Hạ tầng FIFO: RTL, testbench, vòng lặp RL (10–12/2026)

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 1.1 | RTL FIFO sạch (`sync_fifo_clean.sv`) | Quân | ✅ | 2026-09 | DUT khởi động và host cho Trojan Tier-B (`01` §3.5, §4.1) | `rtl/sync_fifo_clean.sv` |
| 1.2 | Sửa `fifo_if.sv` (ISSUE-001, ISSUE-002) | Đức | ✅ | 2026-10-24 | Lỗi biên dịch; monitor không thấy reset (`04` §D1 ISSUE-001/002) | PR #1 |
| 1.3 | Hạ tầng vòng lặp RL: knob, knob sequence, bandit, RL observer, CSV logger, loop test | Đức | ✅ | 2026-10-24 (PR #1) | Knob chung thay cho profile A0–A6 riêng của FIFO (`01` §9.1; `04` DEC-006) | PR #1 |
| 1.4 | Kiểm tra vòng lặp trên mục tiêu giả RB-01 | Đức | ✅ | 2026-10-24 | Vòng lặp chạy đúng; phát hiện reward nhị phân quá thưa (`04` §A 2026-10-24). Không phải kết quả nghiên cứu (`03` §13.5) | `04` §A |
| 1.5 | Testbench UVM viết tay: `tb_top`, scoreboard, coverage, SVA A01–A10, 4 test; 20/20 PASS, functional coverage 100 % | Quân | ✅ | 2026-11-05 (chạy); 2026-11-16 (PR #2) | Kiểm chứng DUT sạch (`04` EXP-001); là baseline B-H và bằng chứng "coverage đủ vẫn không kích hoạt Trojan" (`03` §7.1, §21 claim N) | FIFO plan §9; PR #2 |
| 1.6 | Bug injection: 5 bug × 4 test × 5 seed, 5/5 bị bắt | Quân | ✅ | 2026-11-05 | Chứng minh checker phát hiện được lỗi trước khi dùng cho Trojan (`04` EXP-001b; `01` §7 validity) | `uvm/doc/results/bug_report.txt` |
| 1.7 | Chuyển vòng lặp RL sang testbench mới | Quân | ✅ | 2026-11-16 (PR #2) | Hai luồng cùng chạy; kết quả RL giữ nguyên (`04` §A 2026-11-16) | PR #2 |
| 1.8 | Scoreboard v1.2: mô hình tự đếm chiếm chỗ; kiểm tra dữ liệu, cờ, giữ `data_out` | Quân (logic gốc của Đức, PR #1) | ✅ | 2026-11-25 (PR #3) | Detector cờ DET-SB-02 cần cho payload P3; không tin cờ của DUT (`01` §5.2, §7; `04` ISSUE-009, ISSUE-010) | PR #3 |
| 1.9 | Một top `tb_top` có SVA cho cả hai luồng | Đức | ✅ | 2026-11-27 (PR #4) | Mọi phương pháp dùng cùng bộ checker; luồng RL trước đó không có SVA (`01` §16.1 P-1; `03` §13.5; `04` ISSUE-014, ISSUE-008) | PR #4 |
| 1.10 | Bảo vệ `docs/`: CODEOWNERS + branch protection trên `main` | Quân | ✅ | 2026-11-27 (PR #6) | Chỉ admin sửa tài liệu nghiên cứu; giữ toàn vẹn các artifact pre-registration (`01` §6.5) | PR #6 |
| 1.11 | Một nguồn cấu hình RL (`config/rl.cfg`); cột provenance; `runs.csv` đo chi phí | Đức | ✅ | 2026-12-03 (PR #7) | Truy vết từng lần chạy, phát hiện trộn simulator/commit; số đo chi phí (`01` §16.1 P-4, §16.4 E-4; `03` §11, §17; `04` ISSUE-013) | PR #7 |
| 1.12 | Bỏ track file build (RL-00) | Quân | ✅ | 2026-12-03 (PR #8) | File build lọt vào PR và làm bẩn `git status` (`04` §1.1) | PR #8 |

## Giai đoạn 2. Phương pháp đánh giá và các quyết định (11–12/2026)

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 2.1 | Tài liệu v0.3: SESOI, amplification factor, 7 loại kết quả, điều kiện vô hiệu, bản đồ claim–bằng chứng, phương án phương pháp | Quân | ✅ | 2026-11-27 (PR #5) | Định lượng kết quả và quy định khi nào kết quả tốt, yếu hay vô nghĩa (`03` §2, §12.1, §13, §21, §22; `01` §16) | PR #5 |
| 2.2 | Bốn quyết định: RL chọn stimulus; B-H là baseline tham chiếu; viết tay cho cả 3 DUT; người thứ ba làm Red | Quân (nhóm) | ✅ | 2026-11-26 | So sánh viết tay vs RL có nghĩa; tách vai Blue/Red (`04` DEC-014…017; `01` §1.2, §6.5, §10) | `04` §C1 |
| 2.3 | Chọn 3 DUT: FIFO + RS232 UART + wb_conmax; BasicRSA dự phòng | Quân | ✅ | 2026-11-26 | Yêu cầu ≥ 3 DUT, đa dạng interface (`01` §3.6, §14; RQ4; `04` DEC-018) | `01` §3.6 |
| 2.4 | Tiêu chí hoàn thành dự án | Quân | ✅ | 2026-11-26 | Định nghĩa "xong" và luật dừng/dự phòng (`01` §17) | `01` §17 |
| 2.5 | Báo Đức đọc tài liệu mới và nhận việc | Quân | ✅ | 2026-11-26 | Đức biết các quyết định và việc đề xuất (`04` §1.3) | Comment PR #5 |
| 2.6 | Đức xác nhận nhận việc nào trong danh sách đề xuất | Đức | ⬜ | Chưa trả lời | Phân công rõ ràng (`04` §1.3) | |
| 2.7 | Gửi thầy: DEC-014…018, ngưỡng đánh giá, tiêu chí hoàn thành; hỏi hội nghị/tạp chí, hạn nộp, hạn tìm Red | Quân | 🔄 (đã có bản nháp thư, chưa gửi) | 2026-11-28 | Thầy phải duyệt trước G0 (`03` §2, §13; `01` §15, §17) | `notes/thu_gui_thay_2026-12.md` |
| 2.8 | Thầy xác nhận DEC-014…018, ngưỡng đánh giá, hội nghị/tạp chí và các hạn | Thầy | ⛔ chờ 2.7 | | Các ngưỡng và hạn trong `01` §17 còn `[TBD]` | |
| 2.9 | Học: `00_doc_truoc_tien.md` phần 1–4 và Tự kiểm tra 1–10 | Quân | ✅ | 2026-11-25 | Đủ kiến thức để ra quyết định (notes) | notes |
| 2.10 | Học: phần 5–7, `rl_study_guide.md` Module 1–4, Sutton & Barto chương 2, `03` §12.1, §13, §21–22 | Quân | ⬜ (chưa ghi nhận) | 2026-11-28 | Hiểu cách đánh giá để viết bài (`03` §13, §21) | |
| 2.11 | Đọc Dai et al., HOST 2025 và hàng đợi tài liệu | Quân | ✅ (trừ bản đầy đủ HOST 2025 và RL-TPG: cần thư viện) | 2026-12-03 | Rủi ro trùng đóng góp lớn nhất (`02` §6.2, §10.2) | PR #10; `02` §10.2, §12 |
| 2.12 | Xác minh tài liệu tham khảo thuật toán RL (`02` §4.8) | Quân | ✅ | 2026-12-03 | Được thêm từ trí nhớ, chưa đọc nguồn (`02` §4.8) | PR #10; `02` §4.8 |
| 2.13 | Cập nhật docs theo PR #4 và #7: FIFO plan §3.3 (`fifo_top`), đóng ISSUE-008/014, P-1/P-4; `03` §11 (`wall_time_s` theo lần chạy, `policy_params`); lệnh mẫu `RL_*` | Quân | ✅ | 2026-12-03 | Tài liệu khớp code (`03` §11; `04` §D1) | PR #11 (FIFO plan), PR #12 (`03` §11) |

## Giai đoạn 3. Hoàn thiện FIFO tới G0

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 3.1 | Tách SVA thành nhóm interface (BB) và nhóm nội bộ (GB) | Quân | ✅ | 2026-12-03 | Setting black-box chỉ được dùng detector trên interface (`01` §6.1, §7, §16.1 P-2; `03` §13.4; `04` ISSUE-011, O9) | PR #11; FIFO plan v1.3 §5 |
| 3.2 | Dùng `$sampled()` trong thông báo SVA | Quân | ✅ | 2026-12-03 | Thông báo lỗi in sai giá trị (review PR #4) | PR #11 |
| 3.3 | Test viết tay T07 `read_when_empty` | Quân | ✅ (bug bắt được 5/5 seed) | 2026-12-03 | `BUG_READ_WHEN_EMPTY` chỉ bị bắt 3/5 seed (FIFO plan §9.3, O3) | PR #11; FIFO plan §9.3 |
| 3.4 | Cột `det_sva` trong CSV, đếm theo sự kiện, tách `det_sva_bb` / `det_sva_gb` | Đức (đề xuất) + Quân | ✅ (chờ Đức xem phần CSV) | 2026-12-03 | Thành phần D của reward; A02 báo 2.150 lần so với 27 của scoreboard sẽ thổi phồng chỉ số (`01` §9.3, §16.2 R-3; `04` ISSUE-011; FIFO plan O2) | PR #11 |
| 3.5 | Xoá `fifo_sva.sv` | Quân | ✅ | 2026-12-03 | File chết sau PR #4 (`04` ISSUE-008) | PR #11 |
| 3.6 | Phần tử còn lại cuối test làm test FAIL | Quân | ✅ (đóng theo thiết kế: check 1.2 bắt lệch chiếm chỗ mỗi chu kỳ) | 2026-12-03 | Scoreboard không được bỏ sót mất dữ liệu (FIFO plan §9.4 O1) | FIFO plan §3.7, §9.4 |
| 3.7 | Coverage chiếm chỗ và chuyển trạng thái (O4); waiver `default:` (O5); DEPTH thứ hai (O6); test reset giữa chừng (O7) | Quân | ✅ | 2026-12-03 | Mô hình coverage đầy đủ (`01` §8; FIFO plan §9.4) | PR #11; FIFO plan §9.4 |
| 3.8 | FIFO plan v1.3: gộp §0, §3.7, §3.8, §4.5 (rare-bin register) từ plan cũ | Quân | ✅ | 2026-12-03 | Rare-bin register là artifact G0 số 2 và đang không có trên `main` (`03` §4; `01` §8; `04` ISSUE-012) | PR #11; FIFO plan v1.3 §0, §3.6, §3.7, §4.5 |
| 3.9 | Design note cô lập oracle (P-3) | Quân | ✅ (design note; cài đặt cùng Red) | 2026-12-03 | Chứng minh được tính non-oracular (`01` §6.4, §16.1 P-3; `03` §15) | PR #12; G0 draft §3 |
| 3.10 | Chạy lại ma trận RB-01 trên Linux 2021.2, thống kê theo seed; loại lần chạy không `ok` | Đức (đề xuất) | ⬜ | 2026-12-04 | Kết quả 24/10 không còn so sánh được (`04` ISSUE-013; `03` §13.5) | |
| 3.11 | Chọn flow chạy campaign (`run_rl.do` có vopt, hoặc thêm cột `flow`) | Quân + Đức | 🔄 (đề xuất: `run_rl.do`; chờ Đức) | Trước G0 | Chi phí nạp khác nhau giữa hai flow sẽ trộn số đo E-4 (`03` §17; review PR #7) | PR #12; G0 draft §4 |
| 3.12 | Thông báo UVM dùng ASCII/tiếng Anh | Đức | ⬜ | | Thông báo tiếng Việt vỡ font trong log Questa (review PR #7) | |
| 3.13 | Reward v0.2: novelty, rare-bin, detector, chuẩn hoá | Đức (đề xuất) | ⬜ | Sau 3.4, 3.8 | Reward nhị phân quá thưa (`04` §A 2026-10-24; `01` §9.3, §16.2 R-1…R-4) | |
| 3.14 | Chọn policy trên mục tiêu giả: UCB1, ε-greedy, Thompson, discounted UCB; cùng ngân sách tuning | Đức (đề xuất) | ⬜ | Sau 3.13 | UCB1 c = 1 gần như xoay vòng (`04` §A 2026-10-24; `01` §16.3 A-1, A-2, §16.1 P-5) | |
| 3.15 | Tách RNG của agent và stimulus | Đức (đề xuất) | ⬜ | | Tăng power cho so sánh ghép cặp (`01` §16.4 E-1) | |
| 3.16 | Điền compute worksheet (tốc độ, chi phí mỗi test, tổng CPU-giờ) | Đức + Quân | 🔄 (FIFO đã đo; RS232, wb_conmax đo sau) | Trước G0 | Chốt N, B và số seed dựa trên chi phí thật (`03` §17; `01` §16.4 E-4) | PR #12; `03` §17 |
| 3.17 | Design note M1/M2 và action space | Đức (đề xuất) | ⬜ | Bản nháp G0 | Protocol đặt M1 là contextual bandit nhưng code là bandit không ngữ cảnh (`03` §8; `01` §16.3 A-3…A-5) | |
| 3.18 | Baseline B2 (tối ưu hộp đen trên knob) và B3 (fuzzer chuỗi giao dịch) | **Chưa có người** | ⬜ | Trước G2 | Không có thì không chứng minh được claim S2 "RL là công cụ đúng" (`01` §10, §17.4; `03` §8, §21) | |
| 3.19 | Chọn gói phương pháp Q2/Q1 | Quân + Đức | 🔄 (đề xuất gói Q2; chờ Đức, thầy) | Bản nháp G0 | `01` §16.6 | PR #12; G0 draft §5 |
| 3.20 | Tìm và hướng dẫn người làm Red | Quân | ⬜ | 2026-12-04 | Không có Red thì không được chọn hay sinh Trojan (`01` §6.5, §17.5; `04` DEC-017) | |
| 3.21 | G0 cho FIFO: đóng băng spec, coverage, rare-bin, detector, bộ test viết tay, knob, π₀, N, B, reward, kế hoạch phân tích; tag, hash, thầy ký | Quân + Đức + Thầy | 🔄 (bản nháp: mục 1, 2, 3, 9 sẵn sàng; 4–7 chờ quyết định; 8 chờ Red) | Bản nháp từ 2026-12-05 | Chống rò rỉ oracle; điều kiện trước mọi việc liên quan Trojan (`01` §6.5, §13 G0; `03` §4; `04` §H) | PR #12; `docs/prereg/fifo_g0_draft.md` |

## Giai đoạn 4. Mở rộng lên 3 DUT (chương 2)

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 4.1 | wb_conmax: lấy bản sạch từ nguồn gốc công khai (không lấy gói Trust-Hub); Red kiểm tra khớp host Trust-Hub sau | Quân, sau đó Red | ⬜ | 2026-12-03 | Blue không được nhìn thấy Trojan (`01` §6.5, §3.6) | |
| 4.2 | wb_conmax: spec decisions và verification plan | Quân | ⬜ | ~1 tuần sau 4.1 | Bộ test viết tay cho mỗi DUT (`04` DEC-016; `01` §10) | |
| 4.3 | wb_conmax: testbench UVM, bộ test viết tay, regression, bug injection | Quân | ⬜ | ~2–3 tuần sau 4.2 | Như 1.5, 1.6 cho DUT thứ hai (`03` §4 mục 9) | |
| 4.4 | RS232: Red tách host sạch, sửa lỗi host giống nhau ở bản sạch và bản Trojan, công bố bản vá | Red | ⛔ chờ Red | | Host UART gốc không gửi được dữ liệu (`01` §3.2, §3.3 S2; `04` ISSUE-005) | |
| 4.5 | RS232: plan, testbench, bộ test viết tay, regression, bug injection | Quân | ⛔ chờ 4.4 | | Như 4.2, 4.3 cho DUT thứ ba | |
| 4.6 | Ghi effort (giờ, LOC) cho bộ test viết tay và annotation knob của mỗi DUT | Quân, Đức | ⬜ | Bắt đầu từ 4.2 | Bằng chứng claim P (thực tiễn) và RQ4 (`03` §21; `01` §1.2) | |
| 4.7 | Annotation knob và nối vòng lặp RL cho wb_conmax (`k_addr`) và RS232 | Đức (đề xuất) | ⬜ | Sau 4.3 / 4.5 | Một agent, một bộ knob cho ≥ 3 DUT (`01` §1.2 RQ4, §9.1) | |
| 4.8 | G0 cho wb_conmax và RS232 | Nhóm + Thầy | ⬜ | | Như 3.21 (`03` §4) | |
| 4.9 | Dùng BasicRSA nếu một DUT trượt screening | Quân | — (chỉ khi cần) | | Luật dự phòng (`01` §3.6, §17.5) | |

## Giai đoạn 5. Bộ Trojan (việc của Red, sau G0)

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 5.1 | Screening Tier-A S1–S7, công bố bảng kết quả | Red | ⛔ chờ Red, G0 | | Đa số Trojan Trust-Hub không hiệu quả (Krieg 2023) (`01` §3.1–3.3; `03` §5.1; `04` DEC-005) | |
| 5.2 | Bộ sinh Trojan Tier-B và acceptance test | Red | ⛔ | | Cần Trojan có độ hiếm điều khiển được (`01` §3.4; `03` §5.2) | |
| 5.3 | Chia dev/test và niêm phong seed | Red | ⛔ | | Chống rò rỉ qua tuning (`01` §9.4; `03` §5.3; `04` DEC-012) | |
| 5.4 | Kiểm chứng detector: bắn trên Trojan, im lặng trên DUT sạch | Red + Blue | ⛔ | | Detector hợp lệ (`01` §7; `04` §E) | |
| 5.5 | Hiệu chuẩn độ hiếm cho từng Trojan | Red | ⛔ | | Độ hiếm thực nghiệm p (`01` §5.3; `03` §6) | |
| 5.6 | Ghi knowledge-exposure log | Quân, Đức | 🔄 | Liên tục | Blue phải khai mọi chi tiết Trojan đã đọc (`01` §6.5; `04` §I) | `04` §I (thêm mục 2026-12-03) |

## Giai đoạn 6. Pilot G2 và sẵn sàng G3

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 6.1 | Pilot G2: FIFO + Trojan sinh ra ở p ≈ 10⁻², 10⁻³; B0, B1, bandit; 10 seed | Nhóm + Red | ⛔ chờ giai đoạn 5 | | Phát hiện sớm nếu RL không có tín hiệu (`01` §13 G2; `03` §16) | |
| 6.2 | Ghi quyết định Go / chuyển hướng | Nhóm + Thầy | ⛔ | | Nhánh kết quả âm tính đã đăng ký trước (`01` §1.2, §17.5) | |
| 6.3 | Tính power bằng mô phỏng trên dữ liệu pilot; chốt số seed và số Trojan | Nhóm | ⛔ | | Đủ power để kết luận (`03` §13.2; `01` §16.4 E-2) | |
| 6.4 | G3: đóng băng action set, đủ baseline, qua kiểm toán oracle, đủ compute | Nhóm | ⛔ | | Sẵn sàng chạy campaign chính (`01` §13 G3) | |

## Giai đoạn 7. Campaign chính

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 7.1 | B-H (ngân sách gốc và ngân sách ngang bằng) trên cả 3 DUT | Nhóm + Red | ⛔ | | Claim N: kiểm chứng thông thường bỏ sót Trojan hiếm (`03` §7.1, §21) | |
| 7.2 | Campaign chính trên test split (chạy một lần) | Red chạy | ⛔ | | Claim S1, S2, G (`03` §10, §21) | |
| 7.3 | Campaign false-positive trên DUT sạch | Red | ⛔ | | Claim R: detection không phải báo nhầm (`03` §12.1, §21) | |
| 7.4 | Ablation | Nhóm | ⛔ | | Claim M: tín hiệu nào tạo ra lợi thế (`03` §14, §21) | |
| 7.5 | Hạng Q1: B4, B5, reward GB (R-5) | Chưa phân công | ⛔ chỉ khi chọn Q1 ở G4 | | Yêu cầu hạng Q1 (`01` §14, §16.2 R-5) | |
| 7.6 | G4: quyết định hạng Q2/Q1 | Nhóm + Thầy | ⛔ | | `01` §13 G4 | |

## Giai đoạn 8. Phân tích, kiểm toán, công bố

| ID | Hạng mục | Phụ trách | Trạng thái | Ngày xong / hạn | Giải quyết vấn đề gì (căn cứ trong docs) | Bằng chứng |
|---|---|---|---|---|---|---|
| 8.1 | Ước lượng, CI 95 % và loại kết quả cho từng claim N, S1, S2, M, G, D, P, R | Quân + Đức | ⛔ | | `03` §13.3, §21 | |
| 8.2 | Xác định kịch bản kết quả và cách viết claim | Nhóm + Thầy | ⛔ | | `03` §22; `01` §17.3 | |
| 8.3 | Kiểm toán rò rỉ oracle, Red và thầy ký | Red + Thầy | ⛔ | | `03` §15; `01` §17.2 E | |
| 8.4 | Rà knowledge-exposure log; hash pre-registration khớp | Nhóm | ⛔ | | `01` §6.5; `03` §15 | |
| 8.5 | Ghi đủ mọi deviation | Nhóm | 🔄 liên tục | | `03` §20 | |
| 8.6 | Gói tái lập: tag release, dữ liệu theo seed, README, chạy lại từ bản clone mới | Quân + Đức | ⛔ | | `01` §17.2 F | |
| 8.7 | Viết và nộp bài (hội nghị/tạp chí và hạn: chờ thầy) | Nhóm | ⛔ | `[TBD]` | `01` §17.2 G | |
| 8.8 | Đóng lab notebook; thầy ký xác nhận | Quân + Thầy | ⛔ | | `01` §17.2 G | |

---

## Khi nào dự án hoàn thành

Dự án hoàn thành khi **mọi mục dưới đây đều ✅** (`01` §17.2). Kết quả âm tính vẫn tính là hoàn thành nếu đi đúng nhánh characterization đã đăng ký (`01` §17.1, §17.3).

| Nhóm tiêu chí (`01` §17.2) | Hạng mục trong file này |
|---|---|
| A. DUT và benchmark | 3.21, 4.3, 4.5, 4.8, 5.1–5.5 |
| B. Phương pháp | 3.13–3.18, 7.4 (và 7.5 nếu nhắm Q1) |
| C. Campaign | 7.1–7.3 |
| D. Phân tích | 8.1, 8.2, 8.5 |
| E. Kiểm toán | 8.3, 8.4 |
| F. Gói tái lập | 8.6 |
| G. Bài báo và ký xác nhận | 8.7, 8.8 |

## Cách cập nhật

- Sửa file này qua pull request (`docs/` do Quân duyệt).
- Khi một việc xong: đổi trạng thái thành ✅, ghi ngày và bằng chứng (PR, commit hoặc mục trong `docs/`).
- Việc mới: thêm dòng vào đúng giai đoạn, ID tiếp theo trong giai đoạn đó, và ghi rõ nó giải quyết vấn đề gì trong `docs/`.
