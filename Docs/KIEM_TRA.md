# Kiểm tra Setup-PC - 11/12/2026

## Trạng thái hiện hành

- Entry duy nhất: `D:\Wd\Setup\Setup-PC.ps1`.
- Dữ liệu: `D:\Wd\Setup` (phẳng), không còn `D:\Wd\Setup\ADMIN`.
- Script: **5.229 dòng**, **139 hàm**, **0 lỗi cú pháp**, **0 hàm trùng tên**, UTF-8 BOM.
- SHA256 script: `CB23ACE3C7704B26777D88F200DB8D146F3AF05A4B195772A8072D13ADAE1E6E`.
- Catalog: **134 mục**, **110 bật**, **110 Current**, **24 tắt**.
- Nguồn cài: **113 mục online** (**88 WinGet**, **21 Microsoft Store**, **4 URL HTTPS ghim SHA256**).
- Bộ cài/portable dự phòng: **8 mục**, **11 file**, khoảng **481,3 MiB**; tất cả khớp SHA256.
- Không có mục nào vừa online vừa fallback.
- Giấy phép Revo: `D:\Wd\Setup\Licenses\Revo\revouninstallerpro5.lic`.
- Office 365 đã bị loại khỏi toolkit; GenOffice là bộ Office duy nhất trong catalog và được giữ association theo thiết kế.
- `Setup-SHA256.json`: **26 file** runtime, `EntryPoint` đúng `D:\Wd\Setup\Setup-PC.ps1`; loại trừ `Logs`, `Downloads`, `Backup`.

## Thay đổi trong lần này

- Xóa 3 entry và payload: AnythingLLM, Translumo, NVIDIA Notebook Driver 610.62.
- Chuyển Virtual Display Driver sang WinGet `VirtualDrivers.Virtual-Display-Driver`.
- Chuyển 4 app sang URL HTTPS phiên bản cố định, ghim SHA256: GenOffice 0.13.886, EternalMonitor 0.3.5, 3uTools 9.13.013, RPG Maker VX Ace RTP.
- Giữ dự phòng: ATK HUB, ASUS System Control Interface, Equalizer APO, FiiO USB DAC, HoYoPlay, IoTDriver, Peace, SensorOverlay.
- Xóa code legacy cập nhật GenOffice, EternalMonitor và 3uTools để `-LegacyApps` không cài trùng.
- Fast Startup chỉ còn `Keep`; bỏ nhánh `Enable` khỏi code và tài liệu.
- Settings thiếu hoặc hỏng dừng với exit code 2; không còn giá trị mặc định âm thầm.
- Plan kiểm tra thật file dự phòng, SHA256, mẫu phần cứng và cấu hình URL.
- `-Offline` từ chối nếu lựa chọn còn app online; thêm `-AllowPartialOffline`.
- Lỗi `winget source update` chỉ là cảnh báo, không đánh dấu toàn bộ app `NeedsSource`.
- Reboot chỉ được yêu cầu khi registry/dịch vụ thực sự đổi.
- Run key EVKey trỏ tới file không tồn tại bị xóa.
- Thêm `Tools\Build-Package.ps1` để kiểm hash, tạo manifest, tạo lại danh mục và xuất ZIP.

## Kết quả kiểm tra

| Bài kiểm tra | Kết quả |
| --- | --- |
| Phân tích cú pháp Windows PowerShell 5.1 | 0 lỗi; 5.229 dòng; 139 hàm; 0 trùng tên; UTF-8 BOM |
| `-Mode Plan` | Exit 0; Current **110 app**; mọi mục `Planned` |
| `-Mode Plan -Offline` | Exit 2; báo rõ **101 app online-only** và không chạy |
| `-Mode Plan -Offline -AllowPartialOffline` | Exit 0; app online ghi `SkippedOffline` |
| `-FastStartup Enable` | Bị `ValidateSet` chặn ngay |
| Thiếu `setup-settings.json` | Exit 2; báo đường dẫn, không dùng mặc định |
| Catalog online + fallback | **0** entry |
| Catalog fallback | **11/11 file** khớp SHA256; 8 app |
| URL package | 4 entry HTTPS + SHA256; tải thử 3uTools và RPG khớp hash |
| URL SourceForge | Tải trực tiếp trả 403, nên Equalizer APO và Peace giữ fallback |
| Manifest | **28/28 file** khớp hash; entry point đúng |
| ZIP đóng gói | **451,3 MiB**; **29 entry**; không có `Logs`, `Downloads`, `Backup` |
| Khôi phục từ ZIP | Giải nén lại `D:\Wd\Setup`: 29 file, 28/28 hash khớp, script parse OK |
| ZIP vs thư mục | 29/29 file, 0 khác hash, 0 file chỉ có ở một bên (trừ manifest tự thân) |
| JSON catalog/settings | Parse được; `edition` = `SETUP` |

## Chưa kiểm thử

- Chưa chạy Apply đầy đủ trên Windows sạch.
- Chưa cài thử từng gói URL trên máy ảo; mới xác minh URL, SHA256, chữ ký và cấu trúc file.
- Chưa xác minh silent install của 3uTools và RPG VX Ace RTP trên Windows sạch; nếu installer mở giao diện, hoàn tất thủ công rồi chạy lại Plan để xác minh.
- Chưa kiểm tra driver NVIDIA sau khi bỏ payload 933,1 MiB; driver do NVIDIA App hoặc Windows Update cài.

## Lịch sử

- Bản trước: 5.206 dòng, SHA256 `D61B962726031A545406DC493559635CA87583A2058D6AB26624D228EB1DB644`.
- Catalog trước: 137 mục, 126 bật, 118 Current, 16 fallback, 108 online.
- Fallback trước: 21 file khai báo, 19 file tồn tại, khoảng 2.007,8 MiB.
- Backup rollback trước hòa tan: `D:\Wd\Setup\Backup\pre-dissolve_20261207_144712\`.
- Backup online-only: `D:\Wd\Setup\Backup\online-only_20261209_110143\`.
- 11/12/2026: xóa toàn bộ `D:\Wd\Setup` cũ (838 file, gồm Logs/Downloads/Backup), giải nén lại từ `D:\Wd\Setup-PC.zip` (27 file).
- 11/12/2026: thêm `Setup-PC.cmd` (tự xin admin) và `Docs\PIPELINE.md`; đóng gói lại thành 28 file / 29 entry ZIP.

## Ghi chú

- `-Mode Plan` có ghi log và báo cáo HTML dưới `D:\Wd\Setup\Logs`; đây là đầu ra dự kiến, không phải thay đổi hệ thống.
- Khi chạy Apply thật, xem `report.html` của từng nhóm trước khi chạy lần tiếp theo.
- File trong archive cũ không còn là entry chính thức; chỉ dùng để đối chiếu/rollback.
