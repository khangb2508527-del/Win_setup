# Tinh chỉnh Windows trong Setup-PC

Cập nhật **11/12/2026**. Tài liệu mô tả các nhóm việc `Setup-PC.ps1` thực hiện khi chạy `Apply`.

## Thứ tự chạy

1. Kiểm tra quyền và tài khoản Windows.
2. Sao lưu cấu hình người dùng, tạo điểm khôi phục (trừ khi có `-NoRestorePoint`).
3. Đổi tên thư mục portable cũ sang `Setup Apps` nếu cần.
4. Tạo cấu trúc thư mục WD.
5. Sao chép, xác minh SHA256 rồi chuyển Desktop và Downloads.
6. Áp dụng tinh chỉnh Windows, mạng, điện năng, đồng hồ và quyền ổ dữ liệu.
7. Cài/cập nhật ứng dụng theo catalog.
8. Khôi phục giấy phép Revo.
9. Đồng bộ model Bionic / LM Studio.
10. Chạy các tweak gốc: hiệu năng, lid, menu chuột phải, virtualization, file association, game shortcut.

## Các nhóm tinh chỉnh

| Nhóm | Hành vi |
| --- | --- |
| Hibernate / Fast Startup | Bật Hibernate đầy đủ; giữ nguyên Fast Startup (`Keep`) |
| Điện năng | Balanced; màn hình 30 phút, Sleep tắt (không bao giờ), CPU 5-100% trên điện và pin; mọi giá trị nằm trong bảng `$script:PowerPolicy` ở đầu Setup-PC.ps1 |
| Menu nguồn | Hiện Hibernate; ẩn Sleep/Lock; nút nguồn dùng Hibernate; gập màn hình không làm gì (điện và pin) |
| SysMain / Prefetch | Không đụng tới (để Windows tự quản) |
| Định dạng giờ | 24 giờ (`HH:mm`, `HH:mm:ss`) cho tài khoản đang dùng |
| Múi giờ / NTP | UTC+7; Windows Time; NTP Cloudflare và Windows; giữ nguồn giờ của domain |
| Dịch vụ hotspot | BFE, Windows Connection Manager, ICS và Windows Mobile Hotspot |
| TCP toàn hệ thống | Autotuning normal, RSS; `NetworkThrottlingIndex` = `0xFFFFFFFF`; `SystemResponsiveness` = 10 |
| Wi-Fi điện năng | Maximum Performance trên điện và pin; chỉ đổi tùy chọn driver hỗ trợ |
| Wi-Fi nâng cao | Transmit power, preferred band, roaming, MIMO, U-APSD, packet coalescing, throughput, fat-channel |
| TCP / DNS theo Wi-Fi | `TcpAckFrequency`=1, `TCPNoDelay`=1, `TcpDelAckTicks`=0; DNS IPv4/IPv6 theo `dnsPreset` |
| Cấu trúc WD | Tạo các thư mục còn thiếu dưới `wdRoot` (mặc định `D:\Wd`) |
| Desktop / Downloads | Sao chép, so SHA256, chuyển Known Folders; giữ dữ liệu nguồn |
| Quyền ổ dữ liệu | Cấp Modify cho tài khoản hiện tại trên ổ NTFS/ReFS; bỏ ổ Windows; lưu ACL trước thay đổi; không chạy `/T` mặc định |
| Đồng hồ phần cứng UTC | `RealTimeIsUniversal`=1 khi `rtcUtc` bật (mặc định tắt; không tự đảo lại nếu đã đặt trước đó) |
| Định vị Windows | Mặc định tắt (`enableLocation=false`). Khi cần: chạy `Tools\Bat_lai_GPS.cmd` (gọi `Setup-PC.ps1 -LocationOnly`) |
| Ứng dụng | Cài/cập nhật theo catalog: WinGet/Store, URL ghim SHA256 hoặc file dự phòng |
| Revo license | Khôi phục `Licenses\Revo\revouninstallerpro5.lic`; kiểm tra chấp nhận trong Revo |
| Bionic / LM Studio | Cấu hình `downloadsFolder`, liên kết `models`, sắp xếp GGUF rồi, nhập GGUF, đọc danh sách model; giữ dữ liệu khi xung đột |

## Cách xử lý khi phần cứng không hỗ trợ

- Chỉ áp dụng mức mà driver/Windows đang có hỗ trợ.
- Mức không đọc được giá trị trước thay đổi hoặc không được driver hỗ trợ sẽ ghi `NotApplicable` và giữ nguyên.
- Không áp giá trị Wi-Fi của máy khác.
- Preset DNS và tùy chỉnh driver chỉ áp dụng cho Wi-Fi vật lý; không đổi IP, mật khẩu Wi-Fi hay VPN.
- Máy thuộc domain giữ DNS và nguồn giờ do hệ thống quản lý.

## Fast Startup và Hibernate

- `fastStartup: "Keep"` giữ nguyên giá trị Fast Startup đang có trước khi chạy.
- `Keep` **không tắt** Fast Startup. Trên Windows sạch có Hibernate, giá trị này thường đang bật.
- Script không cung cấp `Enable` hoặc `Disable`. Giá trị khác `Keep` làm script dừng với lỗi rõ ràng.
- `enableHibernate: true` bật Hibernate đầy đủ.
- Kiểm tra cuối so sánh `HiberbootEnabled` với giá trị đã lưu và xác nhận Hibernate = 1.
- Nếu driver hoặc Windows không hỗ trợ một mục, chỉ mục đó bị bỏ qua; các mục khác vẫn chạy.

## Báo cáo và trạng thái trước thay đổi

- `Logs\Setup-PC_<stamp>\system_*\report.html`: kết quả từng mục Windows.
- `before-registry.json`, `before-system.json`, `before-acl.json`, `*.pow`: giá trị/power plan trước thay đổi.
- `folders_*\report.html` và `files.jsonl`: nhật ký sao chép/xác minh Desktop, Downloads.
- `apps_*\report.html`: kết quả cài/cập nhật ứng dụng.
- `models_*\report.html`: kết quả đồng bộ model.
- Không tự khởi động lại khi còn bước chưa hoàn tất; script ghi việc cần làm và dừng luồng phụ thuộc.
- Apply chỉ yêu cầu khởi động lại khi registry/dịch vụ thực sự đổi giá trị.

## Liên quan

- [README.md](README.md) - cách chạy và cấu trúc dữ liệu.
- [DANH_SACH_CAI_DAT.md](DANH_SACH_CAI_DAT.md) - danh mục ứng dụng.
- [KIEM_TRA.md](KIEM_TRA.md) - kết quả kiểm tra.
