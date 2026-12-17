# Setup-PC fix2 (bản chốt 14/12/2026)

## Cách áp dụng
1. Sao lưu thư mục `D:\Wd\Setup`.
2. Giải nén file này đè vào đúng thư mục đó (giữ nguyên `installers\`, `Tools\`, `Backup\`).
3. Chạy `Setup-PC.cmd -Mode Plan` một lần để xem kế hoạch (hồ sơ Current: 110 app), rồi chạy `Setup-PC.cmd` (mặc định là Apply).
4. Lưu SHA256 của `Setup-PC.ps1` (xem trong tin nhắn bàn giao) ở nơi khác, ngoài ổ D:.

## Quyết định đã chốt và đã áp dụng
- **Ổ dữ liệu bắt buộc:** thiếu D: (chưa gắn, chưa format, hoặc không phải ổ cố định) thì báo lỗi và dừng mọi tác vụ (mã thoát 3). Không còn lùi về `C:\Wd`.
- **Nguồn điện, một bảng duy nhất** (`$script:PowerPolicy` trong Setup-PC.ps1; trước đây giá trị nằm ở 3 chỗ, chỗ chạy sau đè chỗ chạy trước):
  Balanced; tắt màn hình 30 phút; Sleep không bao giờ; CPU 5-100% (điện và pin); nút nguồn = Hibernate; gập màn hình = không làm gì (cả điện và pin); menu nguồn ẩn Sleep/Lock, hiện Hibernate.
- **Fast Startup:** giữ nguyên như hiện tại. Hibernate vẫn ép `/type full` (cần cho nút nguồn Hibernate).
- **SysMain:** bỏ cả nhóm tinh chỉnh (Prefetcher/Superfetch và ép dịch vụ). Windows tự quản.
- **DNS:** `dnsPreset` = `CloudflareGoogle`, thứ tự 1.1.1.1, 1.0.0.1, 8.8.8.8, 8.8.4.4 (Cloudflare ưu tiên).
- **Đồng hồ phần cứng:** `rtcUtc` = `false` (không đặt gì; không tự đảo giá trị `RealTimeIsUniversal` nếu đã đặt trước đó).
- **Định vị Windows:** mặc định tắt (`enableLocation` = `false`). Khi cần, chạy `Tools\Bat_lai_GPS.cmd`; file này chỉ gọi `Setup-PC.ps1 -LocationOnly`, nên chỉ còn một bản cài đặt (có sao lưu registry và kiểm tra lại).
- **Ứng dụng:** tắt Claude Desktop, Epic Games Launcher, Cursor, Webex, ONLYOFFICE, Ollama và Windows Sandbox (ưu tiên Valorant); Codex CLI đưa vào hồ sơ Current; Build Tools cài mặc định của WinGet (bỏ `override` workload C++). Current = 110 app, 24 mục tắt.
- **Phiên bản:** nhãn là `2026.12.13-fix2`.
- **Kiểm gói lúc chạy:** script so file với `Setup-SHA256.json` khi bắt đầu, chỉ cảnh báo (không chặn). Tắt bằng `-SkipManifestCheck`.
- **Kết quả ngắn cho AI:** sau mỗi lần chạy có `Logs\Ket-qua-moi-nhat.txt` (chỉ lỗi, mục cần xem, việc làm tay) để dán cho AI; log đầy đủ vẫn ở `Logs\`.
- **Build-Package.ps1:** sửa cách đếm "Current" (chỉ tính mục vừa bật vừa thuộc Current); Docs đã tạo lại.

## Giữ nguyên theo quyết định
ACL ổ dữ liệu, dịch vụ hotspot, driver IoT (`installers\IoTDriver\iot_v215.exe`, bàn phím), SetUserFTA (có thể bị script chặn trên Windows build này và dùng registry thay thế), Revo (cài xong rồi chép license trước lần mở đầu tiên), `py` đã có, FFmpeg trong PATH.

## Các sửa đổi từ bản vá 13/12 (vẫn còn hiệu lực)
- DataRoot là thư mục chứa script; chặn khi gói nằm trong Desktop/Downloads sắp bị chuyển.
- `-Keys` chỉ cài app, không chuyển thư mục và không chỉnh Windows.
- `-Mode Plan` không còn xoá Run key của EVKey; gọi trực tiếp `.\Setup-PC.ps1` không còn lỗi GetNewClosure.
- Restore point: bật System Protection, bỏ giới hạn 24 giờ, kiểm tra lại đã tạo.
- Khôi phục G-Helper/EVKey từ lần backup gần nhất.
- SetUserFTA: chỉ chạy bản kèm theo đã ghim SHA256, không tải về.
- Chỉ hỏi reboot khi có thay đổi thật; app báo 3010 không dừng cả lô; app lỗi không làm bỏ qua Revo và model.
- Bỏ tweak Nagle; chỉ đổi ACL trên ổ Fixed.
- Task EVKey: chạy khi dùng pin, không bị dừng sau 72 giờ, quyền cao nhất; bật LocalManifestFiles trước khi cài EVKey.
- Tìm Valorant cả ở ổ hệ thống.
- `complete-apps.json`: tắt 4 bản FFmpeg trùng, Python Launcher, Python Install Manager; không chép `sensor_history.csv` và `.pdb`; ghim lại hash EternalMonitor.
- `Manifests/EVKey.yaml`: hash theo file tác giả đăng ngày 11/12/2026 (đã tải lại và đối chiếu ngày 14/12: khớp). Chưa audit nội dung file, nên quét trước khi tin.

## Chưa làm / cần quyết định
- **EVKey:** luồng hiện tại cài từ manifest WinGet đã ghim hash, khôi phục `setting.tree` từ bản backup, rồi **cố ý tắt tự cập nhật** (`AUpdate=0`). Chưa có bản kèm trong gói để dùng khi offline. Yêu cầu "chạy update sau khi cài" đang mâu thuẫn với việc tắt tự cập nhật, nên chưa đổi.
- Rà từng app phần cứng ASUS để chỉ cài khi đúng máy mới làm được một phần (đã có cơ chế bỏ qua theo model ở vài chỗ); chưa rà hết.

## Giới hạn kiểm thử
Đã kiểm cú pháp bằng PowerShell 7.4 trên Linux và chạy thử riêng hàm kiểm manifest và hàm ghi file kết quả. Chưa chạy trên Windows PowerShell 5.1 hay Windows thật; các hàm sửa nguồn điện, kiểm ổ D: và `-LocationOnly` mới chỉ được kiểm bằng đọc code. Không có máy ảo, nên lần chạy đầu trên máy thật nên bắt đầu bằng `-Mode Plan`.
