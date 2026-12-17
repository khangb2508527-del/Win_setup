#requires -Version 5.1
<#
.SYNOPSIS
    Build the Setup package manifest, catalog documentation and optional ZIP.

.DESCRIPTION
    - Verifies every bundled fallback file against its pinned SHA256.
    - Rebuilds Docs/DANH_SACH_CAI_DAT.md from complete-apps.json.
    - Rebuilds Setup-SHA256.json for runtime files only.
    - Optionally creates a ZIP that excludes Logs, Downloads and Backup.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Tools\Build-Package.ps1
    powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Tools\Build-Package.ps1 -Zip
#>
[CmdletBinding()]
param(
    [switch]$Zip,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Write-Utf8File {
    param([string]$Path, [string]$Content)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Path $dir -Force }
    [IO.File]::WriteAllText($Path, $Content, (New-Object Text.UTF8Encoding($false)))
}

function Get-RelativePath {
    param([string]$Base, [string]$Path)
    return $Path.Substring($Base.TrimEnd('\').Length).TrimStart('\')
}

$catalogPath = Join-Path $root 'complete-apps.json'
$settingsPath = Join-Path $root 'setup-settings.json'
foreach ($required in @($catalogPath, $settingsPath, (Join-Path $root 'Setup-PC.ps1'))) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw ('Missing runtime file: ' + $required) }
}

$catalog = Get-Content -LiteralPath $catalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
$settings = Get-Content -LiteralPath $settingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($catalog.schemaVersion -ne 1) { throw 'Unsupported complete-apps schemaVersion.' }
if ($settings.schemaVersion -ne 1 -or $settings.edition -ne 'SETUP') { throw 'Unsupported setup-settings edition.' }

$errors = New-Object System.Collections.Generic.List[string]
$seen = @{}
foreach ($app in @($catalog.apps)) {
    if ($seen.ContainsKey($app.key)) { $errors.Add('Duplicate key: ' + $app.key) }
    $seen[$app.key] = $true
    if ($app.fallback) {
        if ($app.online) { $errors.Add('Entry has online and fallback: ' + $app.key) }
        foreach ($file in @($app.fallback.files)) {
            $path = Join-Path $root ($file.path -replace '/', '\')
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $errors.Add(('Missing fallback: ' + $file.path)); continue }
            $hash = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
            if ($hash -ine $file.sha256) { $errors.Add(('SHA256 mismatch: ' + $file.path)) }
        }
    }
    if ($app.online) {
        if ($app.online.source -eq 'url') {
            if ([string]$app.online.url -notmatch '^https://') { $errors.Add('URL package is not HTTPS: ' + $app.key) }
            if ([string]$app.online.sha256 -notmatch '^[a-fA-F0-9]{64}$') { $errors.Add('URL package has no SHA256: ' + $app.key) }
        } elseif ($app.online.source -notin @('winget', 'msstore')) {
            $errors.Add('Unsupported online source: ' + $app.key)
        }
    }
}
if ($errors.Count -gt 0) {
    $errors | ForEach-Object { Write-Host ('ERROR: ' + $_) -ForegroundColor Red }
    throw ('Catalog validation failed with ' + $errors.Count + ' error(s).')
}

$total = @($catalog.apps).Count
$enabled = @($catalog.apps | Where-Object enabled)
$disabled = @($catalog.apps | Where-Object { -not $_.enabled })
$current = @($catalog.apps | Where-Object { $_.enabled -and $_.current })
$online = @($catalog.apps | Where-Object online)
$winget = @($online | Where-Object { $_.online.source -eq 'winget' })
$store = @($online | Where-Object { $_.online.source -eq 'msstore' })
$urlApps = @($online | Where-Object { $_.online.source -eq 'url' })
$fallback = @($catalog.apps | Where-Object fallback)
$neither = @($catalog.apps | Where-Object { -not $_.online -and -not $_.fallback })

function Get-RouteText {
    param($App)
    if ($App.online) {
        switch ($App.online.source) {
            'url' { return ('URL + SHA256 (`' + $App.online.fileName + '`)') }
            'winget' { return ('WinGet / `' + $App.online.id + '`') }
            'msstore' { return ('Microsoft Store / `' + $App.online.id + '`') }
            default { return [string]$App.online.source }
        }
    }
    if ($App.fallback) { return ('File kèm (' + @($App.fallback.files).Count + ' file)') }
    switch ($App.kind) {
        'windowsComponent' { return 'Windows/OEM' }
        'gameBootstrap' { return 'Launcher online' }
        'launcherGame' { return 'Launcher game' }
        default { return 'Thủ công / launcher' }
    }
}

function Format-Cell {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return ($Text -replace '\|', '\|' -replace "`r?`n", ' ').Trim()
}

$today = Get-Date -Format 'dd/MM/yyyy'
$doc = New-Object System.Text.StringBuilder
$null = $doc.AppendLine('# Danh mục ứng dụng của Setup-PC')
$null = $doc.AppendLine('')
$null = $doc.AppendLine(('Cập nhật **' + $today + '**. Số liệu lấy trực tiếp từ `complete-apps.json`.'))
$null = $doc.AppendLine('')
$null = $doc.AppendLine(('Tổng **' + $total + '** mục: **' + $enabled.Count + '** đang bật (**' + $current.Count + '** hồ sơ Current + **' + ($enabled.Count - $current.Count) + '** tùy chọn), **' + $disabled.Count + '** đang tắt.'))
$null = $doc.AppendLine('')
$null = $doc.AppendLine(('- **' + $online.Count + '** mục cài online: **' + $winget.Count + '** WinGet, **' + $store.Count + '** Microsoft Store, **' + $urlApps.Count + '** URL HTTPS ghim SHA256.'))
$null = $doc.AppendLine(('- **' + $fallback.Count + '** mục chỉ dùng bộ cài/portable dự phòng; không có gói online ổn định.'))
$null = $doc.AppendLine('- Không có mục nào vừa có gói online vừa có file dự phòng.')
$null = $doc.AppendLine('')
$null = $doc.AppendLine(('## Hồ sơ Current - ' + $current.Count + ' mục'))
$null = $doc.AppendLine('')
$null = $doc.AppendLine('| Ứng dụng | Nhóm | Nguồn / ID | Ghi chú |')
$null = $doc.AppendLine('| --- | --- | --- | --- |')
foreach ($app in @($current | Sort-Object @{ Expression = { if ($_.PSObject.Properties['order']) { [int]$_.order } else { 100 } } }, name)) {
    $null = $doc.AppendLine(('| ' + (Format-Cell $app.name) + ' | ' + (Format-Cell $app.group) + ' | ' + (Format-Cell (Get-RouteText $app)) + ' | ' + (Format-Cell $app.note) + ' |'))
}
$null = $doc.AppendLine('')
$null = $doc.AppendLine('## Mục tùy chọn đang bật (ngoài Current)')
$null = $doc.AppendLine('')
$null = $doc.AppendLine('| Ứng dụng | Nhóm | Nguồn / ID | Ghi chú |')
$null = $doc.AppendLine('| --- | --- | --- | --- |')
foreach ($app in @($enabled | Where-Object { -not $_.current } | Sort-Object name)) {
    $null = $doc.AppendLine(('| ' + (Format-Cell $app.name) + ' | ' + (Format-Cell $app.group) + ' | ' + (Format-Cell (Get-RouteText $app)) + ' | ' + (Format-Cell $app.note) + ' |'))
}
$null = $doc.AppendLine('')
$null = $doc.AppendLine('## Bộ cài/portable dự phòng')
$null = $doc.AppendLine('')
$null = $doc.AppendLine('| Ứng dụng | File | SHA256 |')
$null = $doc.AppendLine('| --- | --- | --- |')
foreach ($app in @($fallback | Sort-Object name)) {
    foreach ($file in @($app.fallback.files)) {
        $null = $doc.AppendLine(('| ' + (Format-Cell $app.name) + ' | `' + $file.path + '` | `' + $file.sha256.ToUpperInvariant() + '` |'))
    }
}
$null = $doc.AppendLine('')
$null = $doc.AppendLine('## Lệnh thường dùng')
$null = $doc.AppendLine('')
$null = $doc.AppendLine('```powershell')
$null = $doc.AppendLine('powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Plan')
$null = $doc.AppendLine('powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply')
$null = $doc.AppendLine('powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -Keys ''GenOffice,3uTools''')
$null = $doc.AppendLine('powershell -NoProfile -ExecutionPolicy Bypass -File D:\Wd\Setup\Setup-PC.ps1 -Mode Apply -Offline -AllowPartialOffline')
$null = $doc.AppendLine('```')
$null = $doc.AppendLine('')
$null = $doc.AppendLine('`-Offline` mặc định từ chối nếu lựa chọn còn app chỉ cài online. Thêm `-AllowPartialOffline` để bỏ qua rõ ràng các app đó.')
Write-Utf8File (Join-Path (Join-Path $root 'Docs') 'DANH_SACH_CAI_DAT.md') $doc.ToString()

$excludeRoots = @('Logs', 'Downloads', 'Backup')
$files = New-Object System.Collections.Generic.List[object]
$manifestSelf = Join-Path $root 'Setup-SHA256.json'
foreach ($item in @(Get-ChildItem -LiteralPath $root -Recurse -File -Force | Sort-Object FullName)) {
    $relative = Get-RelativePath $root $item.FullName
    $top = ($relative -split '\\')[0]
    if ($top -in $excludeRoots) { continue }
    if ($item.FullName -ieq $manifestSelf) { continue }
    $files.Add([pscustomobject]@{ File = $relative; Bytes = $item.Length; SHA256 = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash })
}
$manifest = [ordered]@{
    schemaVersion = 1
    Edition = 'SETUP'
    GeneratedOn = (Get-Date -Format 'yyyy-MM-dd')
    DataRoot = $root
    EntryPoint = (Join-Path $root 'Setup-PC.ps1')
    EntryPointSHA256 = (Get-FileHash -LiteralPath (Join-Path $root 'Setup-PC.ps1') -Algorithm SHA256).Hash
    FileCount = $files.Count
    Files = @($files.ToArray())
}
Write-Utf8File $manifestSelf ($manifest | ConvertTo-Json -Depth 6)

Write-Host ('Manifest: ' + $manifestSelf) -ForegroundColor Green
Write-Host ('Files: ' + $files.Count + ' | EntryPoint SHA256: ' + $manifest.EntryPointSHA256) -ForegroundColor Green

if ($Zip) {
    if (-not $OutputPath) { $OutputPath = Join-Path (Split-Path -Parent $root) 'Setup-PC.zip' }
    if (Test-Path -LiteralPath $OutputPath) { Remove-Item -LiteralPath $OutputPath -Force }
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $stream = [System.IO.File]::Open($OutputPath, [System.IO.FileMode]::CreateNew)
    $archive = New-Object System.IO.Compression.ZipArchive($stream, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        # The manifest is shipped in the ZIP but cannot hash itself, so it is
        # added after the verified file list.
        $zipRows = @($files.ToArray()) + @([pscustomobject]@{ File = 'Setup-SHA256.json' })
        foreach ($row in $zipRows) {
            $source = Join-Path $root ($row.File -replace '\\', '\')
            $entry = $archive.CreateEntry(($row.File -replace '\\', '/'), [System.IO.Compression.CompressionLevel]::Optimal)
            $entryStream = $entry.Open()
            $input = [System.IO.File]::OpenRead($source)
            try { $input.CopyTo($entryStream) } finally { $input.Dispose(); $entryStream.Dispose() }
        }
    } finally {
        $archive.Dispose()
        $stream.Dispose()
    }
    $zipSize = [math]::Round((Get-Item -LiteralPath $OutputPath).Length / 1MB, 1)
    Write-Host ('ZIP: ' + $OutputPath + ' (' + $zipSize + ' MiB)') -ForegroundColor Green
}
