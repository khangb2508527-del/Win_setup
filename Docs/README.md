# Setup-PC - bộ thiết lập Windows 11

Cập nhật **11/12/2026**. Entry chính thức:

```text
D:\Wd\Setup\Setup-PC.cmd   (double-click, tự xin quyền admin)
D:\Wd\Setup\Setup-PC.ps1   (chạy trực tiếp, tự nâng quyền khi Apply)
```

Toàn bộ dữ liệu nằm phẳng tại `D:\Wd\Setup`; không còn thư mục `ADMIN` và không còn script trung gian. Chạy bằng Windows PowerShell 5.1.

## Lệnh nhanh

```powershell
# Double-click hoặc chạy CMD: tự xin admin rồi chạy PS1
D:\Wd\Setup\Setup-PC.cmd -Mode Plan
D:\Wd\Setup\Setup-PC.cmd

# Hoặc gọi PowerShell trực tiếp
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Plan

# Cài thật theo hồ sơ Current
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply

# Chỉ cài app dự phòng, không mạng; từ chối nếu lựa chọn còn app online
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -Offline

# Chấp nhận bỏ qua rõ ràng các app online trong chế độ offline
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -Offline -AllowPartialOffline

# Chỉ tinh chỉnh Windows
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -SystemOnly

# Một vài app cụ thể (key hoặc tên trong catalog)
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -Keys 'GenOffice,3uTools'

# Toàn bộ mục đang bật
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Plan -Profile All
```

`-Mode Plan` / `-DryRun` chỉ đọc: không cài app, không đổi registry, không chuyển Desktop/Downloads, không tạo điểm khôi phục. Plan kiểm tra thật sự file dự phòng, SHA256, mẫu phần cứng và cấu hình URL; mục thiếu file hoặc sai cấu hình sẽ báo lỗi thay vì `Planned`.

`-Mode Apply` mặc định hỏi xác nhận và tự nâng quyền. Thêm `-NoPrompt` khi chạy tự động.

## Cấu trúc

| Đường dẫn | Vai trò |
| --- | --- |
| `D:\Wd\Setup\Setup-PC.ps1` | Entry chính, chứa toàn bộ luồng trong một file |
| `D:\Wd\Setup\Setup-PC.cmd` | Launcher double-click: xin admin qua UAC rồi gọi PS1, giữ cửa sổ để đọc kết quả |
| `D:\Wd\Setup\complete-apps.json` | Danh mục 134 app: ID nguồn, URL/SHA256 hoặc file dự phòng |
| `D:\Wd\Setup\setup-settings.json` | Cấu hình tinh chỉnh Windows (`edition` = `SETUP`) |
| `D:\Wd\Setup\Setup-SHA256.json` | Manifest kiểm tra toàn vẹn file runtime |
| `D:\Wd\Setup\installers\` | Bộ cài/portable dự phòng cho 8 app không có gói online ổn định |
| `D:\Wd\Setup\Manifests\` | Manifest WinGet nội bộ đã ghim SHA256 (EVKey) |
| `D:\Wd\Setup\Licenses\Revo\` | Giấy phép Revo Uninstaller Pro |
| `D:\Wd\Setup\Tools\Build-Package.ps1` | Tạo manifest, tài liệu danh mục và ZIP gói |
| `D:\Wd\Setup\Docs\` | Tài liệu |
| `D:\Wd\Setup\Logs\` | Log và báo cáo HTML của từng lần chạy |
| `D:\Wd\Setup\Downloads\CatalogCache\` | Cache tải gói online |
| `D:\Wd\Setup\Backup\` | Bản sao lưu trước thay đổi |

`-DataRoot` cho phép đặt dữ liệu ở nơi khác. Mặc định là `D:\Wd\Setup`. Nếu thiếu file `setup-settings.json` hoặc JSON hỏng, script dừng với exit code 2; không còn âm thầm dùng giá trị mặc định sai.

## Chính sách cài ứng dụng

- **Online trước**: 113 mục dùng gói online.
  - 88 mục WinGet.
  - 21 mục Microsoft Store.
  - 4 mục URL HTTPS phiên bản cố định, ghim SHA256: GenOffice, EternalMonitor, 3uTools, RPG Maker VX Ace RTP.
- **Dự phòng**: 8 mục chỉ có file dự phòng vì không có gói online ổn định: ATK HUB, ASUS System Control Interface, Equalizer APO, FiiO USB DAC, HoYoPlay, IoTDriver, Peace, SensorOverlay. Tổng dung lượng khoảng 481,3 MiB.
- Không có mục nào vừa có gói online vừa có file dự phòng.
- Không có fallback local cho app online, kể cả khi nguồn online lỗi. App lỗi nhận `NeedsSource` và batch kết thúc với exit code 2.
- `-Offline` chỉ cài app dự phòng và **từ chối chạy** nếu lựa chọn còn app online. `-AllowPartialOffline` là lựa chọn rõ ràng để bỏ qua các app đó.
- Nếu một lần cập nhật nguồn WinGet thất bại, script chỉ ghi cảnh báo và vẫn thử từng gói; không đánh dấu toàn bộ app là `NeedsSource`.
- EVKey nằm ngoài catalog, cài từ manifest nội bộ khi máy chưa có mục tự khởi động hợp lệ. Mục Run key trỏ tới file không còn tồn tại sẽ bị xóa.
- `-LegacyApps` là tùy chọn riêng để cài thêm app gốc ngoài catalog; mặc định không chạy.

### Điều kiện của gói URL

Một app chỉ được chuyển sang `online.source = "url"` khi có đủ:

1. URL HTTPS trỏ tới phiên bản cố định, không phải `/latest` và không do JavaScript sinh.
2. SHA256 ghim trong catalog.
3. Chữ ký Authenticode hợp lệ nếu nhà phát hành có ký.
4. Cài và xác minh được trên máy sạch.

SourceForge trả 403 cho tải trực tiếp bằng script, nên Equalizer APO và Peace tiếp tục dùng file dự phòng. HoYoPlay, ATK HUB và FiiO không có URL phiên bản ổn định nên cũng giữ dự phòng.

## Cấu hình Windows

`setup-settings.json` hiện có:

```json
{
  "schemaVersion": 1,
  "edition": "SETUP",
  "fastStartup": "Keep",
  "enableHibernate": true,
  "dnsPreset": "CloudflareGoogle",
  "rtcUtc": false,
  "dataDriveAcl": true,
  "wdRoot": "D:\\Wd"
}
```

- `fastStartup`: chỉ chấp nhận `Keep`.
- `dnsPreset`: `CloudflareGoogle`, `Cloudflare`, `Google` hoặc `Dhcp`.
- `rtcUtc`: đặt đồng hồ phần cứng theo UTC.
- `enableLocation`: bật định vị Windows mỗi lần chạy (mặc định `false`; dùng `Tools\Bat_lai_GPS.cmd` khi cần).
- Ổ dữ liệu (`wdRoot`, mặc định `D:\Wd`) là bắt buộc: không có ổ này thì script báo lỗi và không làm gì.
- `dataDriveAcl`: cấp quyền Modify cho tài khoản hiện tại trên ổ dữ liệu.
- `wdRoot`: gốc cấu trúc thư mục WD.

### Fast Startup

`Keep` nghĩa là **giữ nguyên** giá trị Fast Startup đang có trên Windows sạch, thường là đang bật khi Hibernate khả dụng. Script **không bật và không tắt** Fast Startup. Tùy chọn `Enable` cũ đã bị loại bỏ để tránh mâu thuẫn giữa tài liệu và code.

Nếu sau này cần tắt Fast Startup, phải thêm một giá trị `Disable` ở đúng một nơi trong code, cập nhật kiểm tra cuối và tài liệu; hiện tại không hỗ trợ.

Chi tiết từng bước ở [TINH_CHINH_WINDOWS.md](TINH_CHINH_WINDOWS.md).

## Log, báo cáo và khôi phục

- Mỗi lần chạy tạo `D:\Wd\Setup\Logs\Setup-PC_<stamp>\` với các thư mục `apps_*`, `system_*`, `wd_*`, `folders_*`, `models_*`.
- Mỗi thư mục có `report.html`; log gốc nằm ngay trong `Logs`.
- Trước khi đổi cấu hình, script lưu registry, power plan và ACL liên quan trong thư mục báo cáo tương ứng.
- `D:\Wd\Setup\Backup\<stamp>\` chứa bản sao lưu dữ liệu người dùng và cấu hình được chọn.
- Apply chỉ hỏi khởi động lại khi thật sự có giá trị thay đổi; chạy lại lần hai không đổi gì sẽ không hỏi.

## Đóng gói

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Tools\Build-Package.ps1 -Zip
```

Lệnh này kiểm tra toàn bộ SHA256 của file dự phòng, tạo lại `Docs\DANH_SACH_CAI_DAT.md`, ghi `Setup-SHA256.json` và xuất `D:\Wd\Setup-PC.zip`. ZIP hiện khoảng 451 MiB và loại trừ `Logs`, `Downloads`, `Backup`.

## An toàn và giới hạn

- Chạy Apply bằng đúng tài khoản Windows cần dùng; nếu UAC nâng quyền sang tài khoản khác, script dừng trước khi đổi thiết lập người dùng.
- Game vẫn cần đăng nhập và tải dữ liệu trong launcher.
- Revo và các dịch vụ có tài khoản vẫn cần giấy phép và đăng nhập hợp lệ.
- Bộ cài không thay thế sao lưu tài liệu, tài khoản, dự án, dữ liệu AI hoặc dữ liệu game.
- Chưa chạy Apply đầy đủ trên Windows sạch; xem [KIEM_TRA.md](KIEM_TRA.md).

## Tài liệu khác

- [PIPELINE.md](PIPELINE.md) - toàn bộ pipeline, thứ tự từng bước và các tinh chỉnh.
- [DANH_SACH_CAI_DAT.md](DANH_SACH_CAI_DAT.md) - danh mục 134 app và cách cài.
- [TINH_CHINH_WINDOWS.md](TINH_CHINH_WINDOWS.md) - các nhóm tinh chỉnh Windows.
- [KIEM_TRA.md](KIEM_TRA.md) - lịch sử và kết quả kiểm tra.
