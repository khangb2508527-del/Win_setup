# Danh mục ứng dụng của Setup-PC

Cập nhật **14/12/2026**. Số liệu lấy trực tiếp từ `complete-apps.json`.

Tổng **134** mục: **110** đang bật (**110** hồ sơ Current + **0** tùy chọn), **24** đang tắt.

- **113** mục cài online: **88** WinGet, **21** Microsoft Store, **4** URL HTTPS ghim SHA256.
- **8** mục chỉ dùng bộ cài/portable dự phòng; không có gói online ổn định.
- Không có mục nào vừa có gói online vừa có file dự phòng.

## Hồ sơ Current - 110 mục

| Ứng dụng | Nhóm | Nguồn / ID | Ghi chú |
| --- | --- | --- | --- |
| Microsoft.AppInstaller | Optional | WinGet / `Microsoft.AppInstaller` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.DotNet.DesktopRuntime.10 | Optional | WinGet / `Microsoft.DotNet.DesktopRuntime.10` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.DotNet.DesktopRuntime.8 | Optional | WinGet / `Microsoft.DotNet.DesktopRuntime.8` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2005.x86 | Optional | WinGet / `Microsoft.VCRedist.2005.x86` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2008.x64 | Optional | WinGet / `Microsoft.VCRedist.2008.x64` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2008.x86 | Optional | WinGet / `Microsoft.VCRedist.2008.x86` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2010.x64 | Optional | WinGet / `Microsoft.VCRedist.2010.x64` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2010.x86 | Optional | WinGet / `Microsoft.VCRedist.2010.x86` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2012.x64 | Optional | WinGet / `Microsoft.VCRedist.2012.x64` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2012.x86 | Optional | WinGet / `Microsoft.VCRedist.2012.x86` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2013.x64 | Optional | WinGet / `Microsoft.VCRedist.2013.x64` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2013.x86 | Optional | WinGet / `Microsoft.VCRedist.2013.x86` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2015+.x64 | Core | WinGet / `Microsoft.VCRedist.2015+.x64` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCRedist.2015+.x86 | Core | WinGet / `Microsoft.VCRedist.2015+.x86` | ID inherited from original scripts; availability is checked on the target PC. |
| Apple Mobile Device Support | Optional | WinGet / `Apple.AppleMobileDeviceSupport` | Đã kiểm tra ID chính xác bằng WinGet ngày 03/11/2026. |
| Rufus | Optional | WinGet / `Rufus.Rufus` | Đã kiểm tra ID chính xác bằng WinGet ngày 03/11/2026. Chỉ cài online; không còn bộ cài local. |
| Visual C++ 2005 (x64) | Optional | WinGet / `Microsoft.VCRedist.2005.x64` | Đã kiểm tra ID chính xác bằng WinGet ngày 03/11/2026. |
| 7-Zip | Core | WinGet / `7zip.7zip` | ID inherited from original scripts; availability is checked on the target PC. |
| Android Studio | Optional | WinGet / `Google.AndroidStudio` | Cài Android Studio bằng WinGet; Android SDK, bộ giả lập và gói dự án được tải khi thiết lập lần đầu. |
| Antigravity | AI | WinGet / `Google.Antigravity` | Desktop product; signing in and downloading models are separate steps. |
| Apple Devices | Windows | Microsoft Store / `9NP83LWLPZ9K` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Apple.iTunes | Optional | WinGet / `Apple.iTunes` | ID inherited from original scripts; availability is checked on the target PC. |
| AV1 Video Extension | Windows | Microsoft Store / `9MVZQVXJBQ9V` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| AVC Encoder Video Extension | Windows | Microsoft Store / `9PB0TRCNRHFX` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Bionic | AI | WinGet / `ElementLabs.Bionic` | Desktop product; signing in and downloading models are separate steps. |
| Brave.Brave | Optional | WinGet / `Brave.Brave` | ID inherited from original scripts; availability is checked on the target PC. |
| Bun | Dev | WinGet / `Oven-sh.Bun` | Ứng dụng hiện có trong registry; không chạy script tải qua Invoke-Expression. |
| ChatGPT | AI | Microsoft Store / `9PLM9XGG6VKS` | ID Store khớp bản ChatGPT đang có trên máy, được WinGet export nhận diện. Codex CLI là chương trình riêng. |
| Codex CLI | Dev | WinGet / `OpenAI.Codex` | Đây là CLI, không dùng để thay thế ứng dụng Codex Desktop hiện tại. Không tự thêm vào hồ sơ máy nếu chỉ có Desktop. |
| CrystalDewWorld.CrystalDiskInfo | Optional | WinGet / `CrystalDewWorld.CrystalDiskInfo` | ID inherited from original scripts; availability is checked on the target PC. |
| Discord | Optional | WinGet / `Discord.Discord` | Ứng dụng hiện có trong registry; đã xác minh ID và nguồn. |
| Dolby Access | Windows | Microsoft Store / `9N0866FS04W8` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| FFmpeg Shared | Optional | WinGet / `Gyan.FFmpeg.Shared` | Khớp biến thể đang cài. Các bản BtbN/Defisym ghi trong kiểm kê nhưng không tự cài chồng nhiều bản FFmpeg. |
| G-Helper (ASUS) | Hardware | WinGet / `seerge.g-helper` | Cài bằng WinGet trên mẫu ASUS FX507ZC4 đã xác minh; không dùng bộ cài local. |
| Git.Git | Dev | WinGet / `Git.Git` | ID inherited from original scripts; availability is checked on the target PC. |
| Google Chrome | Core | WinGet / `Google.Chrome` | ID inherited from original scripts; availability is checked on the target PC. |
| Guru3D.MSIAfterburner | Games | WinGet / `Guru3D.Afterburner` | Đã xác minh ID mới bằng WinGet. Nhóm Gaming không nằm trong hồ sơ cài lại mặc định. |
| Guru3D.RTSS | Games | WinGet / `Guru3D.RTSS` | ID inherited from original scripts; availability is checked on the target PC. |
| HEIF Image Extensions | Optional | Microsoft Store / `9PMMSR1CGPWG` | Verify listing and publisher in Check report. Store availability, license, and region can affect installation. |
| Hermes Desktop (Nous Research) | AI | Microsoft Store / `9PMXK8CZC7KR` | Cài bằng Microsoft Store từ liên kết chính thức của Nous Research; không dùng bộ cài local. Nhận diện cả bản bootstrapper không có mục gỡ cài trong Registry. |
| Intel Graphics Software | Hardware | Microsoft Store / `9P8K5G2MWW6Z` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Internet Download Manager (IDM) | Optional | WinGet / `Tonec.InternetDownloadManager` | Cài bằng WinGet; giấy phép IDM và tiện ích trình duyệt được thiết lập riêng. |
| KopiaUI | Optional | WinGet / `Kopia.KopiaUI` | Discovered on this machine via MachineInventory (v0.23.1). Cross-platform backup client with encryption and deduplication. Repository must be configured separately after install. |
| LLVM | Dev | WinGet / `LLVM.LLVM` | Discovered on this machine via MachineInventory (v23.1.3). Compiler infrastructure; typically needed alongside Rust or C/C++ projects. |
| LLVM MinGW (UCRT runtime) | Dev | WinGet / `MartinStorsjo.LLVM-MinGW.UCRT` | Discovered on this machine via MachineInventory (v23.1.1-20260908). LLVM-based MinGW-w64 toolchain targeting UCRT; paired with LLVM.LLVM. |
| LM Studio | AI | WinGet / `ElementLabs.LMStudio` | Cài bằng WinGet; mô hình AI được chọn và tải riêng trong LM Studio. |
| LocalSend | Core | WinGet / `LocalSend.LocalSend` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft Defender | Windows | Microsoft Store / `9P6PMZTM93LR` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Microsoft Photos | Windows | Microsoft Store / `9WZDNCRFJBH4` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Microsoft.DotNet.Native.Runtime | Optional | WinGet / `Microsoft.DotNet.Native.Runtime` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.DotNet.SDK.8 | Dev | WinGet / `Microsoft.DotNet.SDK.8` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.Edge | Optional | WinGet / `Microsoft.Edge` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.Outlook | Optional | WinGet / `Microsoft.Outlook` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.UI.Xaml.2.8 | Optional | WinGet / `Microsoft.UI.Xaml.2.8` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCLibs.14 | Optional | WinGet / `Microsoft.VCLibs.14` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VCLibs.Desktop.14 | Optional | WinGet / `Microsoft.VCLibs.Desktop.14` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.VisualStudio.2022.BuildTools | Optional | WinGet / `Microsoft.VisualStudio.2022.BuildTools` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.WindowsADK | Optional | WinGet / `Microsoft.WindowsADK` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.WindowsAppRuntime.1.8 | Optional | WinGet / `Microsoft.WindowsAppRuntime.1.8` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.WindowsAppRuntime.2 | Optional | WinGet / `Microsoft.WindowsAppRuntime.2` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.WindowsSDK.10.0.26100 | Optional | WinGet / `Microsoft.WindowsSDK.10.0.26100` | ID inherited from original scripts; availability is checked on the target PC. |
| Microsoft.WindowsTerminal | Optional | WinGet / `Microsoft.WindowsTerminal` | ID inherited from original scripts; availability is checked on the target PC. |
| MiniTool.PartitionWizard.Free | Optional | WinGet / `MiniTool.PartitionWizard.Free` | ID inherited from original scripts; availability is checked on the target PC. |
| MIXLINE | Optional | WinGet / `Logitech.MIXLINE` | ID phân biệt chữ hoa MIXLINE; đã xác minh manifest trên máy. |
| MPEG-2 Video Extension | Windows | Microsoft Store / `9N95Q1ZZPMH4` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| MyASUS | Hardware | Microsoft Store / `9N7R5S6B0ZZH` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Node.js (Current) | Dev | WinGet / `OpenJS.NodeJS` | Khớp nhánh đang cài; không đồng thời bật NodeJS.LTS. |
| Nvidia.PhysX | Games | WinGet / `Nvidia.PhysX` | ID inherited from original scripts; availability is checked on the target PC. |
| OBS Studio | Optional | WinGet / `OBSProject.OBSStudio` | Cài bằng WinGet; được bật trong danh sách cài mặc định theo yêu cầu. |
| PawnIO | Hardware | WinGet / `namazso.PawnIO` | Driver hệ thống; chọn riêng sau khi kiểm tra nhu cầu ứng dụng. Không nằm trong hồ sơ mặc định. |
| Python.Python.3.14 | Dev | WinGet / `Python.Python.3.14` | ID inherited from original scripts; availability is checked on the target PC. |
| Rclone | Optional | WinGet / `Rclone.Rclone` | Discovered on this machine via MachineInventory (v1.75.1). CLI cloud-storage sync tool (supports Google Drive, S3, OneDrive, etc.). No GUI; configure remotes after install. |
| REALiX.HWiNFO | Optional | WinGet / `REALiX.HWiNFO` | ID inherited from original scripts; availability is checked on the target PC. |
| Realtek Audio Control | Hardware | Microsoft Store / `9P2B8MCSVPLN` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| RevoUninstaller.RevoUninstallerPro | Optional | WinGet / `RevoUninstaller.RevoUninstallerPro` | ID inherited from original scripts; availability is checked on the target PC. |
| Rustup (Rust toolchain installer) | Dev | WinGet / `Rustlang.Rustup` | Discovered on this machine via MachineInventory (v1.29.1). Installs and manages Rust compiler toolchains. Does not install a specific toolchain by itself. |
| Snipping Tool | Windows | Microsoft Store / `9MZ95KL8MR0L` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Telegram.TelegramDesktop | Optional | WinGet / `Telegram.TelegramDesktop` | ID inherited from original scripts; availability is checked on the target PC. |
| UltraViewer | Optional | WinGet / `DucFabulous.UltraViewer` | Discovered on this machine via MachineInventory (v6.6.133). Remote desktop support tool, Vietnamese publisher. |
| Visual Studio Code | Dev | WinGet / `Microsoft.VisualStudioCode` | ID inherited from original scripts; availability is checked on the target PC. |
| VLC media player | Core | WinGet / `VideoLAN.VLC` | ID inherited from original scripts; availability is checked on the target PC. |
| Windows Calculator | Windows | Microsoft Store / `9WZDNCRFHVN5` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Windows Media Player | Optional | Microsoft Store / `9WZDNCRFJ3PT` | Verify listing and publisher in Check report. Store availability, license, and region can affect installation. |
| Windows Notepad | Windows | Microsoft Store / `9MSMLRH6LZF3` | Cài qua Microsoft Store bằng lệnh; cần mạng và có thể cần tài khoản hoặc driver phù hợp. |
| Windows Subsystem for Linux | Dev | WinGet / `Microsoft.WSL` | Cài nền WSL bằng WinGet; bản phân phối Linux và khởi động lại là bước riêng. |
| Zalo | Core | WinGet / `VNGCorp.Zalo` | Do not force x64. WinGet selects a compatible installer; use the official page if its manifest URL fails. |
| Zenith (Makoto Arai — benchmark) | Optional | WinGet / `MakotoArai.Zenith` | Đúng công cụ benchmark Makoto Arai hiện đang cài; không phải ứng dụng AI cùng tên. |
| Zoom.Zoom | Optional | WinGet / `Zoom.Zoom` | ID inherited from original scripts; availability is checked on the target PC. |
| Equalizer APO | Audio | File kèm (1 file) | Bộ cài đã lưu kèm Setup. Khi cài, cửa sổ Next/Install sẽ mở nếu hãng không công bố chế độ tự động; chương trình chờ và xác minh sau cài. Sau cài chọn thiết bị âm thanh trong Configurator và khởi động lại nếu yêu cầu. |
| Peace (Equalizer APO) | Audio | File kèm (1 file) | Bộ cài đã lưu kèm Setup. Khi cài, cửa sổ Next/Install sẽ mở nếu hãng không công bố chế độ tự động; chương trình chờ và xác minh sau cài. Equalizer APO được cài trước Peace. |
| 3uTools | Optional | URL + SHA256 (`3uTools_v9.13.013_Setup_x64.exe`) | Tải bản 9.13.013 từ máy chủ chính thức 3u.com, SHA256 và chữ ký đã kiểm tra; chạy /S rồi xác minh 3uTools. |
| ASUS System Control Interface 3.1.64 | Hardware | File kèm (1 file) | Bộ cài đã lưu kèm Setup. Khi cài, cửa sổ Next/Install sẽ mở nếu hãng không công bố chế độ tự động; chương trình chờ và xác minh sau cài. |
| ATK HUB | Hardware | File kèm (1 file) | Bộ cài đã lưu kèm Setup. Khi cài, cửa sổ Next/Install sẽ mở nếu hãng không công bố chế độ tự động; chương trình chờ và xác minh sau cài. |
| EternalMonitor | Hardware | URL + SHA256 (`EternalMonitor-Setup.exe`) | Tải bản phát hành GitHub v0.3.5 đã ghim SHA256 (nhà phát hành không ký file); chạy silent và xác minh EternalMonitor. |
| FiiO USB DAC Driver 6.16 | Hardware | File kèm (1 file) | Bộ cài đã lưu kèm Setup. Khi cài, cửa sổ Next/Install sẽ mở nếu hãng không công bố chế độ tự động; chương trình chờ và xác minh sau cài. |
| GenOffice (Genspark) | Office | URL + SHA256 (`GenOfficeSetup-v0.13.886-x64.exe`) | Tải bản phát hành GitHub v0.13.886 đã ghim SHA256; cài rồi xác minh GenOffice. |
| iot_driver (thiết bị ngoại vi) | Hardware | File kèm (1 file) | Bộ cài đã lưu kèm Setup. Khi cài, cửa sổ Next/Install sẽ mở nếu hãng không công bố chế độ tự động; chương trình chờ và xác minh sau cài. |
| NVIDIA App | Hardware | Microsoft Store / `XP8CLZL93F5Z4P` | Cài bằng Microsoft Store; không dùng bộ cài local. Sau khi cài, mở NVIDIA App để hoàn tất các bước hãng yêu cầu. |
| SensorOverlay (portable) | Hardware | File kèm (2 file) | Chép bản portable của chủ máy vào Programs người dùng và tạo lối tắt Start; không ghi đè cấu hình có sẵn. |
| Virtual Display Driver | Hardware | WinGet / `VirtualDrivers.Virtual-Display-Driver` | Cài bằng gói WinGet VirtualDrivers.Virtual-Display-Driver; không dùng bộ cài kèm. |
| Steam | Games | WinGet / `Valve.Steam` | Đã nhận diện trên máy này qua MachineInventory (v2.10.91.91). Chỉ cài online; không dùng bộ cài local. Cài launcher không tải thư viện game. |
| HoYoPlay (launcher Genshin) | Games | File kèm (1 file) | Bộ cài đã lưu kèm Setup. Khi cài, cửa sổ Next/Install sẽ mở nếu hãng không công bố chế độ tự động; chương trình chờ và xác minh sau cài. |
| VALORANT (Asia Pacific) | Games | WinGet / `RiotGames.Valorant.AP` | WinGet dùng vùng AP; Riot Client/Vanguard đi kèm. Chỉ cài online; không dùng bộ cài local. Cần đăng nhập, tải dữ liệu game và có thể khởi động lại. |
| RPG MAKER VX Ace RTP | Games | URL + SHA256 (`RPGVXAce_RTP.zip`) | Tải gói RTP chính thức từ rpgmakerweb.com, giải nén và chạy Setup.exe; SHA256 đã ghim. |
| Genshin Impact | Games | Launcher game | Mở HoYoPlay đã cài để đăng nhập và tải Genshin. Mở launcher không được tính là cài xong game. |
| Application Compatibility Enhancements | Windows | Windows/OEM | Thành phần tương thích Windows, phục hồi qua Windows Update. |
| Cross Device Experience Host | Windows | Windows/OEM | Thành phần Windows, khôi phục/cập nhật qua Windows Update và Microsoft Store. |
| Dolby Digital Plus Decoder OEM | Windows | Windows/OEM | Codec OEM theo máy/giấy phép; khôi phục từ MyASUS, driver âm thanh và Microsoft Store của đúng máy. |
| Microsoft Store | Windows | Windows/OEM | Ứng dụng hệ thống Windows. Nếu bị gỡ, cần phục hồi Microsoft Store theo đúng bản Windows; không kèm gói tài khoản khác. |
| Windows Web Experience Pack | Windows | Windows/OEM | Thành phần Windows, khôi phục/cập nhật qua Windows Update và Microsoft Store. |

## Mục tùy chọn đang bật (ngoài Current)

| Ứng dụng | Nhóm | Nguồn / ID | Ghi chú |
| --- | --- | --- | --- |

## Bộ cài/portable dự phòng

| Ứng dụng | File | SHA256 |
| --- | --- | --- |
| ASUS System Control Interface 3.1.64 | `installers/ASUSControl/ASUS-System-Control-Interface-3.1.64.exe` | `E87DA601DAA933E622A1BDF8E162928FE99C2A75F08125E4A5D161A5FD64A3FC` |
| ATK HUB | `installers/ATKHub/ATK-HUB-3.2.30.exe` | `4A7E9068511D8B44A7C68B525D03C9DA33555E97937B02977F3A2DBA115C163F` |
| Equalizer APO | `installers/EqualizerAPO/EqualizerAPO-1.4.2-x64.exe` | `7403BE7427BBE1936A40DDED082829B6E217FC4F5990FEE5CBA501F0AE055AFA` |
| FiiO USB DAC Driver 6.16 | `installers/FiiO/FiiO-USB-DAC-6.16.0.exe` | `3F663DD38A0F9398DA2C8332F3F01E5A0588D2A426531C0A0EC0FDFC68E55395` |
| HoYoPlay (launcher Genshin) | `installers/HoYoPlay/HoYoPlay-1.16.1.364.exe` | `358872DEF101DBC6590CFE0A1F1924CC1FB8D7B1E5AF6BEB1B70B34A29479EBD` |
| iot_driver (thiết bị ngoại vi) | `installers/IoTDriver/iot_v215.exe` | `CA8145385F781F6F27E4B890C1283783616517A494D97A23376B818B2A652477` |
| Peace (Equalizer APO) | `installers/Peace/PeaceSetup.exe` | `D007A5EFCBE361EFBE5EC88EEA8EFF6191D0188E8C7111354CBB063FBAC26F2C` |
| SensorOverlay (portable) | `installers/SensorOverlay/sensor_config.json` | `6BC4AF3E6F201ABEA8E5EBD73F2CC2E2931EF5318A883B5EDD3462137AE70FF7` |
| SensorOverlay (portable) | `installers/SensorOverlay/SensorOverlay.exe` | `11662CFC18568BD022A343CCCF6E615DE30E8D26A0B328F088A01D269201CEEE` |

## Lệnh thường dùng

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Plan
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -Keys 'GenOffice,3uTools'
powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -Offline -AllowPartialOffline
```

`-Offline` mặc định từ chối nếu lựa chọn còn app chỉ cài online. Thêm `-AllowPartialOffline` để bỏ qua rõ ràng các app đó.
