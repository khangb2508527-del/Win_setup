# Pipeline của Setup-PC

Cập nhật **11/12/2026**. Tài liệu mô tả toàn bộ luồng `Setup-PC.ps1` làm gì, theo thứ tự thực tế trong code, gồm cả các bước "best-effort" và ghi chú về xử lý song song.

- Entry chính: `D:\Wd\Setup\Setup-PC.ps1`
- Entry double-click: `D:\Wd\Setup\Setup-PC.cmd` (tự xin quyền admin rồi gọi PS1)
- Phiên bản script: `2026.12.09-online-only`
- Catalog: **134 mục**, **110 bật**, **110 Current**; **113 online** (88 WinGet, 21 Microsoft Store, 4 URL HTTPS ghim SHA256), **8 fallback** (9 file), **13 mục không online/không fallback**.

## 1. Tổng quan

`Setup-PC.ps1` là một file duy nhất, chạy trong một tiến trình PowerShell 5.1. Toàn bộ công việc diễn ra **tuần tự**; không có `Start-Job`, `Start-ThreadJob`, runspace hay `ForEach-Object -Parallel`.

Thứ tự tổng quát:

```text
Preflight
  → Portable app folders
  → Backup + Restore Point
  → WD structure + Desktop/Downloads
  → Windows tuning (Setup preset)
  → Applications (catalog)
  → Revo license
  → Bionic / LM Studio models
  → Power / Performance / Classic menu / Virtualization
  → Default applications
  → Games
  → Summary + Reboot
```

Nếu chạy `-SystemOnly`, pipeline rút gọn còn:

```text
Preflight → Windows tuning → Summary + Reboot
```

## 2. Các chế độ và tham số chính

| Tham số | Ý nghĩa |
| --- | --- |
| `-Mode Plan` / `-DryRun` | Chỉ đọc: không cài app, không đổi registry, không chuyển thư mục, không tạo restore point. Vẫn ghi log/báo cáo. |
| `-Mode Apply` | Mặc định; thực thi thay đổi và hỏi xác nhận. |
| `-Profile Current` | 110 app thuộc hồ sơ Current (mặc định). |
| `-LocationOnly` | Chỉ bật định vị Windows rồi thoát (dùng bởi `Tools\Bat_lai_GPS.cmd`). |
| `-SkipManifestCheck` | Không so file với `Setup-SHA256.json` lúc bắt đầu (chỉ cảnh báo, không chặn). |
| `-Profile All` | Toàn bộ app đang bật (123). |
| `-Profile Core / Hardware / Games` | Lọc theo nhóm catalog. |
| `-Keys 'A,B'` | Chọn đúng app theo key hoặc tên; tự kéo theo `requires`. |
| `-Offline` | Chỉ dùng bộ cài kèm; **từ chối chạy** nếu lựa chọn còn app online. |
| `-AllowPartialOffline` | Đi kèm `-Offline`; bỏ qua rõ ràng app online và ghi `SkippedOffline`. |
| `-AppMode Install / Update / Check` | Cài, chỉ cập nhật, hoặc chỉ kiểm tra danh tính gói. |
| `-SystemOnly` | Chỉ chạy phần tinh chỉnh Windows của Setup. |
| `-SkipWD / -SkipSystem / -SkipApps / -SkipRevo / -SkipModels / -SkipTweaks / -SkipDefaults / -SkipGames` | Bỏ từng nhóm. |
| `-PowerPlan Keep / High / Ultimate` | `Keep` giữ Balanced từ bước tuning; `High/Ultimate` đổi sau đó. |
| `-FastStartup` | Chỉ nhận `Keep`. |
| `-ValorantSafe` | Tắt Hyper-V/VMP/Sandbox/WSL, `hypervisorlaunchtype off`. |
| `-EnableWSL` | Bật WSL2 + VMP, `hypervisorlaunchtype auto`. |
| `-NoPrompt` | Không hỏi xác nhận đầu/cuối. |
| `-NoRestart` | Không hỏi khởi động lại. |
| `-NoRestorePoint` | Không tạo điểm khôi phục. |
| `-UpgradeApps` | Sau khi cài, chạy thêm lượt Update. |
| `-LegacyApps` | Cài thêm app gốc ngoài catalog (mặc định tắt). |
| `-DataRoot <path>` | Đổi gốc dữ liệu; mặc định `D:\Wd\Setup`. |

## 3. Giai đoạn 0 — Preflight

1. **Đọc tham số, chuẩn hóa mode**: `Plan` ép `DryRun`; `DryRun` ép `Mode=Plan`.
2. **Xác định quyền**:
   - Nếu chưa admin và không phải Plan, script tự gọi UAC bằng `Start-Process -Verb RunAs`, truyền lại toàn bộ tham số và `-ExpectedUserSid`.
   - `Setup-PC.cmd` làm bước này trước; script thấy đã admin nên không nâng quyền lần hai.
   - Plan không admin vẫn chạy nhưng cảnh báo một số kiểm tra có thể thiếu.
3. **Chống đổi tài khoản**: khi Apply, nếu tiến trình elevated thuộc user khác `ExpectedUserSid`, script dừng ngay, không đổi gì.
4. **Xác định DataRoot**:
   - `-DataRoot` nếu có.
   - Ngược lại `D:\Wd\Setup` nếu ổ D: tồn tại.
   - Ổ dữ liệu bắt buộc phải có; nếu không, script dừng với mã thoát 3.
5. **Nạp `setup-settings.json`**:
   - Thiếu file, JSON hỏng, sai `schemaVersion`/`edition` → in lỗi và `exit 2`.
   - Không còn âm thầm dùng giá trị mặc định.
6. **Xác định đường dẫn**:
   - `Logs`, `Downloads\CatalogCache`, `Tools`, `Backup\<stamp>` dưới DataRoot.
   - `Tools\WinGetProcess.ps1` là helper chạy gói cài có timeout/exit code.
   - `Tools\.apps.lock` khóa một tiến trình cài tại một thời điểm.
   - `Licenses\Revo\revouninstallerpro5.lic`.
   - `payload\` cạnh script chỉ còn dùng cho HEVC thủ công.
7. **Khởi động log**: `Setup-PC_<stamp>_<pid>.log`, transcript, thư mục `Logs\Setup-PC_<stamp>\`.
8. **Dò môi trường**: winget, curl, admin, phiên bản PowerShell, payload folder, catalog tồn tại.
9. **Xác nhận**: Apply không có `-NoPrompt` sẽ liệt kê các nhóm việc và hỏi `Continue? [Y/n]`.

## 4. Giai đoạn 1 — Chuẩn bị và sao lưu

### 4.1. Portable app folders

- Nếu tồn tại `%LOCALAPPDATA%\Programs\ADMIN Apps`, đổi tên thành `Setup Apps`.
- Đổi thư mục Start Menu tương ứng.
- Sửa `TargetPath`/`WorkingDirectory` của shortcut `.lnk` từ `Programs\ADMIN Apps` sang `Programs\Setup Apps`.
- Nếu cả hai thư mục cùng tồn tại: không trộn, ghi cảnh báo và yêu cầu xử lý tay.

### 4.2. Backup

Tạo `Backup\<stamp>\` và:

- **System Restore checkpoint** (`Checkpoint-Computer`, type `MODIFY_SETTINGS`) trừ khi `-NoRestorePoint`.
- **G-Helper**: `config.json` + toàn bộ `%APPDATA%\GHelper`.
- **EVKey**: `setting.tree` mới nhất, thư mục chứa nó, `HKCU\Software\EVKey`.
- **EternalMonitor**: `settings.json`, `second-screen-rule.json`, `remote-config.json` nếu có.
- **Power scheme**: export `.pow` của scheme đang dùng.
- **Registry file associations**: `.7z`, `.rar`, `.zip`, `7-Zip.*`, `ASC.*`, `Word Document`, `PDF Document`, `.docx`, `.xlsx`, `.pptx`, `.pdf`, `.html`, `User Shell Folders`.
- **Tuning**: `before-system.json`, `before-registry.json`, `before-acl.json` được ghi trong thư mục `system_*` khi bước tuning bắt đầu.

## 5. Giai đoạn 2 — WD structure và Known Folders

### 5.1. Tạo cấu trúc WD

Dưới `wdRoot` (mặc định `D:\Wd`):

```text
01-Study
02-Software
03-Projects
04-Media
05-Games
06-gguf
PC
PC\Desktop
PC\Downloads
```

- Chỉ tạo thư mục còn thiếu; không di chuyển file.
- Chặn nếu đường dẫn là file hoặc chứa reparse point.
- Báo cáo: `Logs\Setup-PC_<stamp>\wd_*\report.html`.

### 5.2. Chuyển Desktop và Downloads

- Đích: `D:\Wd\PC\Desktop`, `D:\Wd\PC\Downloads` (theo `wdRoot`).
- Kiểm tra:
  - Desktop và Downloads phải khác nhau, không lồng nhau.
  - Đích không được trùng nguồn của thư mục kia.
  - Từ chối nếu thư mục nguồn do OneDrive quản lý.
  - Chặn reparse point.
- Apply:
  1. Ghi `before.json`.
  2. Copy toàn bộ cây dữ liệu sang đích.
  3. Tính và đối chiếu SHA256 từng file; ghi `files.jsonl`.
  4. Gọi `SHSetKnownFolderPath` cho Desktop/Downloads.
  5. Đọc lại để xác minh; nếu lỗi thì khôi phục đường dẫn cũ.
- **Dữ liệu nguồn được giữ nguyên**, không xóa.
- Cần đăng xuất/đăng nhập lại để Explorer làm mới.

## 6. Giai đoạn 3 — Windows tuning (Setup preset)

Hàm `Invoke-WindowsTuning` chạy khi không có `-SkipSystem` (hoặc khi `-SystemOnly`).

### 6.1. Kiểm tra cấu hình

- `fastStartup` bắt buộc `Keep`.
- `enableHibernate` bắt buộc `true`.
- Ghi `plan.json` để Plan và Apply dùng cùng một kế hoạch.
- Apply yêu cầu admin và đúng `ExpectedUserSid`.

### 6.2. Thứ tự các nhóm

| Thứ tự | Nhóm | Việc làm |
| --- | --- | --- |
| 1 | `Hibernate` | Đọc `HiberbootEnabled`, bật Hibernate, khôi phục nguyên giá trị Fast Startup. |
| 2 | `Power` | Kích hoạt Balanced; màn hình 30 phút; sleep không bao giờ; CPU min 5%, max 100% cho AC/DC. |
| 3 | (bỏ) | Nhóm SysMain đã bị gỡ; Windows tự quản. |
| 4 | `PowerMenu` | Hiện Hibernate, ẩn Sleep/Lock; nút nguồn = Hibernate; gập màn hình = không làm gì (AC/DC). |
| 5 | `TimeFormat` | `HH:mm`, `HH:mm:ss`, `iTime=1`, `iTLZero=1` cho user hiện tại. |
| 6 | `RtcUtc` | `RealTimeIsUniversal=1` nếu `rtcUtc=true`. |
| 7 | `Hotspot` | Bật BFE, Windows Connection Manager, ICS, Windows Mobile Hotspot. |
| 8 | `Network` | Wi-Fi power/advanced, TCP toàn cục, TCP theo interface, DNS preset. |
| 9 | `TimeSync` | Timezone UTC+7, w32time automatic, NTP Cloudflare + Windows, resync. |
| 10 | `DataAcl` | Cấp Modify cho user hiện tại trên ổ dữ liệu NTFS/ReFS không phải ổ hệ thống. |
| 11 | `Verification` | So Fast Startup với giá trị đã lưu; Hibernate = 1; `powercfg /a`; xác minh Wi-Fi. |

### 6.3. Chi tiết Network

- `WlanSvc` automatic + running.
- Wi-Fi power plan: Maximum Performance cho AC/DC.
- Multimedia:
  - `NetworkThrottlingIndex = 0xFFFFFFFF`
  - `SystemResponsiveness = 10`
- TCP toàn cục: `autotuninglevel=normal`, `rss=enabled`.
- Power management của adapter Wi-Fi (best-effort, chỉ khi driver hỗ trợ):
  - `AllowComputerToTurnOffDevice=Disabled`
  - `SelectiveSuspend=Disabled`
  - `DeviceSleepOnDisconnect=Disabled`
  - `D0PacketCoalescing=Disabled`
  - `WakeOnMagicPacket=Disabled`
  - `WakeOnPattern=Disabled`
- Thuộc tính nâng cao (best-effort):
  - Transmit Power = Highest/Maximum
  - Preferred Band = 6 GHz hoặc 5 GHz (theo giá trị driver hỗ trợ)
  - Roaming Aggressiveness = Medium-low/Lowest
  - MIMO Power Save = No SMPS/Disabled
  - U-APSD = Disabled
  - Packet Coalescing = Disabled
  - Throughput Booster = Enabled
  - Fat Channel Intolerant = Disabled
- Registry theo interface Wi-Fi:
  - `TcpAckFrequency=1`
  - `TCPNoDelay=1`
  - `TcpDelAckTicks=0`
- DNS theo `dnsPreset`:
  - `CloudflareGoogle`: 1.1.1.1, 1.0.0.1, 8.8.8.8, 8.8.4.4 + IPv6 tương ứng (Cloudflare ưu tiên).
  - `Cloudflare`, `Google`, `Dhcp`.
- Sau khi đổi, adapter có thể được restart; script chờ tối đa 30 giây để có link `Up`.
- Thiết bị domain: giữ DNS và nguồn giờ do domain quản lý; vẫn áp các mục phần cứng hỗ trợ.

### 6.4. Nguyên tắc an toàn

- Mỗi mục không đọc/không lưu được trạng thái trước → giữ nguyên, ghi `NotApplicable`.
- Chỉ áp giá trị driver thực sự hỗ trợ; không copy giá trị của máy khác.
- Không đổi IP, mật khẩu Wi-Fi, VPN.
- Fast Startup: **không bật, không tắt**.
- `ChangedWindows` chỉ true khi registry/dịch vụ thực sự đổi; nhờ đó lần chạy lại không đổi gì sẽ không hỏi reboot.

## 7. Giai đoạn 4 — Ứng dụng

### 7.1. Chọn app

- `-Keys` được tách theo `,`/`;`, khớp `key` hoặc `name`, tự thêm `requires`.
- Không có `-Keys`: lọc theo `Profile` và `enabled`.
- Sắp xếp theo `order` rồi `name`.

### 7.2. Chính sách nguồn

| Loại | Cách cài | Fallback |
| --- | --- | --- |
| WinGet | `winget install --id ... --exact` | Không |
| Microsoft Store | `winget install --source msstore` | Không |
| URL | Tải HTTPS phiên bản cố định, kiểm SHA256 (và chữ ký nếu có), chạy installer | Không |
| Fallback | File kèm, kiểm SHA256, không reparse point | Chính nó |

- Không có mục nào vừa online vừa fallback.
- App online lỗi → `NeedsSource`/`Failed`; **không** tự chuyển sang file kèm.
- `-Offline`:
  - Mặc định: nếu lựa chọn còn app online → dừng, exit 2, liệt kê app.
  - `-AllowPartialOffline`: app online nhận `SkippedOffline`.
- Nguồn winget/msstore được kiểm tra một lần; lỗi `source update` chỉ là cảnh báo.
- Có `Tools\.apps.lock` để tránh hai tiến trình cài chồng nhau.
- App dùng manifest nội bộ: bật `LocalManifestFiles` nếu cần.

### 7.3. Luồng từng app

```text
Đọc catalog
  → kiểm schema/key/trùng lặp/URL/SHA256/modelRegex
  → chụp snapshot máy (ARP, appx, shortcut, model)
  → nếu đã cài: AlreadyInstalled
  → nếu sai phần cứng: NotForThisHardware
  → cài theo nguồn
  → kiểm tra exit code
  → dò lại app tối đa 7 lần × 2 giây
  → Installed / VerificationPending / Failed
  → ghi report.html sau mỗi app
```

- Timeout mặc định 45 phút/app.
- Exit code installer:
  - `0`: thành công, chuyển sang xác minh.
  - `3010`/`1641`: `RebootRequired`, dừng batch.
  - `1223`: `Cancelled`.
  - Khác 0: `Failed`.
- `VerificationPending`/`TimedOut`/`RebootRequired` đặt `StopBatch`: không chạy app tiếp theo, tránh cài chồng.
- Không chạy lại installer lần hai khi xác minh chưa xong.

### 7.4. URL package

1. `Plan`: chỉ kiểm tra URL HTTPS + SHA256, không tải.
2. Apply/Check:
   - Tải vào `Downloads\CatalogCache`.
   - So SHA256 đã ghim.
   - Nếu có `signer`: kiểm tra Authenticode và subject.
3. `Check`/`Download`: dừng ở `Downloaded`.
4. `Install`:
   - `exe`: chạy trực tiếp với `arguments`.
   - `msi`: `msiexec /i ... /qn /norestart`.
   - `zipInstaller`: giải nén, chạy `launch`.
   - Chạy qua helper có timeout, ghi `*-process.json`.
5. Xác minh app; nếu không thấy → `VerificationPending`, dừng batch.

### 7.5. Sau khi cài

- `-UpgradeApps`: chạy thêm lượt `Update` (chỉ app đã cài).
- Nếu G-Helper vừa được cài/cập nhật: khôi phục `config.json` đã backup.
- `-LegacyApps`: cài thêm app gốc ngoài catalog (chỉ khi online, không `-Keys`).
- **HEVC**: kiểm tra gói đã cài; có thể dùng Store hoặc `.appx` trong `payload` với `-AllowSideload`.
- **Developer audit**: chỉ báo trạng thái Visual Studio/Windows SDK, không cài.
- **EVKey**: cài từ manifest nội bộ nếu chưa có autostart hợp lệ; xóa Run key trỏ file không tồn tại.

### 7.6. Trạng thái thường gặp

`Planned`, `AlreadyInstalled`, `Installed`, `Updated`, `Downloaded`, `LocalReady`, `NeedsSource`, `SkippedOffline`, `NeedsLauncher`, `NeedsWindowsComponent`, `ManagedByWindows`, `NotForThisHardware`, `MissingInstaller`, `VerificationPending`, `VerificationFailed`, `TimedOut`, `Cancelled`, `Failed`, `DependencyFailed`, `NotRun`, `RebootRequired`.

## 8. Giai đoạn 5 — Revo license

- Nguồn: `Licenses\Revo\revouninstallerpro5.lic`, fallback `D:\Wd\02-Software\ASoftware\Revo\revouninstallerpro5.lic`.
- Kiểm tra Revo đã đăng ký trong Uninstall registry.
- Chặn reparse point trên đường dẫn đích.
- Copy sang file tạm, xác minh SHA256, rồi `Replace`/`Move` vào `%ProgramData%\VS Revo Group\Revo Uninstaller Pro`.
- Bản cũ được giữ thành `.before-<stamp>`.
- Không tự động chấp nhận license trong UI Revo.

## 9. Giai đoạn 6 — Bionic / LM Studio models

- `Bionic`: sửa `downloadsFolder` trong `%USERPROFILE%\.lmstudio\apps\bionic\settings.json` thành `D:\Wd\06-gguf`; backup file trước.
- `models`: tạo junction `%USERPROFILE%\.lmstudio\models` → `D:\Wd\06-gguf`.
  - Nếu đã đúng: giữ nguyên.
  - Nếu là thư mục thật có dữ liệu: không ghi đè, ghi `NeedsReview`.
- Sắp xếp `.gguf` rời vào `06-gguf\imported\<tên>\`.
- File trùng hash: giữ nguyên; file trùng tên khác hash: thêm hậu tố hash.
- Ghi `models.json`; chạy `lms ls` nếu có.
- Báo cáo: `models_*\report.html`.

## 10. Giai đoạn 7 — Setup-PC tweaks gốc

Chạy khi không có `-SkipTweaks`.

### 10.1. Power configuration (`Invoke-PowerTweaks`)

- `-PowerPlan High/Ultimate`: đổi scheme sau Balanced; Ultimate tạo scheme nếu chưa có.
- `powercfg /hibernate on`.
- Nút nguồn = Hibernate; đóng nắp = không làm gì (AC/DC).
- Ẩn Sleep; giữ Hibernate, Shut Down, Restart.
- **Fast Startup giữ nguyên**.

### 10.2. Performance and network

- `HwSchMode=2` (Hardware-accelerated GPU scheduling; cần reboot).
- Tắt Game DVR/App Capture (`GameDVR_Enabled=0`, `AppCaptureEnabled=0`, `AllowGameDVR=0`).
- `SystemResponsiveness=10`, `NetworkThrottlingIndex=0xFFFFFFFF`.
- `LongPathsEnabled=1`.
- Bật Game Mode (`AllowAutoGameMode=1`, `AutoGameModeEnabled=1`).
- Không đụng Defender, không xóa service, không tắt Nagle, không hack timer resolution.

### 10.3. Classic right-click menu

- Tạo `HKCU\Software\Classes\CLSID\{86ca1aa0-...}\InprocServer32` với giá trị rỗng.
- Khởi động lại Explorer để áp dụng.

### 10.4. Virtualization / Valorant

- Đọc trạng thái Hyper-V, VMP, WSL, Sandbox, WHP.
- `-EnableWSL`: bật WSL + VMP, `hypervisorlaunchtype auto`, `wsl --update`, mặc định WSL2.
- `-ValorantSafe`: tắt WSL/VMP/Sandbox/Hyper-V/WHP, `hypervisorlaunchtype off`.
- Hai cờ loại trừ nhau.
- Mặc định: không đổi; nhắc dùng cờ nếu Vanguard chặn.

## 11. Giai đoạn 8 — Default applications

- Đọc `UserChoice` hiện tại cho `.7z`, `.rar`, `.zip`, `.docx`, `.xlsx`, `.pptx`, `.pdf`, `.html`.
- Đăng ký association cho 7-Zip, GenOffice, Chrome.
- Thêm `OpenWithProgids` để app xuất hiện trong "Open with".
- Gọi SetUserFTA nếu có.
- Windows có thể vẫn hỏi "How do you want to open this file?" với extension do UserChoice bảo vệ; người dùng chọn một lần và tick "Always".

## 12. Giai đoạn 9 — Games

- VALORANT/Riot Client tại `D:\Wd\05-Games\Riot Games\...`:
  - Tạo shortcut `VALORANT.lnk`.
  - Đặt GPU preference `GpuPreference=2` cho `VALORANT.exe` và `VALORANT-Win64-Shipping.exe`.
- HoYoPlay tại `05-Games\HoYoPlay\launcher.exe`: tạo shortcut.
- Genshin Impact tại `05-Games\Genshin Impact game\GenshinImpact.exe`: shortcut + GPU preference.
- Không cài game; chỉ nhận diện và tạo shortcut.

## 13. Giai đoạn 10 — Tổng kết, exit code, reboot

- In bảng trạng thái app, đường dẫn report, issue, manual action.
- Exit code cuối:
  - `0`: không có issue.
  - `2`: có issue (kể cả app lỗi hoặc tuning cần xem lại).
  - `1`: lỗi sớm (ví dụ `-SystemOnly` + `-SkipSystem`).
  - `2`: thiếu/sai `setup-settings.json`.
- Reboot:
  - Chỉ hỏi khi `ChangedSomething = true`.
  - Không hỏi nếu `-NoRestart` hoặc `-NoPrompt`.
  - Plan không bao giờ reboot.

## 14. Về chạy song song

**Không có bước nào chạy song song trong pipeline hiện tại.**

Lý do thiết kế:

- Các bước phụ thuộc nhau: tuning phải xong trước khi cài app; app phải xong trước khi khôi phục Revo/model; shortcut game cần Desktop đã chuyển.
- WinGet/Store dùng chung cache và source; chạy song song dễ tranh chấp khóa.
- Một installer treo sẽ chặn cả batch; chạy tuần tự giúp `StopBatch` hoạt động đúng.
- Registry/HKCU thay đổi theo user hiện tại; chạy song song không tạo lợi ích thực tế.

Các phần "best-effort" (Wi-Fi advanced, ACL, model scan) vẫn tuần tự, chỉ khác là lỗi ở một mục không dừng toàn bộ nhóm.

Helper `WinGetProcess.ps1` là **tiến trình con** để đo timeout/exit code, không phải công việc song song.

## 15. Cấu trúc dữ liệu

| Đường dẫn | Vai trò |
| --- | --- |
| `Setup-PC.ps1` | Toàn bộ logic |
| `Setup-PC.cmd` | Launcher double-click, xin admin |
| `complete-apps.json` | Catalog 134 app |
| `setup-settings.json` | Cấu hình tuning |
| `Setup-SHA256.json` | Manifest toàn vẹn file runtime |
| `installers\` | 8 bộ cài/portable dự phòng |
| `Manifests\` | Manifest WinGet nội bộ (EVKey) |
| `Licenses\Revo\` | License Revo |
| `Tools\Build-Package.ps1` | Tạo manifest, danh mục, ZIP |
| `Docs\` | Tài liệu |
| `Logs\` | Log + report HTML từng lần chạy |
| `Downloads\CatalogCache\` | Cache gói online |
| `Backup\<stamp>\` | Backup trước thay đổi |

## 16. Lệnh thường dùng

```powershell
# Xem trước
D:\Wd\Setup\Setup-PC.cmd -Mode Plan

# Cài theo Current
D:\Wd\Setup\Setup-PC.cmd

# Chỉ tuning Windows
D:\Wd\Setup\Setup-PC.cmd -SystemOnly

# Offline nghiêm ngặt
D:\Wd\Setup\Setup-PC.cmd -Offline

# Offline nhưng bỏ qua app online
D:\Wd\Setup\Setup-PC.cmd -Offline -AllowPartialOffline

# Vài app cụ thể
D:\Wd\Setup\Setup-PC.cmd -Keys "GenOffice,3uTools"

# Đóng gói lại
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Tools\Build-Package.ps1 -Zip
```

## 17. Kiểm tra sau khi chạy

1. Mở `Logs\Setup-PC_<stamp>\` xem `report.html` của `system_*`, `apps_*`, `folders_*`, `models_*`.
2. Kiểm tra `Setup-SHA256.json` nếu nghi file bị sửa:
   ```powershell
   $m = Get-Content D:\Wd\Setup\Setup-SHA256.json -Raw | ConvertFrom-Json
   $m.Files | ForEach-Object {
     (Get-FileHash (Join-Path D:\Wd\Setup $_.File) -Algorithm SHA256).Hash -eq $_.SHA256
   }
   ```
3. Đăng xuất/đăng nhập lại sau khi chuyển Desktop/Downloads.
4. Reboot nếu có thay đổi GPU scheduling, WSL/Hyper-V hoặc hibernate.

## 18. Tài liệu liên quan

- [README.md](README.md) — cách chạy, cấu trúc, chính sách cài.
- [TINH_CHINH_WINDOWS.md](TINH_CHINH_WINDOWS.md) — chi tiết từng nhóm tinh chỉnh.
- [DANH_SACH_CAI_DAT.md](DANH_SACH_CAI_DAT.md) — danh mục app.
- [KIEM_TRA.md](KIEM_TRA.md) — lịch sử và kết quả kiểm tra.
