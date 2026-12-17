#requires -Version 5.1
<#
.SYNOPSIS
    One-shot Windows 11 setup for every machine.

.DESCRIPTION
    Setup-PC.ps1 is the single entry point. It keeps the original Setup-PC
    features (backup, restore point, file associations, games, virtualization,
    performance tweaks) and embeds the Setup 04/11/2026 standard: verified
    Desktop/Downloads move, Windows tuning, application catalog with SHA256
    fallback installers for apps without an online package, Revo license
    restore.

    The default mode is APPLY with a confirmation prompt. Use -Mode Plan or
    -DryRun for a read-only audit. The default application policy is ONLINE:
    winget/msstore packages and versioned HTTPS packages pinned by SHA256 are
    used for every app that has one and never fall back to a bundled installer.
    Bundled SHA256 installers are used only for apps with no stable online
    package. -Offline refuses a selection that still contains online-only apps;
    add -AllowPartialOffline to skip those apps explicitly.

.PARAMETER Mode
    Plan = read-only preview. Apply = perform changes (default).

.PARAMETER DryRun
    Alias for -Mode Plan.

.PARAMETER DataRoot
    Root for the catalog, installers, settings, Logs, Downloads, Tools and
    Backup. Default: D:\Wd\Setup.

.PARAMETER Profile
    Catalog profile: Current (default), All, Core, Hardware or Games.

.PARAMETER Keys
    Optional catalog keys to install instead of a profile.

.PARAMETER Live
    Retained for compatibility. Online sources (winget/msstore and versioned
    HTTPS packages) are now the default.

.PARAMETER Offline
    Offline-only mode: use bundled installers with SHA256 verification. The run
    fails when the selection still contains an online-only app. Use
    -AllowPartialOffline to skip those apps explicitly. Wins over -Live.

.PARAMETER AppMode
    Install (default), Update or Check. Check only resolves catalog identities.

.PARAMETER PowerPlan
    Keep (default; the Setup tuning step selects Balanced), High or Ultimate.

.PARAMETER FastStartup
    Keep only. The package never enables or disables Fast Startup; Keep
    preserves the value from the clean Windows installation.

.PARAMETER SkipWD
    Skip the WD folder structure and the Desktop/Downloads move.

.PARAMETER SkipSystem
    Skip the Setup Windows tuning step.

.PARAMETER SystemOnly
    Run only the Setup Windows tuning step.
.PARAMETER LocationOnly
    Turn Windows location on (policy, consent, Geolocation Service) and exit.
    Used by Tools\Bat_lai_GPS.cmd; it is the only implementation of that step.

.PARAMETER SkipManifestCheck
    Do not compare package files with Setup-SHA256.json at start (warning only).


.PARAMETER SkipRevo
    Skip the Revo Uninstaller license restore.

.PARAMETER NoPrompt
    Do not ask for the initial confirmation or the final reboot question.

.PARAMETER SkipApps
    Skip application installation and updates.

.PARAMETER SkipTweaks
    Skip the original Setup-PC extras (performance, lid, classic menu,
    virtualization). The Setup Windows tuning step is controlled by
    -SkipSystem.

.PARAMETER SkipDefaults
    Skip default-application and file-association work.

.PARAMETER SkipGames
    Skip game detection and shortcut creation.

.PARAMETER EnableWSL
    Enable WSL2 + VirtualMachinePlatform and set hypervisorlaunchtype auto.
    WARNING: Vanguard/Valorant may refuse to start while the hypervisor is on.

.PARAMETER ValorantSafe
    Disable Hyper-V, VirtualMachinePlatform, Windows Sandbox and WSL, and set
    hypervisorlaunchtype off. WSL2/Docker stop working until re-enabled.

.PARAMETER IncludePaidStore
    Include the paid HEVC Video Extensions from the Microsoft Store.

.PARAMETER AllowSideload
    Install HEVC .appx/.msix/.msixbundle files found in .\payload.

.PARAMETER IncludeAudioTools
    Kept for compatibility. Equalizer APO and Peace are in the Current catalog.

.PARAMETER IncludeDriverBooster
    Kept for compatibility. The catalog uses the reviewed IoT driver entry.

.PARAMETER UpgradeApps
    After installing missing apps, run a catalog Update pass.

.PARAMETER NoRestorePoint
    Do not create a System Restore checkpoint.

.PARAMETER NoRestart
    Never offer to reboot at the end.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\Setup-PC.ps1 -Mode Plan

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\Setup-PC.ps1

.EXAMPLE
    .\Setup-PC.ps1 -Profile Current

.EXAMPLE
    .\Setup-PC.ps1 -Offline -Profile Current

.EXAMPLE
    .\Setup-PC.ps1 -LegacyApps

.EXAMPLE
    .\Setup-PC.ps1 -EnableWSL -PowerPlan High

.EXAMPLE
    .\Setup-PC.ps1 -ValorantSafe -PowerPlan High

.NOTES
    - Target environment: Windows 11, PowerShell 5.1.
    - Data root: D:\Wd\Setup.
    - A payload folder next to this script can still supply offline HEVC files.
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [ValidateSet('Plan', 'Apply')][string]$Mode = 'Apply',
    [string]$DataRoot,
    [ValidateSet('Current', 'All', 'Core', 'Hardware', 'Games')][string]$Profile = 'Current',
    [string[]]$Keys = @(),
    [switch]$Live,
    [switch]$Offline,
    [switch]$AllowPartialOffline,
    [ValidateSet('Install', 'Update', 'Check')][string]$AppMode = 'Install',
    [ValidateSet('Keep', 'High', 'Ultimate')][string]$PowerPlan = 'Keep',
    [ValidateSet('Keep')][string]$FastStartup = 'Keep',
    [switch]$SkipWD,
    [switch]$SkipSystem,
    [switch]$SystemOnly,
    [switch]$LocationOnly,
    [switch]$SkipManifestCheck,
    [switch]$SkipRevo,
    [switch]$NoPrompt,
    [switch]$SkipApps,
    [switch]$SkipTweaks,
    [switch]$SkipDefaults,
    [switch]$SkipGames,
    [switch]$EnableWSL,
    [switch]$ValorantSafe,
    [switch]$IncludePaidStore,
    [switch]$AllowSideload,
    [switch]$IncludeAudioTools,
    [switch]$IncludeDriverBooster,
    [switch]$UpgradeApps,
    [switch]$NoRestorePoint,
    [switch]$NoRestart,
    [switch]$SkipAccount,
    [switch]$SkipXmlOverrides,
    [ValidateRange(1,8)][int]$MaxParallel,
    [string]$ExpectedUserSid
)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

if ($Mode -eq 'Plan') { $DryRun = $true }
if ($DryRun) { $Mode = 'Plan' }
$script:PlanOnly = [bool]$DryRun
$script:OfflineMode = [bool]$Offline
$script:OnlineMode = -not $script:OfflineMode
$script:Version = '2026.12.14-r1'

# -Keys means "just these apps": no folder move and no Windows changes.
if ($Keys.Count -gt 0 -and -not $SystemOnly) {
    $SkipWD = $true; $SkipSystem = $true; $SkipTweaks = $true
    $SkipDefaults = $true; $SkipGames = $true; $SkipAccount = $true
    $SkipXmlOverrides = $true
    if (($Keys -join ',') -notmatch 'Revo') { $SkipRevo = $true }
}

# ---------------------------------------------------------------------------
# Elevation
# ---------------------------------------------------------------------------
$script:IsAdmin = ([Security.Principal.WindowsPrincipal] `
    [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

$script:ScriptPath = $PSCommandPath
if (-not $script:ScriptPath) { $script:ScriptPath = $MyInvocation.MyCommand.Path }

$currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$script:ExpectedUserSid = if ($ExpectedUserSid) { $ExpectedUserSid } else { $currentSid }

if (-not $script:IsAdmin -and -not $script:PlanOnly) {
    Write-Host ''
    Write-Host 'Administrator rights are required. Asking for elevation...' -ForegroundColor Yellow
    $argList = New-Object System.Collections.Generic.List[string]
    $argList.Add('-NoProfile')
    $argList.Add('-ExecutionPolicy')
    $argList.Add('Bypass')
    if (-not $NoPrompt) { $argList.Add('-NoExit') }
    $argList.Add('-File')
    $argList.Add(('"{0}"' -f $script:ScriptPath))
    $argList.Add('-ExpectedUserSid')
    $argList.Add($script:ExpectedUserSid)
    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -eq 'ExpectedUserSid') { continue }
        $value = $PSBoundParameters[$key]
        if ($value -is [switch]) {
            if ($value.IsPresent) { $argList.Add("-$key") }
        } else {
            $text = if ($value -is [array]) {
                (@($value) | ForEach-Object { [string]$_ }) -join ','
            } else {
                [string]$value
            }
            # Quote values that contain spaces (for example -DataRoot). The
            # escaping matches Windows CommandLineToArgvW rules.
            $text = [regex]::Replace($text, '(\\*)"', '$1$1\"')
            $text = [regex]::Replace($text, '(\\+)$', '$1$1')
            $argList.Add("-$key")
            $argList.Add(('"{0}"' -f $text))
        }
    }
    try {
        Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
            -Verb RunAs -ArgumentList $argList.ToArray() | Out-Null
    } catch {
        Write-Host 'Elevation was cancelled or failed.' -ForegroundColor Red
    }
    exit
}

if (-not $script:IsAdmin -and $script:PlanOnly) {
    Write-Host 'NOTE: Plan mode without admin. Some checks may be incomplete.' -ForegroundColor Yellow
}

# ---------------------------------------------------------------------------
# Paths and run state
# ---------------------------------------------------------------------------
$script:RunStamp = Get-Date -Format 'yyyyMMdd_HHmmss'

if ($DataRoot) {
    $script:DataRoot = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($DataRoot))
} else {
    # Data travels with the script, so an extracted copy never reads another copy on D:.
    $script:DataRoot = $PSScriptRoot
}

$script:LogDir = Join-Path $script:DataRoot 'Logs'
$script:DownloadDir = Join-Path $script:DataRoot 'Downloads'
$script:ToolsDir = Join-Path $script:DataRoot 'Tools'
$script:BackupRoot = Join-Path (Join-Path $script:DataRoot 'Backup') $script:RunStamp
$script:PayloadDir = Join-Path $PSScriptRoot 'payload'
$script:RunLogRoot = Join-Path $script:LogDir ('Setup-PC_' + $script:RunStamp)
$script:LogFile = Join-Path $script:LogDir ("Setup-PC_{0}_{1}.log" -f $script:RunStamp, $PID)
$script:TranscriptFile = Join-Path $script:LogDir ("Setup-PC_{0}_{1}_transcript.log" -f $script:RunStamp, $PID)
$script:AppCacheDir = Join-Path $script:DownloadDir 'CatalogCache'
$script:AppsLockPath = Join-Path $script:ToolsDir '.apps.lock'
$script:RevoLicensePath = Join-Path (Join-Path $script:DataRoot 'Licenses\Revo') 'revouninstallerpro5.lic'

$script:CatalogPath = Join-Path $script:DataRoot 'complete-apps.json'
$script:SettingsPath = Join-Path $script:DataRoot 'setup-settings.json'
$script:Settings = $null
if (-not (Test-Path -LiteralPath $script:SettingsPath -PathType Leaf)) {
    Write-Host ('Missing required settings file: ' + $script:SettingsPath) -ForegroundColor Red
    Write-Host 'Refusing to run with silent defaults; restore setup-settings.json and retry.' -ForegroundColor Red
    exit 2
}
try {
    $script:Settings = Get-Content -LiteralPath $script:SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
    Write-Host ('Cannot parse ' + $script:SettingsPath + ': ' + $_.Exception.Message) -ForegroundColor Red
    Write-Host 'Refusing to run with silent defaults; fix the JSON file and retry.' -ForegroundColor Red
    exit 2
}
if ($null -eq $script:Settings -or $script:Settings.schemaVersion -ne 1 -or $script:Settings.edition -ne 'SETUP') {
    Write-Host ('Unsupported settings file: ' + $script:SettingsPath + ' (require schemaVersion 1 and edition SETUP).') -ForegroundColor Red
    exit 2
}

function Get-SettingValue {
    param([string]$Path, $Default)
    $cur = $script:Settings
    foreach ($part in $Path.Split('.')) {
        if ($null -eq $cur -or -not $cur.PSObject.Properties[$part]) { return $Default }
        $cur = $cur.$part
    }
    if ($null -eq $cur) { return $Default }
    return $cur
}

$script:WdRoot = if ($script:Settings.wdRoot) { [string]$script:Settings.wdRoot } else { 'D:\\Wd' }
# The data drive is required. If it is missing, not formatted, or not a fixed
# internal disk, stop before any task runs. There is no fallback to C:.
$script:WdRootDrive = [IO.Path]::GetPathRoot($script:WdRoot)
$script:WdDriveOk = $false
if ($script:WdRootDrive -and (Test-Path -LiteralPath $script:WdRootDrive -PathType Container)) {
    $script:WdDriveOk = $true
    $wdDriveId = $script:WdRootDrive.TrimEnd('\')
    if ($wdDriveId -match '^[A-Za-z]:$') {
        try {
            $wdDisk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $wdDriveId) -ErrorAction Stop
            if ($wdDisk -and $wdDisk.DriveType -ne 3) { $script:WdDriveOk = $false }
        } catch { }
    }
}
if (-not $script:WdDriveOk) {
    Write-Host ('LỖI: không tìm thấy ổ dữ liệu ' + $script:WdRootDrive + ' (chưa có, chưa format, hoặc không phải ổ cố định trong máy).') -ForegroundColor Red
    Write-Host 'Không có tác vụ nào được chạy. Gắn hoặc format ổ rồi chạy lại.' -ForegroundColor Red
    exit 3
}

# One table for every power value; all power steps read from here.
$script:PowerPolicy = [pscustomobject]@{
    DisplayMinutes = 30   # screen off
    SleepMinutes   = 0    # 0 = never
    CpuMinPercent  = 5
    CpuMaxPercent  = 100
    PowerButton    = 2    # 2 = hibernate
    LidAc          = 0    # 0 = do nothing
    LidDc          = 0    # 0 = do nothing
}
$script:WinGetHelperPath = Join-Path $script:ToolsDir 'WinGetProcess.ps1'

$script:Issues = New-Object System.Collections.Generic.List[string]
$script:ManualActions = New-Object System.Collections.Generic.List[string]
$script:Winget = $null
$script:HasCurl = $false
$script:InstalledPrograms = $null
$script:WingetInstalledCache = @{}
$script:ChangedSomething = $false
$script:GHelperWasRunning = $false
$script:EVKeyWasRunning = $false
$script:GHelperUpdated = $false
$script:EVKeyUpdated = $false
$script:StepRows = New-Object System.Collections.Generic.List[object]
$script:AppRows = New-Object System.Collections.Generic.List[object]
$script:ReportDirs = New-Object System.Collections.Generic.List[string]
$script:ExitCode = 0

function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'FAIL', 'SKIP', 'STEP')]
        [string]$Level = 'INFO'
    )
    $line = '[{0}] {1,-5} {2}' -f (Get-Date -Format 'HH:mm:ss'), $Level, $Message
    $color = 'Gray'
    switch ($Level) {
        'OK'   { $color = 'Green' }
        'WARN' { $color = 'Yellow' }
        'FAIL' { $color = 'Red' }
        'SKIP' { $color = 'DarkGray' }
        'STEP' { $color = 'Cyan' }
        'INFO' { $color = 'Gray' }
    }
    Write-Host $line -ForegroundColor $color
    if ($script:LogFile -and (Test-Path -LiteralPath $script:LogDir)) {
        Add-Content -LiteralPath $script:LogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
    }
}

function Write-Section {
    param([Parameter(Mandatory = $true)][string]$Title)
    Write-Host ''
    Write-Host ('=' * 78) -ForegroundColor DarkCyan
    Write-Host ('  ' + $Title) -ForegroundColor Cyan
    Write-Host ('=' * 78) -ForegroundColor DarkCyan
    Write-Log $Title 'STEP'
}

function Add-Issue {
    param([Parameter(Mandatory = $true)][string]$Text)
    if (-not $script:Issues.Contains($Text)) {
        $script:Issues.Add($Text) | Out-Null
    }
    Write-Log $Text 'WARN'
}

function Add-Manual {
    param([Parameter(Mandatory = $true)][string]$Text)
    if (-not $script:ManualActions.Contains($Text)) {
        $script:ManualActions.Add($Text) | Out-Null
    }
}

function Test-PathSafe {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    return (Test-Path -LiteralPath $Path -ErrorAction SilentlyContinue)
}

function Set-RegValue {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)]$Value,
        [ValidateSet('String', 'ExpandString', 'DWord', 'QWord', 'Binary', 'MultiString')]
        [string]$Type = 'DWord'
    )
    if ($DryRun) {
        Write-Log ("DRYRUN registry {0} :: {1} = {2} ({3})" -f $Path, $Name, $Value, $Type) 'INFO'
        return
    }
    if (-not (Test-Path -LiteralPath $Path)) {
        try {
            New-Item -Path $Path -Force | Out-Null
        } catch {
            Add-Issue ("Could not create registry key {0}: {1}" -f $Path, $_.Exception.Message)
            return
        }
    }
    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
        $exists = $key -and ($Name -in @($key.GetValueNames()))
        $previous = if ($exists) { $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { $null }
        # A DWORD of 0xFFFFFFFF reads back as -1, so compare the 32 bits.
        $same = $exists -and $(if ($Type -eq 'DWord') { ([long]$previous -band 4294967295L) -eq ([long]$Value -band 4294967295L) } else { [string]$previous -ceq [string]$Value })
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
        if (-not $same) {
            $script:ChangedSomething = $true
        }
    } catch {
        Add-Issue ("Could not write registry {0} :: {1}: {2}" -f $Path, $Name, $_.Exception.Message)
    }
}

function Get-RegValue {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        $Default = $null
    )
    if (-not (Test-Path -LiteralPath $Path)) { return $Default }
    $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $item) { return $Default }
    return $item.$Name
}

function Test-CommandExists {
    param([Parameter(Mandatory = $true)][string]$Name)
    return [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}



# ---------------------------------------------------------------------------
# Download and install helpers
# ---------------------------------------------------------------------------
function Invoke-Download {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$OutFile,
        [string]$Sha256,
        [int]$Retries = 3,
        [switch]$Optional
    )
    if ($DryRun) {
        Write-Log ("DRYRUN download {0} -> {1}" -f $Url, $OutFile) 'INFO'
        return $true
    }
    $dir = Split-Path -Parent $OutFile
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    if (Test-Path -LiteralPath $OutFile) {
        $existing = Get-Item -LiteralPath $OutFile
        if ($existing.Length -gt 1024) {
            if ($Sha256) {
                $currentHash = (Get-FileHash -LiteralPath $OutFile -Algorithm SHA256).Hash
                if ($currentHash -eq $Sha256.ToUpperInvariant()) {
                    Write-Log ("Already downloaded (hash OK): {0}" -f $OutFile) 'SKIP'
                    return $true
                }
            } else {
                Write-Log ("Already downloaded: {0}" -f $OutFile) 'SKIP'
                return $true
            }
        }
    }

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    } catch { }

    for ($attempt = 1; $attempt -le $Retries; $attempt++) {
        try {
            Write-Log ("Downloading ({0}/{1}): {2}" -f $attempt, $Retries, $Url) 'INFO'
            if (Test-Path -LiteralPath $OutFile) {
                Remove-Item -LiteralPath $OutFile -Force -ErrorAction SilentlyContinue
            }
            Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing `
                -Headers @{ 'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Setup-PC/1.0' } `
                -TimeoutSec 900 -ErrorAction Stop
            if (-not (Test-Path -LiteralPath $OutFile)) { throw 'File was not created.' }
            if ((Get-Item -LiteralPath $OutFile).Length -lt 1024) { throw 'File is too small.' }
            if ($Sha256) {
                $hash = (Get-FileHash -LiteralPath $OutFile -Algorithm SHA256).Hash
                if ($hash -ne $Sha256.ToUpperInvariant()) {
                    Remove-Item -LiteralPath $OutFile -Force -ErrorAction SilentlyContinue
                    throw ("SHA256 mismatch. Expected {0}, got {1}." -f $Sha256.ToUpperInvariant(), $hash)
                }
            }
            Write-Log ("Downloaded: {0}" -f $OutFile) 'OK'
            return $true
        } catch {
            Write-Log ("Download attempt failed: {0}" -f $_.Exception.Message) 'WARN'
            if (Test-Path -LiteralPath $OutFile) {
                Remove-Item -LiteralPath $OutFile -Force -ErrorAction SilentlyContinue
            }
        }

        if ($script:HasCurl -and $attempt -eq $Retries) {
            try {
                Write-Log 'Trying curl.exe as a fallback...' 'INFO'
                & curl.exe -L --fail --retry 2 --connect-timeout 30 --max-time 900 `
                    -A 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Setup-PC/1.0' `
                    -o $OutFile $Url 2>$null | Out-Null
                if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $OutFile) -and
                    (Get-Item -LiteralPath $OutFile).Length -gt 1024) {
                    if ($Sha256) {
                        $hash = (Get-FileHash -LiteralPath $OutFile -Algorithm SHA256).Hash
                        if ($hash -ne $Sha256.ToUpperInvariant()) {
                            Remove-Item -LiteralPath $OutFile -Force -ErrorAction SilentlyContinue
                            throw ("SHA256 mismatch after curl. Got {0}." -f $hash)
                        }
                    }
                    Write-Log ("Downloaded with curl: {0}" -f $OutFile) 'OK'
                    return $true
                }
            } catch {
                Write-Log ("curl fallback failed: {0}" -f $_.Exception.Message) 'WARN'
            }
        }
        Start-Sleep -Seconds (2 * $attempt)
    }

    if (-not $Optional) {
        Add-Issue ("Download failed: {0}" -f $Url)
    }
    return $false
}

function Get-GitHubLatest {
    param([Parameter(Mandatory = $true)][string]$Repo)
    try {
        $headers = @{
            'User-Agent' = 'Setup-PC/1.0'
            'Accept'     = 'application/vnd.github+json'
        }
        return Invoke-RestMethod -Uri ("https://api.github.com/repos/{0}/releases/latest" -f $Repo) `
            -Headers $headers -TimeoutSec 60 -ErrorAction Stop
    } catch {
        Write-Log ("GitHub API failed for {0}: {1}" -f $Repo, $_.Exception.Message) 'WARN'
        return $null
    }
}

function Invoke-Installer {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string]$Arguments = '',
        [Parameter(Mandatory = $true)][string]$Name,
        [int[]]$ValidExitCodes = @(0, 1641, 3010)
    )
    if (-not (Test-Path -LiteralPath $FilePath)) {
        if ($DryRun) {
            Write-Log ("DRYRUN would run installer {0} {1}" -f $FilePath, $Arguments) 'INFO'
            return $true
        }
        Add-Issue ("Installer not found: {0}" -f $FilePath)
        return $false
    }
    if ($DryRun) {
        Write-Log ("DRYRUN run installer {0} {1}" -f $FilePath, $Arguments) 'INFO'
        return $true
    }
    Write-Log ("Running installer: {0} {1}" -f $FilePath, $Arguments) 'STEP'
    try {
        if ([string]::IsNullOrWhiteSpace($Arguments)) {
            $process = Start-Process -FilePath $FilePath -Wait -PassThru -ErrorAction Stop
        } else {
            $process = Start-Process -FilePath $FilePath -ArgumentList $Arguments -Wait -PassThru -ErrorAction Stop
        }
        $code = $process.ExitCode
        if ($ValidExitCodes -contains $code) {
            Write-Log ("{0} finished with exit code {1}." -f $Name, $code) 'OK'
            $script:ChangedSomething = $true
            return $true
        }
        Add-Issue ("{0} finished with exit code {1}." -f $Name, $code)
        return $false
    } catch {
        Add-Issue ("{0} failed to start: {1}" -f $Name, $_.Exception.Message)
        return $false
    }
}

function Install-GitHubInstaller {
    param(
        [Parameter(Mandatory = $true)][string]$Repo,
        [Parameter(Mandatory = $true)][string]$AssetPattern,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$SilentArgs = '/S',
        [string]$FallbackUrl = '',
        [string]$ExpectedHash = ''
    )
    $release = Get-GitHubLatest -Repo $Repo
    $url = $FallbackUrl
    $hash = $ExpectedHash
    $fileName = ''
    if ($release -and $release.assets) {
        $asset = $release.assets | Where-Object { $_.name -match $AssetPattern } | Select-Object -First 1
        if ($asset) {
            $url = $asset.browser_download_url
            $fileName = $asset.name
            if ($asset.digest -and $asset.digest -match '^sha256:([0-9a-fA-F]+)$') {
                $hash = $Matches[1]
            }
        }
    }
    if (-not $url) {
        Add-Issue ("No download URL found for {0}." -f $Name)
        return $false
    }
    if (-not $fileName) {
        try { $fileName = [IO.Path]::GetFileName(([uri]$url).AbsolutePath) } catch { $fileName = ($Name -replace '[^A-Za-z0-9._-]', '_') + '.exe' }
    }
    $dest = Join-Path $script:DownloadDir $fileName
    if (-not (Invoke-Download -Url $url -OutFile $dest -Sha256 $hash -Optional)) {
        Add-Issue ("Could not download {0}." -f $Name)
        return $false
    }
    return (Invoke-Installer -FilePath $dest -Arguments $SilentArgs -Name $Name)
}

function Get-InstalledPrograms {
    if ($null -ne $script:InstalledPrograms) { return $script:InstalledPrograms }
    $uninstallPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($path in $uninstallPaths) {
        try {
            Get-ItemProperty -Path $path -ErrorAction SilentlyContinue |
                Where-Object { $_.DisplayName } |
                ForEach-Object { $list.Add($_) }
        } catch { }
    }
    $script:InstalledPrograms = $list
    return $list
}

function Test-InstalledByName {
    param([Parameter(Mandatory = $true)][string]$Pattern)
    $found = Get-InstalledPrograms | Where-Object { $_.DisplayName -match $Pattern } | Select-Object -First 1
    return [bool]$found
}

function Get-InstalledVersionByName {
    param([Parameter(Mandatory = $true)][string]$Pattern)
    $found = Get-InstalledPrograms | Where-Object { $_.DisplayName -match $Pattern } | Select-Object -First 1
    if ($found) { return [string]$found.DisplayVersion }
    return ''
}

function Test-InstalledWinget {
    param([Parameter(Mandatory = $true)][string]$Id)
    if ($script:WingetInstalledCache.ContainsKey($Id)) {
        return $script:WingetInstalledCache[$Id]
    }
    if (-not $script:Winget) {
        $script:WingetInstalledCache[$Id] = $false
        return $false
    }
    $output = & $script:Winget list --id $Id --exact --accept-source-agreements `
        --disable-interactivity 2>$null
    $ok = ($LASTEXITCODE -eq 0) -and (($output -join "`n") -match [regex]::Escape($Id))
    $script:WingetInstalledCache[$Id] = $ok
    return $ok
}

function Install-WingetPackage {
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$Source = 'winget',
        [string]$Detect = '',
        [string]$Command = '',
        [switch]$Optional,
        [switch]$ForceUpgrade
    )
    if (-not $script:Winget) {
        Add-Issue ("winget is unavailable; cannot install {0}." -f $Name)
        return $false
    }

    $installed = Test-InstalledWinget -Id $Id
    if (-not $installed -and $Detect) {
        $installed = Test-InstalledByName -Pattern $Detect
    }
    if (-not $installed -and $Command) {
        $installed = Test-CommandExists -Name $Command
    }

    if ($installed -and -not ($UpgradeApps -or $ForceUpgrade)) {
        Write-Log ("{0} is already installed ({1})." -f $Name, $Id) 'SKIP'
        return $true
    }

    if ($DryRun) {
        if ($installed) {
            Write-Log ("DRYRUN winget upgrade {0}" -f $Id) 'INFO'
        } else {
            Write-Log ("DRYRUN winget install {0} ({1})" -f $Id, $Name) 'INFO'
        }
        return $true
    }

    $common = @(
        '--id', $Id, '--exact', '--source', $Source,
        '--accept-package-agreements', '--accept-source-agreements',
        '--disable-interactivity'
    )
    $action = if ($installed) { 'upgrade' } else { 'install' }
    $arguments = @($action) + $common
    if ($Source -eq 'winget') { $arguments += '--silent' }

    Write-Log ("winget {0}: {1} ({2})" -f $action, $Name, $Id) 'STEP'
    $output = & $script:Winget @arguments 2>&1
    $code = $LASTEXITCODE
    foreach ($line in $output) { Write-Log ("  {0}" -f $line) 'INFO' }

    if ($code -ne 0 -and $Source -eq 'winget') {
        Write-Log 'Retrying without --silent...' 'WARN'
        $arguments = @($action) + $common
        $output = & $script:Winget @arguments 2>&1
        $code = $LASTEXITCODE
        foreach ($line in $output) { Write-Log ("  {0}" -f $line) 'INFO' }
    }

    if ($code -eq 0 -or $code -eq 3010 -or $code -eq 1641) {
        Write-Log ("{0} {1} completed." -f $Name, $action) 'OK'
        $script:ChangedSomething = $true
        $script:WingetInstalledCache.Remove($Id)
        return $true
    }

    $message = ("{0} ({1}) failed with winget exit code {2}." -f $Name, $Id, $code)
    if ($Optional) {
        Write-Log $message 'WARN'
    } else {
        Add-Issue $message
    }
    if ($Source -eq 'msstore') {
        Add-Manual ("Open Microsoft Store and install {0}: ms-windows-store://pdp/?ProductId={1}" -f $Name, $Id)
    }
    return $false
}

function New-Shortcut {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [string]$Arguments = '',
        [string]$WorkingDirectory = '',
        [string]$IconLocation = '',
        [string]$Description = ''
    )
    if ($DryRun) {
        Write-Log ("DRYRUN shortcut {0} -> {1} {2}" -f $Path, $TargetPath, $Arguments) 'INFO'
        return
    }
    $parent = Split-Path -Parent $Path
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    try {
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($Path)
        $shortcut.TargetPath = $TargetPath
        if ($Arguments) { $shortcut.Arguments = $Arguments }
        if ($WorkingDirectory) { $shortcut.WorkingDirectory = $WorkingDirectory }
        if ($IconLocation) { $shortcut.IconLocation = $IconLocation }
        if ($Description) { $shortcut.Description = $Description }
        $shortcut.Save()
        [void][Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
        Write-Log ("Shortcut created: {0}" -f $Path) 'OK'
        $script:ChangedSomething = $true
    } catch {
        Add-Issue ("Could not create shortcut {0}: {1}" -f $Path, $_.Exception.Message)
    }
}

function Backup-File {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    if ($DryRun) {
        Write-Log ("DRYRUN backup file {0}" -f $Path) 'INFO'
        return $true
    }
    try {
        $parent = Split-Path -Parent $Destination
        if ($parent) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        Copy-Item -LiteralPath $Path -Destination $Destination -Force -ErrorAction Stop
        Write-Log ("Backed up: {0}" -f $Path) 'OK'
        return $true
    } catch {
        Add-Issue ("Backup failed for {0}: {1}" -f $Path, $_.Exception.Message)
        return $false
    }
}

function Backup-FolderContents {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    if ($DryRun) {
        Write-Log ("DRYRUN backup folder {0}" -f $Path) 'INFO'
        return $true
    }
    try {
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
        Copy-Item -Path (Join-Path $Path '*') -Destination $Destination -Recurse -Force -ErrorAction Stop
        Write-Log ("Backed up folder: {0}" -f $Path) 'OK'
        return $true
    } catch {
        Add-Issue ("Folder backup failed for {0}: {1}" -f $Path, $_.Exception.Message)
        return $false
    }
}

function Backup-RegistryKey {
    param(
        [Parameter(Mandatory = $true)][string]$RegistryPath,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    if (-not $DryRun) {
        $testPath = $RegistryPath
        if ($testPath -match '^HKCU\\') { $testPath = 'HKCU:\' + $testPath.Substring(5) }
        if (-not (Test-Path -LiteralPath $testPath)) { return $false }
    }
    if ($DryRun) {
        Write-Log ("DRYRUN export registry {0}" -f $RegistryPath) 'INFO'
        return $true
    }
    try {
        $parent = Split-Path -Parent $Destination
        if ($parent) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        & reg.exe export $RegistryPath $Destination /y 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Log ("Exported registry: {0}" -f $RegistryPath) 'OK'
            return $true
        }
    } catch { }
    Write-Log ("Registry export skipped: {0}" -f $RegistryPath) 'WARN'
    return $false
}

function Stop-AppGracefully {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [int]$TimeoutSeconds = 5
    )
    if ($DryRun) {
        Write-Log ("DRYRUN would close {0} if it is running." -f $Name) 'INFO'
        return $false
    }
    $processes = Get-Process -Name $Name -ErrorAction SilentlyContinue
    if (-not $processes) { return $false }
    foreach ($process in $processes) {
        try { $process.CloseMainWindow() | Out-Null } catch { }
    }
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $still = Get-Process -Name $Name -ErrorAction SilentlyContinue
        if (-not $still) { return $true }
        Start-Sleep -Milliseconds 500
    }
    Get-Process -Name $Name -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    return $true
}

function Get-ProcessExecutablePath {
    param([Parameter(Mandatory = $true)][string]$Name)
    try {
        $process = Get-CimInstance Win32_Process -Filter ("Name='{0}.exe'" -f $Name) -ErrorAction Stop | Select-Object -First 1
        if ($process -and $process.ExecutablePath) { return $process.ExecutablePath }
    } catch { }
    $process = Get-Process -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($process -and $process.Path) { return $process.Path }
    return ''
}


# ---------------------------------------------------------------------------
# Backup, restore and custom applications
# ---------------------------------------------------------------------------
$script:GHelperUpdated = $false
$script:EVKeyUpdated = $false

function Test-NewerVersion {
    param([string]$Installed, [string]$Latest)
    if ([string]::IsNullOrWhiteSpace($Installed)) { return $true }
    if ([string]::IsNullOrWhiteSpace($Latest)) { return $false }
    try {
        $left = [version](($Installed -replace '[^0-9\.].*$', '').Trim('.'))
        $right = [version](($Latest -replace '[^0-9\.].*$', '').Trim('.'))
        return ($left -lt $right)
    } catch {
        return ($Installed -ne $Latest)
    }
}

function Get-PayloadFile {
    param([Parameter(Mandatory = $true)][string]$Pattern)
    if (-not (Test-Path -LiteralPath $script:PayloadDir)) { return $null }
    return Get-ChildItem -LiteralPath $script:PayloadDir -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match $Pattern } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
}

function Invoke-PayloadInstaller {
    param(
        [Parameter(Mandatory = $true)][string]$Pattern,
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$Arguments = '/S'
    )
    $file = Get-PayloadFile -Pattern $Pattern
    if (-not $file) { return $false }
    Write-Log ("Using payload installer: {0}" -f $file.FullName) 'INFO'
    return (Invoke-Installer -FilePath $file.FullName -Arguments $Arguments -Name $Name)
}

function Get-EVKeyDirectories {
    $dirs = New-Object 'System.Collections.Generic.List[string]'
    $running = Get-ProcessExecutablePath -Name 'EVKey64'
    if ($running -and (Test-Path -LiteralPath $running -PathType Leaf)) {
        $dirs.Add((Split-Path -Parent $running))
    }
    $link = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\EVKey64.exe'
    if (Test-Path -LiteralPath $link -PathType Leaf) {
        try {
            $item = Get-Item -LiteralPath $link -Force -ErrorAction Stop
            $target = $item.Target
            if ($target -is [array]) { $target = @($target)[0] }
            if ($target) {
                $target = [string]$target
                if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path (Split-Path -Parent $link) $target }
                if (Test-Path -LiteralPath $target -PathType Leaf) { $dirs.Add((Split-Path -Parent $target)) }
            }
        } catch { }
    }
    $packageRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path -LiteralPath $packageRoot) {
        foreach ($packageDir in @(Get-ChildItem -LiteralPath $packageRoot -Directory -Filter 'lamquangminh.EVKey_*' -ErrorAction SilentlyContinue)) {
            $exe = @(Get-ChildItem -LiteralPath $packageDir.FullName -Recurse -File -Filter 'EVKey64.exe' -ErrorAction SilentlyContinue | Select-Object -First 1)
            if ($exe.Count -gt 0) { $dirs.Add($exe[0].DirectoryName) }
        }
    }
    $task = Get-ScheduledTask -TaskName 'EVKey - Vietnamese Keyboard' -ErrorAction SilentlyContinue
    if ($task) {
        foreach ($taskAction in @($task.Actions)) {
            $execute = [string]$taskAction.Execute
            if ([string]::IsNullOrWhiteSpace($execute)) { continue }
            $execute = [Environment]::ExpandEnvironmentVariables($execute.Trim().Trim('"'))
            if (Test-Path -LiteralPath $execute -PathType Leaf) {
                $dirs.Add((Split-Path -Parent $execute))
            }
        }
    }
    foreach ($legacy in @((Join-Path $script:WdRoot '02-Software\Auto_Run\EVKey'), (Join-Path $env:LOCALAPPDATA 'Programs\Setup Apps\EVKey'))) {
        if (Test-Path -LiteralPath $legacy) { $dirs.Add($legacy) }
    }
    $unique = New-Object 'System.Collections.Generic.List[string]'
    foreach ($dir in $dirs) {
        $full = [IO.Path]::GetFullPath($dir).TrimEnd('\')
        if (@($unique | Where-Object { $_ -ieq $full }).Count -eq 0) { $unique.Add($full) }
    }
    return @($unique)
}

function Get-EVKeyWingetDirectory {
    $candidates = New-Object 'System.Collections.Generic.List[string]'
    $link = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\EVKey64.exe'
    if (Test-Path -LiteralPath $link -PathType Leaf) {
        try {
            $item = Get-Item -LiteralPath $link -Force -ErrorAction Stop
            $target = $item.Target
            if ($target -is [array]) { $target = @($target)[0] }
            if ($target) {
                $target = [string]$target
                if (-not [IO.Path]::IsPathRooted($target)) { $target = Join-Path (Split-Path -Parent $link) $target }
                if (Test-Path -LiteralPath $target -PathType Leaf) { $candidates.Add((Split-Path -Parent $target)) }
            }
        } catch { }
    }
    $packageRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path -LiteralPath $packageRoot) {
        foreach ($packageDir in @(Get-ChildItem -LiteralPath $packageRoot -Directory -Filter 'lamquangminh.EVKey_*' -ErrorAction SilentlyContinue)) {
            $exe = @(Get-ChildItem -LiteralPath $packageDir.FullName -Recurse -File -Filter 'EVKey64.exe' -ErrorAction SilentlyContinue | Select-Object -First 1)
            if ($exe.Count -gt 0) { $candidates.Add($exe[0].DirectoryName) }
        }
    }
    if ($candidates.Count -eq 0) { return '' }
    return $candidates[0]
}

function Set-EVKeyStartupTask {
    param([Parameter(Mandatory = $true)][string]$ExePath)
    if ($DryRun) {
        Write-Log ("DRYRUN update EVKey logon task to {0}" -f $ExePath) 'INFO'
        return
    }
    $taskName = 'EVKey - Vietnamese Keyboard'
    try {
        $workingDirectory = Split-Path -Parent $ExePath
        $existing = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        if ($existing) {
            [xml]$taskXml = Export-ScheduledTask -TaskName $taskName -ErrorAction Stop
            $ns = New-Object System.Xml.XmlNamespaceManager($taskXml.NameTable)
            $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
            $exec = $taskXml.SelectSingleNode('//t:Actions/t:Exec', $ns)
            if (-not $exec) { throw 'The EVKey task has no Exec action.' }
            $exec.Command = '"' + $ExePath + '"'
            $exec.Arguments = '-ft'
            $workingNode = $exec.SelectSingleNode('t:WorkingDirectory', $ns)
            if (-not $workingNode) {
                $workingNode = $taskXml.CreateElement('WorkingDirectory', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
                $null = $exec.AppendChild($workingNode)
            }
            $workingNode.InnerText = $workingDirectory
            # Update UserId to SID
            foreach ($node in @($taskXml.SelectNodes('//t:UserId', $ns))) { $node.InnerText = $sid }
            Register-ScheduledTask -TaskName $taskName -Xml $taskXml.OuterXml -Force -ErrorAction Stop | Out-Null
            Write-Log ("EVKey logon task updated: {0}" -f $ExePath) 'OK'
        } else {
            $action = New-ScheduledTaskAction -Execute $ExePath -Argument '-ft' -WorkingDirectory $workingDirectory
            # Task defaults block start on battery and kill it after 72 hours; Highest lets it type into admin windows.
            $trigger = New-ScheduledTaskTrigger -AtLogOn
            $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Highest
            $taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
            Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $taskSettings `
                -Description 'Start EVKey Vietnamese keyboard at logon.' -Force -ErrorAction Stop | Out-Null
            Write-Log ("EVKey logon task created: {0}" -f $ExePath) 'OK'
        }
    } catch {
        Add-Issue ("EVKey logon task could not be updated: {0}" -f $_.Exception.Message)
        Add-Manual ('Update the scheduled task "{0}" to run "{1}" -ft.' -f $taskName, $ExePath)
    }
}

function Test-EVKeyAutoStart {
    $task = Get-ScheduledTask -TaskName 'EVKey - Vietnamese Keyboard' -ErrorAction SilentlyContinue
    if ($task -and $task.State -ne 'Disabled') {
        foreach ($taskAction in @($task.Actions)) {
            $execute = [string]$taskAction.Execute
            if ([string]::IsNullOrWhiteSpace($execute)) { continue }
            $execute = [Environment]::ExpandEnvironmentVariables($execute.Trim().Trim('"'))
            if (Test-Path -LiteralPath $execute -PathType Leaf) { return $true }
        }
    }
    foreach ($runKey in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run')) {
        if (-not (Test-Path -LiteralPath $runKey)) { continue }
        $props = Get-ItemProperty -Path $runKey -ErrorAction SilentlyContinue
        if (-not $props) { continue }
        foreach ($prop in @($props.PSObject.Properties)) {
            if ($prop.Name -notmatch 'EVKey') { continue }
            $command = [string]$prop.Value
            if ($command -notmatch 'EVKey') { continue }
            # A Run entry is only valid when its executable still exists.
            $raw = $command
            if ($raw -match '^\s*"([^"]+)"') { $raw = $Matches[1] }
            else { $raw = ($raw -split '\s+', 2)[0] }
            $target = [Environment]::ExpandEnvironmentVariables($raw.Trim())
            if (-not [string]::IsNullOrWhiteSpace($target) -and (Test-Path -LiteralPath $target -PathType Leaf)) { return $true }
            if ($DryRun) {
                Write-Log ('DRYRUN would remove stale EVKey Run entry: {0} -> {1}' -f $prop.Name, $command) 'INFO'
                continue
            }
            try {
                Remove-ItemProperty -LiteralPath $runKey -Name $prop.Name -ErrorAction Stop
                Write-Log ('Removed stale EVKey Run entry: {0} -> {1}' -f $prop.Name, $command) 'WARN'
            } catch {
                Write-Log ('Could not remove stale EVKey Run entry {0}: {1}' -f $prop.Name, $_.Exception.Message) 'WARN'
            }
        }
    }
    foreach ($startup in @(
            (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'),
            (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Startup'))) {
        if (-not (Test-Path -LiteralPath $startup)) { continue }
        $entries = @(Get-ChildItem -LiteralPath $startup -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match 'EVKey' })
        if ($entries.Count -gt 0) { return $true }
    }
    return $false
}

function Unblock-EVKeyFiles {
    $dirs = @(Get-EVKeyDirectories)
    if ($dirs.Count -eq 0) { return }
    $blocked = New-Object 'System.Collections.Generic.List[string]'
    foreach ($dir in $dirs) {
        foreach ($file in @(Get-ChildItem -LiteralPath $dir -Recurse -File -ErrorAction SilentlyContinue)) {
            try {
                $zone = Get-Content -LiteralPath $file.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue
            } catch {
                $zone = $null
            }
            if ($zone) { $blocked.Add($file.FullName) }
        }
    }
    if ($blocked.Count -eq 0) {
        Write-Log 'EVKey files are already unblocked.' 'SKIP'
        return
    }
    if ($DryRun) {
        Write-Log ('DRYRUN remove Mark-of-the-Web from {0} EVKey file(s).' -f $blocked.Count) 'INFO'
        return
    }
    $count = 0
    foreach ($file in $blocked) {
        try {
            Unblock-File -LiteralPath $file -ErrorAction Stop
            $count++
        } catch { }
    }
    if ($count -gt 0) {
        Write-Log ('Removed Mark-of-the-Web from {0} EVKey file(s).' -f $count) 'OK'
        $script:ChangedSomething = $true
    } else {
        Write-Log 'EVKey files are already unblocked.' 'SKIP'
    }
}

function Set-EVKeyAutoUpdate {
    $dirs = @(Get-EVKeyDirectories)
    if ($dirs.Count -eq 0) { return }
    $wasRunning = [bool](Get-Process -Name 'EVKey64', 'EVKey', 'evkau' -ErrorAction SilentlyContinue)
    $restartNeeded = $wasRunning
    $changed = $false
    foreach ($dir in $dirs) {
        $setting = Join-Path $dir 'setting.tree'
        if (-not (Test-Path -LiteralPath $setting -PathType Leaf)) { continue }
        $bytes = [IO.File]::ReadAllBytes($setting)
        $encoding = New-Object System.Text.UTF8Encoding($false)
        if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
            $encoding = New-Object System.Text.UnicodeEncoding($false, $true)
        } elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
            $encoding = New-Object System.Text.UnicodeEncoding($true, $true)
        }
        $text = [IO.File]::ReadAllText($setting, $encoding)
        if ($text -notmatch '(?m)^[ \t]*AUpdate=1[ \t]*\r?$') { continue }
        if ($DryRun) {
            Write-Log ('DRYRUN disable EVKey auto-update in {0}' -f $setting) 'INFO'
            $changed = $true
            continue
        }
        if ($wasRunning) {
            Stop-AppGracefully -Name 'EVKey64' -TimeoutSeconds 5 | Out-Null
            Stop-AppGracefully -Name 'EVKey' -TimeoutSeconds 5 | Out-Null
            Stop-AppGracefully -Name 'evkau' -TimeoutSeconds 5 | Out-Null
            $wasRunning = $false
        }
        try {
            $updated = [regex]::Replace($text, '(?m)^([ \t]*AUpdate=)1(?=[ \t]*\r?$)', '${1}0')
            [IO.File]::WriteAllText($setting, $updated, $encoding)
            Write-Log ('EVKey auto-update disabled (AUpdate=0): {0}' -f $setting) 'OK'
            $changed = $true
            $script:ChangedSomething = $true
        } catch {
            Write-Log ('Could not disable EVKey auto-update: {0}' -f $_.Exception.Message) 'WARN'
        }
    }
    if (-not $changed) {
        Write-Log 'EVKey auto-update is already disabled or setting.tree was not found.' 'SKIP'
    }
    if ($restartNeeded -and -not $DryRun) {
        foreach ($dir in $dirs) {
            $exe = Join-Path $dir 'EVKey64.exe'
            if (Test-Path -LiteralPath $exe -PathType Leaf) {
                Start-Process -FilePath $exe -ArgumentList '-ft' -WorkingDirectory $dir | Out-Null
                Write-Log 'EVKey restarted.' 'OK'
                break
            }
        }
    }
}

function Invoke-Backup {
    Write-Section 'Backup'

    if (-not $DryRun) {
        try {
            New-Item -ItemType Directory -Path $script:BackupRoot -Force | Out-Null
        } catch {
            Add-Issue ("Cannot create backup folder: {0}" -f $_.Exception.Message)
        }
    }

    if (-not $NoRestorePoint -and -not $DryRun -and (Get-SettingValue 'restorePoint' $true)) {
        # A clean install usually has System Protection off, and Windows silently skips a second point within 24 hours.
        $srKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
        $frequency = Get-RegValue -Path $srKey -Name 'SystemRestorePointCreationFrequency'
        try {
            Write-Log 'Creating a System Restore checkpoint (this can take a while)...' 'STEP'
            Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction Stop
            New-ItemProperty -LiteralPath $srKey -Name 'SystemRestorePointCreationFrequency' -Value 0 -PropertyType DWord -Force | Out-Null
            $description = 'Setup-PC {0}' -f $script:RunStamp
            Checkpoint-Computer -Description $description -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
            if (-not (Get-ComputerRestorePoint -ErrorAction Stop | Where-Object { $_.Description -eq $description })) {
                throw 'Windows did not record the restore point.'
            }
            Write-Log 'Restore checkpoint created and verified.' 'OK'
        } catch {
            Write-Log ("Restore checkpoint not created: {0}" -f $_.Exception.Message) 'WARN'
            Add-Manual 'System Restore could not create a checkpoint. Check that System Protection is enabled for C:.'
        } finally {
            if ($null -eq $frequency) {
                Remove-ItemProperty -LiteralPath $srKey -Name 'SystemRestorePointCreationFrequency' -ErrorAction SilentlyContinue
            } else {
                New-ItemProperty -LiteralPath $srKey -Name 'SystemRestorePointCreationFrequency' -Value $frequency -PropertyType DWord -Force | Out-Null
            }
        }
    } elseif ($NoRestorePoint -or -not (Get-SettingValue 'restorePoint' $true)) {
        Write-Log 'Restore checkpoint skipped (disabled by -NoRestorePoint or restorePoint setting).' 'SKIP'
    }

    $ghelperRunning = Get-Process -Name 'GHelper' -ErrorAction SilentlyContinue
    $script:GHelperWasRunning = [bool]$ghelperRunning
    $ghelperData = Join-Path $env:APPDATA 'GHelper'
    $ghelperConfig = Join-Path $ghelperData 'config.json'
    if (Test-Path -LiteralPath $ghelperConfig) {
        Backup-File -Path $ghelperConfig `
            -Destination (Join-Path (Join-Path $script:BackupRoot 'GHelper') 'config.json') | Out-Null
    }
    if (Test-Path -LiteralPath $ghelperData) {
        Backup-FolderContents -Path $ghelperData -Destination (Join-Path $script:BackupRoot 'GHelper') | Out-Null
    } else {
        Write-Log 'G-Helper data folder not found; nothing to back up.' 'INFO'
    }
    if (Test-Path -LiteralPath $ghelperConfig) {
        Write-Log ("G-Helper config: {0}" -f $ghelperConfig) 'INFO'
    }

    $script:EVKeyWasRunning = [bool](Get-Process -Name 'EVKey64', 'EVKey' -ErrorAction SilentlyContinue)
    $evkeyDirs = @(Get-EVKeyDirectories)
    $evkeyNewest = $null
    foreach ($evkeyDir in $evkeyDirs) {
        $candidate = Join-Path $evkeyDir 'setting.tree'
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        $item = Get-Item -LiteralPath $candidate -ErrorAction SilentlyContinue
        if ($item -and (-not $evkeyNewest -or $item.LastWriteTimeUtc -gt $evkeyNewest.LastWriteTimeUtc)) { $evkeyNewest = $item }
    }
    if ($evkeyNewest) {
        Backup-File -Path $evkeyNewest.FullName `
            -Destination (Join-Path (Join-Path $script:BackupRoot 'EVKey') 'setting.tree') | Out-Null
        Backup-FolderContents -Path $evkeyNewest.DirectoryName -Destination (Join-Path $script:BackupRoot 'EVKey') | Out-Null
        Backup-RegistryKey -RegistryPath 'HKCU\Software\EVKey' `
            -Destination (Join-Path $script:BackupRoot 'EVKey-HKCU.reg') | Out-Null
        Write-Log ("EVKey newest setting.tree: {0}" -f $evkeyNewest.FullName) 'INFO'
    } else {
        Write-Log 'EVKey setting.tree not found; nothing to back up.' 'INFO'
    }

    if (-not $DryRun -and (Test-Path -LiteralPath (Join-Path $env:SystemDrive 'Windows\System32\config\systemprofile'))) {
        $activeScheme = (& powercfg.exe /getactivescheme 2>$null) -join ' '
        if ($activeScheme -match '([0-9a-fA-F-]{36})') {
            $schemeGuid = $Matches[1]
            $powFile = Join-Path $script:BackupRoot 'active-power-scheme.pow'
            & powercfg.exe /export $powFile $schemeGuid 2>$null | Out-Null
            if (Test-Path -LiteralPath $powFile) {
                Write-Log ("Active power scheme exported: {0}" -f $powFile) 'OK'
            }
        }
    }

    $extensionBackups = @(
        @{ Path = 'HKCU\Software\Classes\.7z'; File = 'HKCU-Classes-dot7z.reg' },
        @{ Path = 'HKCU\Software\Classes\.rar'; File = 'HKCU-Classes-dotrar.reg' },
        @{ Path = 'HKCU\Software\Classes\.zip'; File = 'HKCU-Classes-dotzip.reg' },
        @{ Path = 'HKCU\Software\Classes\7-Zip.7z'; File = 'HKCU-Classes-7Zip-7z.reg' },
        @{ Path = 'HKCU\Software\Classes\7-Zip.rar'; File = 'HKCU-Classes-7Zip-rar.reg' },
        @{ Path = 'HKCU\Software\Classes\7-Zip.zip'; File = 'HKCU-Classes-7Zip-zip.reg' },
        @{ Path = 'HKCU\Software\Classes\ASC.Sheet.12'; File = 'HKCU-Classes-ASC-Sheet.reg' },
        @{ Path = 'HKCU\Software\Classes\ASC.Show.12'; File = 'HKCU-Classes-ASC-Show.reg' },
        @{ Path = 'HKCU\Software\Classes\Word Document'; File = 'HKCU-Classes-Word-Document.reg' },
        @{ Path = 'HKCU\Software\Classes\PDF Document'; File = 'HKCU-Classes-PDF-Document.reg' },
        @{ Path = 'HKCU\Software\Classes\.docx'; File = 'HKCU-Classes-dotdocx.reg' },
        @{ Path = 'HKCU\Software\Classes\.xlsx'; File = 'HKCU-Classes-dotxlsx.reg' },
        @{ Path = 'HKCU\Software\Classes\.pptx'; File = 'HKCU-Classes-dotpptx.reg' },
        @{ Path = 'HKCU\Software\Classes\.pdf'; File = 'HKCU-Classes-dotpdf.reg' },
        @{ Path = 'HKCU\Software\Classes\.html'; File = 'HKCU-Classes-dothtml.reg' },
        @{ Path = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'; File = 'HKCU-User-Shell-Folders.reg' }
    )
    foreach ($item in $extensionBackups) {
        Backup-RegistryKey -RegistryPath $item.Path `
            -Destination (Join-Path $script:BackupRoot $item.File) | Out-Null
    }

    if ($DryRun) {
        Write-Log 'DRYRUN: backup would be written to the folder above.' 'INFO'
    }
}

function Find-LatestBackup {
    param([Parameter(Mandatory = $true)][string]$Relative)
    $current = Join-Path $script:BackupRoot $Relative
    if (Test-Path -LiteralPath $current) { return $current }
    $root = Split-Path -Parent $script:BackupRoot
    if (-not (Test-Path -LiteralPath $root)) { return $null }
    $runs = Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^\d{8}_\d{6}$' } | Sort-Object Name -Descending
    foreach ($run in @($runs)) {
        $candidate = Join-Path $run.FullName $Relative
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Restore-GHelperConfig {
    if (-not $script:GHelperUpdated) { return }
    if ($DryRun) {
        Write-Log 'DRYRUN would restore the G-Helper config.json.' 'INFO'
        return
    }
    $saved = Find-LatestBackup 'GHelper\config.json'
    if (-not $saved) {
        Write-Log 'No G-Helper config backup to restore.' 'WARN'
        return
    }
    Write-Log ('Restoring G-Helper config from ' + $saved) 'INFO'
    if ($script:GHelperWasRunning) {
        Write-Log 'Stopping G-Helper to restore its configuration...' 'INFO'
        Stop-AppGracefully -Name 'GHelper' -TimeoutSeconds 5 | Out-Null
    }
    $targetDir = Join-Path $env:APPDATA 'GHelper'
    if (-not (Test-Path -LiteralPath $targetDir)) {
        New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
    }
    Copy-Item -LiteralPath $saved -Destination (Join-Path $targetDir 'config.json') -Force
    $savedBak = Join-Path (Split-Path -Parent $saved) 'config.json.bak'
    if (Test-Path -LiteralPath $savedBak) {
        Copy-Item -LiteralPath $savedBak -Destination (Join-Path $targetDir 'config.json.bak') -Force
    }
    Write-Log 'G-Helper configuration restored.' 'OK'

    if ($script:GHelperWasRunning) {
        $exe = Get-ProcessExecutablePath -Name 'GHelper'
        if (-not $exe) {
            $entry = Get-InstalledPrograms | Where-Object { $_.DisplayName -match '^g-helper$' } | Select-Object -First 1
            if ($entry -and $entry.InstallLocation -and (Test-Path -LiteralPath $entry.InstallLocation)) {
                $exe = Get-ChildItem -LiteralPath $entry.InstallLocation -Recurse -Filter 'GHelper.exe' `
                    -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
            }
        }
        if ($exe -and (Test-Path -LiteralPath $exe)) {
            Start-Process -FilePath $exe -WorkingDirectory (Split-Path -Parent $exe) | Out-Null
            Write-Log 'G-Helper restarted.' 'OK'
        } else {
            Add-Manual 'Restart G-Helper manually so it picks up the restored config.json.'
        }
    }
}

function Restore-EVKeyConfig {
    if (-not $script:EVKeyUpdated) { return }
    if ($DryRun) {
        Write-Log 'DRYRUN would restore the EVKey settings and update the logon task.' 'INFO'
        return
    }
    $savedSetting = Find-LatestBackup 'EVKey\setting.tree'
    $savedDir = if ($savedSetting) { Split-Path -Parent $savedSetting } else { Join-Path $script:BackupRoot 'EVKey' }
    $targetDir = Get-EVKeyWingetDirectory
    if (-not $targetDir) {
        Add-Issue 'EVKey WinGet install folder was not found; settings and logon task were not changed.'
        Add-Manual 'Install EVKey with winget, then rerun Setup-PC.ps1 to migrate setting.tree and update the logon task.'
        return
    }
    if ($script:EVKeyWasRunning) {
        Stop-AppGracefully -Name 'EVKey64' -TimeoutSeconds 5 | Out-Null
        Stop-AppGracefully -Name 'EVKey' -TimeoutSeconds 5 | Out-Null
    }
    if (Test-Path -LiteralPath $savedDir) {
        $settings = Get-ChildItem -LiteralPath $savedDir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Extension -notin '.exe', '.dll' }
        foreach ($setting in $settings) {
            Copy-Item -LiteralPath $setting.FullName -Destination (Join-Path $targetDir $setting.Name) -Force
        }
        Write-Log ("EVKey settings restored to the WinGet install folder: {0} (executables were not overwritten)." -f $targetDir) 'OK'
    } else {
        Write-Log 'No EVKey settings backup was found; the WinGet install is left unchanged.' 'WARN'
    }
    $exe = Join-Path $targetDir 'EVKey64.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        Add-Issue ("EVKey64.exe was not found in the WinGet install folder: {0}" -f $targetDir)
        return
    }
    Set-EVKeyStartupTask -ExePath $exe
    if ($script:EVKeyWasRunning) {
        Start-Process -FilePath $exe -ArgumentList '-ft' -WorkingDirectory $targetDir | Out-Null
        Write-Log 'EVKey restarted from the WinGet install folder.' 'OK'
    }
}

function Update-GHelper {
    $installed = Get-InstalledVersionByName -Pattern '^g-helper$'
    $release = Get-GitHubLatest -Repo 'seerge/g-helper'
    $latest = ''
    if ($release -and $release.tag_name) { $latest = $release.tag_name -replace '^v', '' }
    if (-not $latest) {
        $latest = '0.291'
        Write-Log 'GitHub API unavailable; using the known G-Helper fallback version 0.291.' 'WARN'
    }

    if (-not (Test-NewerVersion -Installed $installed -Latest $latest)) {
        Write-Log ("G-Helper is up to date ({0})." -f $installed) 'SKIP'
        return
    }
    Write-Log ("G-Helper installed: {0}; latest: {1}" -f ($installed, $latest)) 'INFO'

    $exeBefore = Get-ProcessExecutablePath -Name 'GHelper'
    if ($script:GHelperWasRunning) {
        Stop-AppGracefully -Name 'GHelper' -TimeoutSeconds 5 | Out-Null
    }

    $ok = Install-WingetPackage -Id 'seerge.g-helper' -Name 'G-Helper' -Source 'winget' -ForceUpgrade -Optional
    if ($ok) {
        $script:GHelperUpdated = $true
        Restore-GHelperConfig
    } else {
        Add-Manual 'Update G-Helper manually from https://github.com/seerge/g-helper/releases (backup: GHelper\config.json).'
        if ($script:GHelperWasRunning -and $exeBefore -and (Test-Path -LiteralPath $exeBefore)) {
            Start-Process -FilePath $exeBefore -WorkingDirectory (Split-Path -Parent $exeBefore) | Out-Null
        }
    }
}

function Install-ATKHub {
    $payload = Invoke-PayloadInstaller -Pattern '(?i)^ATK.*(Hub|Setup).*\.exe$|^ATKHub.*\.exe$' `
        -Name 'ATK HUB' -Arguments '/S'
    if ($payload) { return }

    $chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
    if (-not (Test-Path -LiteralPath $chrome)) {
        $chrome = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
    }
    $shortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\ATK HUB.lnk'
    if ((Test-Path -LiteralPath $chrome) -and -not (Test-Path -LiteralPath $shortcut)) {
        New-Shortcut -Path $shortcut -TargetPath $chrome `
            -Arguments '--app=https://hub.atkgear.com/' -IconLocation "$chrome,0" `
            -Description 'ATK HUB web driver'
    }
    Add-Manual 'ATK HUB: the desktop client download is generated by JavaScript. If you want the native client, open https://desktop.atkgear.com/ and click Download Client, or put the installer in payload\ATKHub.exe.'
}

function Install-FiiOControl {
    $payload = Invoke-PayloadInstaller -Pattern '(?i)^FiiO.*\.exe$' -Name 'FiiO Control' -Arguments '/S'
    $chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
    if (-not (Test-Path -LiteralPath $chrome)) {
        $chrome = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
    }
    $shortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\FiiO Control.lnk'
    if ((Test-Path -LiteralPath $chrome) -and -not (Test-Path -LiteralPath $shortcut)) {
        New-Shortcut -Path $shortcut -TargetPath $chrome `
            -Arguments '--app=https://fiiocontrol.fiio.com/' -IconLocation "$chrome,0" `
            -Description 'FiiO Control web app'
    }
    if (-not $payload) {
        Add-Manual 'FiiO Control is a WebHID app. Use the FiiO Control shortcut in the Start menu; USB DAC driver: https://www.fiio.com/driver_download'
    }
}

function Install-HEVC {
    $installed = Test-InstalledWinget -Id '9NMZLZ57R3T7'
    if (-not $installed) {
        $installed = [bool](Get-AppxPackage -Name '*HEVC*' -ErrorAction SilentlyContinue)
    }
    if ($installed) {
        Write-Log 'HEVC Video Extensions are already installed.' 'SKIP'
        return
    }

    if ($AllowSideload -and (Test-Path -LiteralPath $script:PayloadDir)) {
        $packages = Get-ChildItem -LiteralPath $script:PayloadDir -File -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Extension -in '.appx', '.msix', '.appxbundle', '.msixbundle' -and
                $_.Name -match '(?i)HEVC'
            }
        foreach ($package in $packages) {
            if ($DryRun) {
                Write-Log ("DRYRUN Add-AppxPackage {0}" -f $package.FullName) 'INFO'
                continue
            }
            try {
                Write-Log ("Sideloading user-supplied package: {0}" -f $package.FullName) 'WARN'
                Add-AppxPackage -Path $package.FullName -ErrorAction Stop
                Write-Log 'HEVC package installed from payload.' 'OK'
                $script:ChangedSomething = $true
                return
            } catch {
                Add-Issue ("HEVC sideload failed: {0}" -f $_.Exception.Message)
            }
        }
        if ($packages.Count -eq 0) {
            Write-Log 'No HEVC package found in payload.' 'WARN'
        }
    }

    if ($IncludePaidStore) {
        Install-WingetPackage -Id '9NMZLZ57R3T7' -Name 'HEVC Video Extensions' -Source 'msstore' -Optional | Out-Null
    } else {
        Add-Manual 'HEVC playback is not installed. The free OEM package is delisted. Either put a legal HEVC .appx in payload and run with -AllowSideload, or buy HEVC Video Extensions (9NMZLZ57R3T7) from the Store with -IncludePaidStore.'
    }
}

function Install-EVKey {
    Write-Section 'EVKey'

    $autoStart = Test-EVKeyAutoStart
    $installDir = Get-EVKeyWingetDirectory

    if ($autoStart) {
        Write-Log 'EVKey auto-start is already registered; skipping the install and update check.' 'SKIP'
        Unblock-EVKeyFiles
        Set-EVKeyAutoUpdate
        return
    }

    if (-not $installDir) {
        if ($DryRun) {
            Write-Log 'DRYRUN install EVKey from the pinned winget manifest and register it at logon.' 'INFO'
            return
        }
        if ($script:OfflineMode) {
            Add-Manual 'EVKey has no auto-start entry and is not installed. Run Setup-PC.ps1 online once so it can install EVKey from the pinned manifest.'
            return
        }
        $manifestPath = Resolve-HybridPayloadPath $script:DataRoot 'Manifests/EVKey.yaml'
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
            Add-Issue ('EVKey WinGet manifest not found: {0}' -f $manifestPath)
            return
        }
        # Local manifests are disabled on a clean Windows.
        Initialize-WinGetHelper
        $null = Invoke-WinGet -Arguments @('settings', '--enable', 'LocalManifestFiles') `
            -LogPrefix (Join-Path $script:LogDir ('evkey-settings-' + $script:RunStamp)) -TimeoutSeconds 60
        $result = Invoke-WinGet -Arguments @(
            'install', '--manifest', $manifestPath,
            '--accept-package-agreements', '--accept-source-agreements',
            '--disable-interactivity', '--silent'
        ) -LogPrefix (Join-Path $script:LogDir ('evkey-manifest-' + $script:RunStamp)) -TimeoutSeconds 1800
        if ($result.TimedOut -or $result.Hex -ne '0x00000000') {
            Add-Manual 'EVKey could not be installed from the pinned winget manifest. Check the winget log; no local fallback is used.'
            return
        }
        $script:EVKeyUpdated = $true
        $script:ChangedSomething = $true
        Restore-EVKeyConfig
    } else {
        Write-Log ('EVKey files are present but no auto-start entry was found: {0}' -f $installDir) 'INFO'
        if ($DryRun) {
            Write-Log 'DRYRUN register the EVKey logon task and disable its update check.' 'INFO'
            return
        }
        $script:EVKeyUpdated = $true
        Restore-EVKeyConfig
    }

    Unblock-EVKeyFiles
    Set-EVKeyAutoUpdate
}

function Install-AudioTools {
    $apo = Test-InstalledByName -Pattern '^Equalizer APO'
    $peace = Test-InstalledByName -Pattern '^Peace'
    if ($apo -and $peace) {
        Write-Log 'Equalizer APO and Peace are already installed.' 'SKIP'
        return
    }
    if (-not $IncludeAudioTools) {
        Add-Manual 'Equalizer APO and/or Peace are missing. Run the script with -IncludeAudioTools to download and install them.'
        return
    }
    if (-not $apo) {
        $file = Join-Path $script:DownloadDir 'EqualizerAPO-Setup.exe'
        if (Invoke-Download -Url 'https://sourceforge.net/projects/equalizerapo/files/latest/download' -OutFile $file -Optional) {
            Invoke-Installer -FilePath $file -Arguments '/S' -Name 'Equalizer APO' | Out-Null
        } else {
            Add-Manual 'Equalizer APO download failed. Get it from https://sourceforge.net/projects/equalizerapo/'
        }
    }
    if (-not $peace) {
        $file = Join-Path $script:DownloadDir 'Peace-Setup.exe'
        if (Invoke-Download -Url 'https://sourceforge.net/projects/peace-equalizer-apo-extension/files/latest/download' -OutFile $file -Optional) {
            Invoke-Installer -FilePath $file -Arguments '/S' -Name 'Peace' | Out-Null
        } else {
            Add-Manual 'Peace download failed. Get it from https://sourceforge.net/projects/peace-equalizer-apo-extension/'
        }
    }
    Add-Manual 'Equalizer APO: reboot, then open "Equalizer APO Configurator" and enable the playback/recording devices you use. Peace needs the APO device to be configured first.'
}

function Install-UnidentifiedIotDriver {
    $payloadOk = Invoke-PayloadInstaller -Pattern '(?i)IoT.*(driver|setup)?.*\.exe$' -Name 'IoT driver' -Arguments '/S'
    if ($payloadOk) { return }
    if ($IncludeDriverBooster) {
        Write-Log 'Treating "IoT driver" as IObit Driver Booster (guess).' 'WARN'
        $ok = Install-WingetPackage -Id 'IObit.DriverBooster' -Name 'IObit Driver Booster' -Source 'winget' -Optional
        if (-not $ok) {
            Add-Manual 'IObit Driver Booster could not be installed. Download it from https://www.iobit.com/ if you really need it.'
        }
        return
    }
    Add-Manual 'The requested "IoT driver" is not identifiable. No ASUS/Intel package by that name exists. Put the exact installer in payload\IoT-driver.exe, or run with -IncludeDriverBooster if you meant IObit Driver Booster.'
}


# ---------------------------------------------------------------------------
# Application manifest and installation
# ---------------------------------------------------------------------------
$script:WingetApps = @(
    @{ Name = '7-Zip'; Id = '7zip.7zip'; Detect = '^7-Zip' },
    @{ Name = 'OBS Studio'; Id = 'OBSProject.OBSStudio'; Detect = '^OBS Studio' },
    @{ Name = 'Telegram Desktop'; Id = 'Telegram.TelegramDesktop'; Detect = '^Telegram' },
    @{ Name = 'Steam'; Id = 'Valve.Steam'; Detect = '^Steam$' },
    @{ Name = 'iTunes'; Id = 'Apple.iTunes'; Detect = '^iTunes$' },
    @{ Name = 'MiniTool Partition Wizard Free'; Id = 'MiniTool.PartitionWizard.Free'; Detect = '^MiniTool' },
    @{ Name = 'Zoom Workplace'; Id = 'Zoom.Zoom'; Detect = '^Zoom' },
    @{ Name = 'TeamViewer'; Id = 'TeamViewer.TeamViewer'; Detect = '^TeamViewer' },
    @{ Name = 'Google Chrome'; Id = 'Google.Chrome'; Detect = '^Google Chrome$' },
    @{ Name = 'Brave'; Id = 'Brave.Brave'; Detect = '^Brave' },
    @{ Name = 'LocalSend'; Id = 'LocalSend.LocalSend'; Detect = '^LocalSend$' },
    @{ Name = 'MSI Afterburner'; Id = 'Guru3D.Afterburner'; Detect = '^MSI Afterburner' },
    @{ Name = 'Git'; Id = 'Git.Git'; Detect = '^Git$'; Command = 'git' },
    @{ Name = 'Node.js'; Id = 'OpenJS.NodeJS'; Detect = '^Node\.js$'; Command = 'node' },
    @{ Name = 'Python 3.13'; Id = 'Python.Python.3.13'; Detect = '^Python 3\.13' },
    @{ Name = 'ChatGPT'; Id = 'OpenAI.ChatGPT'; Detect = '^ChatGPT$' },
    @{ Name = 'Codex CLI'; Id = 'OpenAI.Codex'; Detect = '^Codex'; Command = 'codex' },
    @{ Name = 'Visual Studio Code'; Id = 'Microsoft.VisualStudioCode'; Detect = '^Microsoft Visual Studio Code' },
    @{ Name = 'Antigravity'; Id = 'Google.Antigravity'; Detect = '^Antigravity$' },
    @{ Name = 'Claude Code'; Id = 'Anthropic.ClaudeCode'; Detect = '^Claude Code$'; Command = 'claude' },
    @{ Name = 'Zalo'; Id = 'VNGCorp.Zalo'; Detect = '^Zalo$' },
    @{ Name = 'Revo Uninstaller'; Id = 'RevoUninstaller.RevoUninstaller'; Detect = '^Revo Uninstaller' },
    @{ Name = 'GitHub Desktop'; Id = 'GitHub.GitHubDesktop'; Detect = '^GitHub Desktop$' },
    @{ Name = 'MIXLINE'; Id = 'Logitech.MIXLINE'; Detect = '^MIXLINE$' },
    @{ Name = 'PowerShell 7'; Id = 'Microsoft.PowerShell'; Detect = '^PowerShell 7' },
    @{ Name = 'Windows Terminal'; Id = 'Microsoft.WindowsTerminal'; Detect = '^Windows Terminal$' }
)

$script:StoreApps = @(
    @{ Name = 'MyASUS'; Id = '9N7R5S6B0ZZH'; Detect = '^MyASUS' },
    @{ Name = 'Hermes Agent'; Id = '9PMXK8CZC7KR'; Detect = '^Hermes Agent$' },
    @{ Name = 'Microsoft Photos'; Id = '9WZDNCRFJBH4'; Detect = '^Microsoft Photos$' },
    @{ Name = 'Dolby Access'; Id = '9N0866FS04W8'; Detect = '^Dolby Access$' },
    @{ Name = 'HEIF Image Extension'; Id = '9PMMSR1CGPWG'; Detect = '^HEIF Image Extension$' },
    @{ Name = 'NVIDIA App'; Id = 'XP8CLZL93F5Z4P'; Detect = '^NVIDIA App$' }
)

function Show-DeveloperAudit {
    Write-Section 'Developer components (audit only)'
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vsFound = $false
    if (Test-Path -LiteralPath $vswhere) {
        try {
            $json = & $vswhere -all -prerelease -format json 2>$null | ConvertFrom-Json
            foreach ($instance in $json) {
                $vsFound = $true
                Write-Log ("Visual Studio: {0} {1} ({2})" -f $instance.displayName, $instance.installationVersion, $instance.installationPath) 'OK'
            }
        } catch {
            Write-Log ("vswhere failed: {0}" -f $_.Exception.Message) 'WARN'
        }
    }
    if (-not $vsFound) {
        foreach ($entry in (Get-InstalledPrograms | Where-Object { $_.DisplayName -match '^Visual Studio' })) {
            $vsFound = $true
            Write-Log ("Visual Studio: {0} {1}" -f $entry.DisplayName, $entry.DisplayVersion) 'OK'
        }
    }
    if ($vsFound) {
        Write-Log 'Existing Visual Studio components are left untouched; no workloads were added.' 'INFO'
    } else {
        Add-Manual 'Visual Studio was not detected. Nothing was installed because only existing components were requested.'
    }

    $kitsRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10'
    if (Test-Path -LiteralPath $kitsRoot) {
        $versions = Get-ChildItem -LiteralPath (Join-Path $kitsRoot 'Include') -Directory -ErrorAction SilentlyContinue |
            Select-Object -ExpandProperty Name
        Write-Log ("Windows Kits SDK versions: {0}" -f (($versions | Sort-Object) -join ', ')) 'OK'
    } else {
        Add-Manual 'Windows Kits was not detected. Install the Windows SDK only if you need it.'
    }
}

function Install-Applications {
    Write-Section 'Applications'

    if (-not $script:Winget) {
        Add-Issue 'winget is unavailable; skipping the winget application list.'
    } else {
        foreach ($app in $script:WingetApps) {
            Install-WingetPackage @app | Out-Null
        }
    }

    Write-Log '--- Microsoft Store applications ---' 'INFO'
    foreach ($app in $script:StoreApps) {
        Install-WingetPackage @app -Source 'msstore' | Out-Null
    }

    Write-Log '--- Media Player (legacy check) ---' 'INFO'
    $wmpFeature = $null
    try {
        $wmpFeature = Get-WindowsOptionalFeature -Online -FeatureName WindowsMediaPlayer -ErrorAction Stop
    } catch { }
    if ($wmpFeature) {
        Write-Log ("WindowsMediaPlayer feature state: {0}" -f $wmpFeature.State) 'INFO'
        if ($wmpFeature.State -ne 'Enabled') {
            if ($DryRun) {
                Write-Log 'DRYRUN enable WindowsMediaPlayer optional feature' 'INFO'
            } else {
                try {
                    $wmpResult = Enable-WindowsOptionalFeature -Online -FeatureName WindowsMediaPlayer `
                        -All -NoRestart -ErrorAction Stop
                    Write-Log ("WindowsMediaPlayer enabled; restart needed: {0}" -f $wmpResult.RestartNeeded) 'OK'
                    $script:ChangedSomething = $true
                } catch {
                    Write-Log ("Could not enable WindowsMediaPlayer: {0}" -f $_.Exception.Message) 'WARN'
                }
            }
        }
    } else {
        Write-Log 'The WindowsMediaPlayer optional feature is not present on this build.' 'INFO'
    }
    $legacyWmp = Join-Path $env:ProgramFiles 'Windows Media Player\wmplayer.exe'
    if (Test-Path -LiteralPath $legacyWmp) {
        Write-Log ("Legacy Windows Media Player is present: {0}" -f $legacyWmp) 'OK'
    } else {
        Write-Log 'Legacy Windows Media Player (wmplayer.exe) is not available on this build.' 'WARN'
        Add-Manual 'Legacy Windows Media Player was removed by Microsoft on this Windows build. The Store "Windows Media Player" (Media Player app) is installed as the closest replacement. Use VLC/MPC-HC if you specifically need the old player.'
    }
    Install-WingetPackage -Id '9WZDNCRFJ3PT' -Name 'Windows Media Player' -Source 'msstore' -Optional | Out-Null

    Write-Log '--- Vendor / custom applications ---' 'INFO'
    Update-GHelper
    Install-ATKHub
    Install-FiiOControl

    Install-AudioTools
    Install-HEVC
    Install-UnidentifiedIotDriver
    Show-DeveloperAudit
}


# ---------------------------------------------------------------------------
# Power, folders, performance and virtualization
# ---------------------------------------------------------------------------
function Invoke-PowerTweaks {
    Write-Section 'Power configuration'

    if ($PowerPlan -ne 'Keep') {
        $active = (& powercfg.exe /getactivescheme 2>$null) -join ' '
        Write-Log ("Active power scheme before change: {0}" -f $active) 'INFO'
        $target = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
        if ($PowerPlan -eq 'Ultimate') {
            $target = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
            if (-not $DryRun) {
                $exists = (& powercfg.exe /list 2>$null) -join "`n"
                if ($exists -notmatch [regex]::Escape($target)) {
                    $created = (& powercfg.exe -duplicatescheme $target 2>$null) -join ' '
                    Write-Log ("Ultimate plan creation: {0}" -f $created) 'INFO'
                    if ($created -match '([0-9a-fA-F]{8}-[0-9a-fA-F-]{27,})') {
                        $target = $Matches[1]
                    }
                }
            }
        }
        if ($DryRun) {
            Write-Log ("DRYRUN powercfg /setactive {0}" -f $target) 'INFO'
        } else {
            & powercfg.exe /setactive $target 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-Log ("Power plan set to {0}." -f $PowerPlan) 'OK'
                $script:ChangedSomething = $true
            } else {
                Add-Issue ("Could not activate the {0} power plan." -f $PowerPlan)
                if ($PowerPlan -eq 'Ultimate') {
                    & powercfg.exe /setactive '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' 2>$null | Out-Null
                }
            }
        }
    } else {
        Write-Log 'Power plan left unchanged (-PowerPlan Keep).' 'SKIP'
    }

    if ($DryRun) {
        Write-Log 'DRYRUN powercfg /hibernate on' 'INFO'
        Write-Log 'DRYRUN power button = hibernate; lid close = do nothing (AC and battery)' 'INFO'
    } else {
        $hibernateWasOn = (Get-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name 'HibernateEnabled' -Default 0) -eq 1
        & powercfg.exe /hibernate on 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Write-Log 'Hibernate enabled.' 'OK'
            if (-not $hibernateWasOn) { $script:ChangedSomething = $true }
        } else {
            Add-Issue 'Could not enable hibernate (check policy and disk space).'
        }

        foreach ($setting in @(
            @{ Name = 'PBUTTONACTION'; Ac = [string]$script:PowerPolicy.PowerButton; Dc = [string]$script:PowerPolicy.PowerButton; Description = 'power button = hibernate' },
            @{ Name = 'LIDACTION'; Ac = [string]$script:PowerPolicy.LidAc; Dc = [string]$script:PowerPolicy.LidDc; Description = 'lid close = do nothing (AC and battery)' }
        )) {
            & powercfg.exe /setacvalueindex SCHEME_CURRENT SUB_BUTTONS $setting.Name $setting.Ac 2>$null | Out-Null
            $acCode = $LASTEXITCODE
            & powercfg.exe /setdcvalueindex SCHEME_CURRENT SUB_BUTTONS $setting.Name $setting.Dc 2>$null | Out-Null
            $dcCode = $LASTEXITCODE
            if ($acCode -eq 0 -and $dcCode -eq 0) {
                Write-Log ("Set {0} ({1})." -f $setting.Description, $setting.Name) 'OK'
            } else {
                Add-Issue ("Could not set {0}." -f $setting.Description)
            }
        }
        & powercfg.exe /setactive SCHEME_CURRENT 2>$null | Out-Null
    }

    $menuPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\FlyoutMenuSettings',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FlyoutMenuSettings',
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
    )
    foreach ($path in $menuPaths) {
        Set-RegValue -Path $path -Name 'ShowSleepOption' -Value 0 -Type DWord
        Set-RegValue -Path $path -Name 'ShowHibernateOption' -Value 1 -Type DWord
        Set-RegValue -Path $path -Name 'ShowShutDownOption' -Value 1 -Type DWord
        Set-RegValue -Path $path -Name 'ShowRestartOption' -Value 1 -Type DWord
    }
    Write-Log 'Power menu: Sleep hidden; Hibernate, Shut Down and Restart kept.' 'OK'

    # Fast Startup is never changed by this package. Keep preserves whatever the
    # clean Windows install has (usually enabled when Hibernate is available).
    Write-Log 'Fast Startup left unchanged (-FastStartup Keep).' 'SKIP'
}

if (-not ('KnownFolder' -as [type])) {
    try {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class KnownFolder
{
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SHGetKnownFolderPath(
        [MarshalAs(UnmanagedType.LPStruct)] Guid rfid,
        uint dwFlags, IntPtr hToken, out IntPtr ppszPath);

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SHSetKnownFolderPath(
        [MarshalAs(UnmanagedType.LPStruct)] Guid rfid,
        uint dwFlags, IntPtr hToken, string pszPath);

    public static string Get(Guid id)
    {
        IntPtr pointer;
        int hr = SHGetKnownFolderPath(id, 0, IntPtr.Zero, out pointer);
        if (hr != 0) { Marshal.ThrowExceptionForHR(hr); }
        string path = Marshal.PtrToStringUni(pointer);
        Marshal.FreeCoTaskMem(pointer);
        return path;
    }

    public static void Set(Guid id, string path)
    {
        int hr = SHSetKnownFolderPath(id, 0, IntPtr.Zero, path);
        if (hr != 0) { Marshal.ThrowExceptionForHR(hr); }
    }
}
'@ -ErrorAction Stop
    } catch {
        Add-Issue ("Could not compile the known-folder helper: {0}" -f $_.Exception.Message)
    }
}

function Set-OneKnownFolder {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$FolderGuid,
        [Parameter(Mandatory = $true)][string]$Target
    )
    if (-not (Test-Path -LiteralPath 'D:\')) {
        Add-Issue ("Drive D: is missing; cannot redirect {0}." -f $Name)
        return
    }
    if (-not ('KnownFolder' -as [type])) {
        Add-Issue ("Known-folder helper is unavailable; {0} was not changed." -f $Name)
        return
    }
    $guid = [Guid]$FolderGuid
    try {
        $current = [KnownFolder]::Get($guid)
    } catch {
        Add-Issue ("Could not read the current {0} path: {1}" -f $Name, $_.Exception.Message)
        return
    }
    Write-Log ("{0} current path: {1}" -f $Name, $current) 'INFO'
    Write-Log ("{0} target path:  {1}" -f $Name, $Target) 'INFO'

    if ($current.TrimEnd('\') -eq $Target.TrimEnd('\')) {
        Write-Log ("{0} is already redirected." -f $Name) 'SKIP'
        return
    }
    if ($DryRun) {
        Write-Log ("DRYRUN redirect {0} to {1}" -f $Name, $Target) 'INFO'
        return
    }

    if (-not (Test-Path -LiteralPath $Target)) {
        New-Item -ItemType Directory -Path $Target -Force | Out-Null
    }
    if (Test-Path -LiteralPath $current) {
        Write-Log ("Copying existing {0} content (the old folder is kept)..." -f $Name) 'INFO'
        & robocopy.exe $current $Target /E /COPY:DAT /R:1 /W:1 /NFL /NDL /NJH /NJS 2>$null | Out-Null
        if ($LASTEXITCODE -gt 7) {
            Add-Issue ("Robocopy reported errors while copying {0} (exit code {1})." -f $Name, $LASTEXITCODE)
        }
    }
    try {
        [KnownFolder]::Set($guid, $Target)
        $after = [KnownFolder]::Get($guid)
        if ($after.TrimEnd('\') -eq $Target.TrimEnd('\')) {
            Write-Log ("{0} redirected to {1}." -f $Name, $Target) 'OK'
            $script:ChangedSomething = $true
        } else {
            Add-Issue ("{0} still points to {1} after the change." -f $Name, $after)
            Add-Manual ("Set {0} manually in Settings > System > Storage > Advanced storage settings." -f $Name)
        }
    } catch {
        Add-Issue ("Could not redirect {0}: {1}" -f $Name, $_.Exception.Message)
        Add-Manual ("Set {0} manually to {1} (folder Properties > Location)." -f $Name, $Target)
    }
}

function Invoke-KnownFolderTweaks {
    Write-Section 'Desktop and Downloads'
    Set-OneKnownFolder -Name 'Desktop' -FolderGuid 'B4BFCC3A-DB2C-424C-B029-7FE99A87C641' `
        -Target (Join-Path $script:WdRoot 'PC\Desktop')
    Set-OneKnownFolder -Name 'Downloads' -FolderGuid '374DE290-123F-4565-9164-39C4925E467B' `
        -Target (Join-Path $script:WdRoot 'PC\Downloads')

    $shellFolders = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $desktopValue = Get-RegValue -Path $shellFolders -Name 'Desktop' -Default ''
    $downloadsValue = Get-RegValue -Path $shellFolders -Name '{374DE290-123F-4565-9164-39C4925E467B}' -Default ''
    Write-Log ("User Shell Folders Desktop: {0}" -f $desktopValue) 'INFO'
    Write-Log ("User Shell Folders Downloads: {0}" -f $downloadsValue) 'INFO'
}

function Invoke-PerformanceTweaks {
    Write-Section 'Performance and network tweaks'

    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' `
        -Name 'HwSchMode' -Value 2 -Type DWord
    Write-Log 'Hardware-accelerated GPU scheduling enabled (requires reboot).' 'OK'

    Set-RegValue -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_Enabled' -Value 0 -Type DWord
    Set-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' `
        -Name 'AppCaptureEnabled' -Value 0 -Type DWord
    Set-RegValue -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' `
        -Name 'AllowGameDVR' -Value 0 -Type DWord
    Set-RegValue -Path 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\ApplicationManagement\AllowGameDVR' `
        -Name 'value' -Value 0 -Type DWord
    Write-Log 'Background game recording disabled.' 'OK'

    Set-RegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' `
        -Name 'SystemResponsiveness' -Value 10 -Type DWord
    Set-RegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' `
        -Name 'NetworkThrottlingIndex' -Value 4294967295 -Type DWord
    Write-Log 'Multimedia scheduler reserved CPU lowered; network throttling disabled.' 'OK'

    Set-RegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' `
        -Name 'LongPathsEnabled' -Value 1 -Type DWord
    Write-Log 'Long paths enabled.' 'OK'

    Set-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AllowAutoGameMode' -Value 1 -Type DWord
    Set-RegValue -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled' -Value 1 -Type DWord
    Write-Log 'Game Mode enabled.' 'OK'

    Write-Log 'Skipped unsafe/placebo tweaks: Defender changes, service removal, Nagle disable, timer resolution hacks.' 'INFO'
}

function Invoke-VirtualizationTweaks {
    Write-Section 'Virtualization and Valorant'

    $featureNames = @{
        HyperV  = 'Microsoft-Hyper-V-All'
        VMP     = 'VirtualMachinePlatform'
        WSL     = 'Microsoft-Windows-Subsystem-Linux'
        Sandbox = 'Containers-DisposableClientVM'
        WHP     = 'HypervisorPlatform'
    }
    $states = @{}
    foreach ($key in $featureNames.Keys) {
        try {
            $feature = Get-WindowsOptionalFeature -Online -FeatureName $featureNames[$key] -ErrorAction Stop
            $states[$key] = $feature.State
            Write-Log ("Feature {0}: {1}" -f $featureNames[$key], $feature.State) 'INFO'
        } catch {
            $states[$key] = 'Unknown'
            Write-Log ("Feature {0}: could not read state ({1})" -f $featureNames[$key], $_.Exception.Message) 'WARN'
        }
    }

    $vanguardServices = Get-Service -Name 'vgc', 'vgk' -ErrorAction SilentlyContinue
    if ($vanguardServices) {
        Write-Log ("Vanguard services detected: {0}" -f (($vanguardServices | Select-Object -ExpandProperty Name) -join ', ')) 'INFO'
        Write-Log 'If Valorant reports VAN9005/VAN9100 or refuses to start, use -ValorantSafe.' 'WARN'
    }

    if ($EnableWSL -and $ValorantSafe) {
        Add-Issue 'EnableWSL and ValorantSafe are mutually exclusive. Nothing was changed; choose one.'
        return
    }

    if ($EnableWSL) {
        Write-Log 'Enabling WSL2. Vanguard/Valorant may refuse to start; use -ValorantSafe to undo.' 'WARN'
        foreach ($key in 'WSL', 'VMP') {
            if ($states[$key] -ne 'Enabled') {
                if ($DryRun) {
                    Write-Log ("DRYRUN enable {0}" -f $featureNames[$key]) 'INFO'
                } else {
                    try {
                        $result = Enable-WindowsOptionalFeature -Online -FeatureName $featureNames[$key] `
                            -All -NoRestart -ErrorAction Stop
                        Write-Log ("Enabled {0}; restart needed: {1}" -f $featureNames[$key], $result.RestartNeeded) 'OK'
                        $script:ChangedSomething = $true
                    } catch {
                        Add-Issue ("Could not enable {0}: {1}" -f $featureNames[$key], $_.Exception.Message)
                    }
                }
            } else {
                Write-Log ("{0} is already enabled." -f $featureNames[$key]) 'SKIP'
            }
        }
        if (-not $DryRun) {
            & bcdedit.exe /set hypervisorlaunchtype auto 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-Log 'hypervisorlaunchtype set to auto.' 'OK'
            } else {
                Add-Issue 'Could not set hypervisorlaunchtype auto with bcdedit.'
            }
            & wsl.exe --update 2>$null | Out-Null
            & wsl.exe --set-default-version 2 2>$null | Out-Null
        }
        Add-Manual 'Reboot, then install a WSL distribution (for example: wsl --install -d Ubuntu).'
        return
    }

    if ($ValorantSafe) {
        Write-Log 'ValorantSafe: disabling Hyper-V, VirtualMachinePlatform, Sandbox and WSL.' 'WARN'
        foreach ($key in 'WSL', 'VMP', 'Sandbox', 'HyperV', 'WHP') {
            if ($states[$key] -eq 'Enabled') {
                if ($DryRun) {
                    Write-Log ("DRYRUN disable {0}" -f $featureNames[$key]) 'INFO'
                } else {
                    try {
                        $result = Disable-WindowsOptionalFeature -Online -FeatureName $featureNames[$key] `
                            -NoRestart -ErrorAction Stop
                        Write-Log ("Disabled {0}; restart needed: {1}" -f $featureNames[$key], $result.RestartNeeded) 'OK'
                        $script:ChangedSomething = $true
                    } catch {
                        Add-Issue ("Could not disable {0}: {1}" -f $featureNames[$key], $_.Exception.Message)
                    }
                }
            } else {
                Write-Log ("{0} is already disabled or absent." -f $featureNames[$key]) 'SKIP'
            }
        }
        if (-not $DryRun) {
            & bcdedit.exe /set hypervisorlaunchtype off 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-Log 'hypervisorlaunchtype set to off.' 'OK'
            } else {
                Add-Issue 'Could not set hypervisorlaunchtype off with bcdedit.'
            }
        }
        Add-Manual 'Reboot before playing Valorant. WSL2 and Docker will not work until you run this script again with -EnableWSL.'
        return
    }

    Add-Manual 'Virtualization left unchanged. If Vanguard blocks Valorant, run with -ValorantSafe. If you need WSL2/Docker, run with -EnableWSL (may conflict with Vanguard).'
}

function Set-ClassicContextMenu {
    Write-Section 'Classic right-click menu'
    $key = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
    if (Test-Path -LiteralPath $key) {
        $currentValue = (Get-Item -LiteralPath $key).GetValue('')
        if ([string]::IsNullOrEmpty($currentValue)) {
            Write-Log 'Classic context menu is already enabled.' 'SKIP'
            return
        }
    }
    if ($DryRun) {
        Write-Log 'DRYRUN enable classic context menu' 'INFO'
        return
    }
    if (-not (Test-Path -LiteralPath $key)) {
        New-Item -Path $key -Force | Out-Null
    }
    Set-Item -LiteralPath $key -Value ''
    Write-Log 'Classic context menu enabled. Restarting Explorer...' 'OK'
    $script:ChangedSomething = $true
    try {
        Stop-Process -Name explorer -Force -ErrorAction Stop
    } catch {
        Add-Manual 'Restart Explorer (or reboot) to see the classic right-click menu.'
    }
}


# ---------------------------------------------------------------------------
# Default applications and file associations
# ---------------------------------------------------------------------------
function Set-KeyDefault {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Value
    )
    if ($DryRun) {
        Write-Log ("DRYRUN default value {0} = '{1}'" -f $Path, $Value) 'INFO'
        return
    }
    if (-not (Test-Path -LiteralPath $Path)) {
        try {
            New-Item -Path $Path -Force | Out-Null
        } catch {
            Add-Issue ("Could not create registry key {0}: {1}" -f $Path, $_.Exception.Message)
            return
        }
    }
    try {
        if ([string](Get-Item -LiteralPath $Path).GetValue('') -ceq $Value) { return }
        Set-Item -LiteralPath $Path -Value $Value
        $script:ChangedSomething = $true
    } catch {
        Add-Issue ("Could not set default value {0}: {1}" -f $Path, $_.Exception.Message)
    }
}

function Set-OpenWithProgId {
    param(
        [Parameter(Mandatory = $true)][string]$ExtensionKey,
        [Parameter(Mandatory = $true)][string]$ProgId
    )
    $openWith = Join-Path $ExtensionKey 'OpenWithProgids'
    if ($DryRun) {
        Write-Log ("DRYRUN OpenWithProgids {0} += {1}" -f $ExtensionKey, $ProgId) 'INFO'
        return
    }
    if (-not (Test-Path -LiteralPath $openWith)) {
        try {
            New-Item -Path $openWith -Force | Out-Null
        } catch {
            Add-Issue ("Could not create {0}: {1}" -f $openWith, $_.Exception.Message)
            return
        }
    }
    try {
        $existing = Get-ItemProperty -LiteralPath $openWith -Name $ProgId -ErrorAction SilentlyContinue
        if ($null -eq $existing) {
            New-ItemProperty -LiteralPath $openWith -Name $ProgId -Value ([byte[]]@()) `
                -PropertyType Binary -Force | Out-Null
            $script:ChangedSomething = $true
        }
    } catch {
        Add-Issue ("Could not add OpenWithProgid {0} to {1}: {2}" -f $ProgId, $ExtensionKey, $_.Exception.Message)
    }
}

function Get-UserChoiceProgId {
    param([Parameter(Mandatory = $true)][string]$Extension)
    $key = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$Extension\UserChoice"
    if (-not (Test-Path -LiteralPath $key)) { return '' }
    return [string](Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue).ProgId
}

function Register-7ZipAssociations {
    $sevenZip = Get-RegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\7zFM.exe' `
        -Name '(default)' -Default 'C:\Program Files\7-Zip\7zFM.exe'
    if (-not (Test-Path -LiteralPath $sevenZip)) {
        $candidate = 'C:\Program Files\7-Zip\7zFM.exe'
        if (Test-Path -LiteralPath $candidate) { $sevenZip = $candidate }
    }
    if (-not (Test-Path -LiteralPath $sevenZip)) {
        Add-Manual '7-Zip is installed but 7zFM.exe was not found; associations were not changed.'
        return
    }
    Write-Log ("7-Zip executable: {0}" -f $sevenZip) 'INFO'

    $map = @(
        @{ Ext = '.7z'; ProgId = '7-Zip.7z'; Label = '7z Archive' },
        @{ Ext = '.rar'; ProgId = '7-Zip.rar'; Label = 'RAR Archive' },
        @{ Ext = '.zip'; ProgId = '7-Zip.zip'; Label = 'ZIP Archive' }
    )
    foreach ($item in $map) {
        $progKey = "HKCU:\Software\Classes\$($item.ProgId)"
        Set-KeyDefault -Path $progKey -Value $item.Label
        Set-KeyDefault -Path (Join-Path $progKey 'DefaultIcon') -Value ("{0},0" -f $sevenZip)
        $commandKey = Join-Path $progKey 'shell\open\command'
        Set-KeyDefault -Path $commandKey -Value ('"{0}" "%1"' -f $sevenZip)

        $extKey = "HKCU:\Software\Classes\$($item.Ext)"
        Set-OpenWithProgId -ExtensionKey $extKey -ProgId $item.ProgId
        $userChoice = Get-UserChoiceProgId -Extension $item.Ext
        if ([string]::IsNullOrEmpty($userChoice)) {
            Set-KeyDefault -Path $extKey -Value $item.ProgId
            Write-Log ("{0} default set to {1} (no UserChoice present)." -f $item.Ext, $item.ProgId) 'OK'
        } else {
            Write-Log ("{0} keeps UserChoice {1}; 7-Zip is offered in Open With." -f $item.Ext, $userChoice) 'SKIP'
            if ($item.Ext -eq '.zip') {
                Add-Manual 'ZIP files still open with Windows CompressedFolder because .zip is protected by UserChoice. To use 7-Zip: right-click a .zip > Open with > Choose another app > 7-Zip > Always.'
            }
        }
    }
}

function Register-GenOfficeAssociations {
    $genOffice = Join-Path $env:LOCALAPPDATA 'Programs\GenOffice\GenOffice.exe'
    if (-not (Test-Path -LiteralPath $genOffice)) {
        Add-Manual 'GenOffice was not found at the expected path; its associations were not changed.'
        return
    }
    Write-Log ("GenOffice executable: {0}" -f $genOffice) 'INFO'
    $command = '"{0}" "%1"' -f $genOffice
    $friendly = @{
        'Word Document' = 'Word Document'
        'PDF Document'  = 'PDF Document'
        'ASC.Sheet.12'  = 'Excel Worksheet'
        'ASC.Show.12'   = 'PowerPoint Presentation'
    }
    foreach ($progId in $friendly.Keys) {
        $progKey = "HKCU:\Software\Classes\$progId"
        Set-KeyDefault -Path $progKey -Value $friendly[$progId]
        Set-KeyDefault -Path (Join-Path $progKey 'DefaultIcon') -Value ("{0},0" -f $genOffice)
        Set-KeyDefault -Path (Join-Path $progKey 'shell\open\command') -Value $command
    }

    $extensions = @(
        @{ Ext = '.docx'; ProgId = 'Word Document' },
        @{ Ext = '.pdf'; ProgId = 'PDF Document' },
        @{ Ext = '.xlsx'; ProgId = 'ASC.Sheet.12' },
        @{ Ext = '.pptx'; ProgId = 'ASC.Show.12' }
    )
    foreach ($item in $extensions) {
        $extKey = "HKCU:\Software\Classes\$($item.Ext)"
        Set-OpenWithProgId -ExtensionKey $extKey -ProgId $item.ProgId
        $userChoice = Get-UserChoiceProgId -Extension $item.Ext
        if ([string]::IsNullOrEmpty($userChoice)) {
            Set-KeyDefault -Path $extKey -Value $item.ProgId
            Write-Log ("{0} default set to {1} (no UserChoice present)." -f $item.Ext, $item.ProgId) 'OK'
        } elseif ($userChoice -eq $item.ProgId) {
            Write-Log ("{0} already uses {1}; its command was repaired." -f $item.Ext, $item.ProgId) 'OK'
        } else {
            Write-Log ("{0} keeps UserChoice {1}; GenOffice is offered in Open With." -f $item.Ext, $userChoice) 'SKIP'
        }
    }
    Add-Manual 'GenOffice now handles .xlsx/.pptx through repaired ASC.* ProgIds. Verify that GenOffice opens both formats correctly; revert with the registry backups if it does not.'
}

function Register-ChromeAssociations {
    $chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
    if (-not (Test-Path -LiteralPath $chrome)) {
        $chrome = 'C:\Program Files (x86)\Google\Chrome\Application\chrome.exe'
    }
    if (-not (Test-Path -LiteralPath $chrome)) {
        Add-Manual 'Chrome was not found; browser associations were not changed.'
        return
    }
    $extKey = 'HKCU:\Software\Classes\.html'
    Set-OpenWithProgId -ExtensionKey $extKey -ProgId 'ChromeHTML'
    $userChoice = Get-UserChoiceProgId -Extension '.html'
    if ([string]::IsNullOrEmpty($userChoice)) {
        Set-KeyDefault -Path $extKey -Value 'ChromeHTML'
    }

    foreach ($protocol in 'http', 'https') {
        $key = "HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\$protocol\UserChoice"
        $prog = ''
        if (Test-Path -LiteralPath $key) {
            $prog = [string](Get-ItemProperty -LiteralPath $key).ProgId
        }
        if ($prog -eq 'ChromeHTML') {
            Write-Log ("{0} already opens with Chrome." -f $protocol) 'OK'
        } else {
            Write-Log ("{0} protocol ProgId is '{1}', not ChromeHTML." -f $protocol, $prog) 'WARN'
            Add-Manual ("Set Chrome as the default browser in Settings > Apps > Default apps (protocol {0})." -f $protocol)
        }
    }
}

function Invoke-SetUserFTA {
    Write-Section 'SetUserFTA attempt'

    $fileExts = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts'
    $hashRotationCount = 0
    if (Test-Path -LiteralPath $fileExts) {
        $hashRotationCount = @(
            Get-ChildItem -LiteralPath $fileExts -ErrorAction SilentlyContinue |
                Where-Object { Test-Path -LiteralPath (Join-Path $_.PSPath 'UserChoiceLatest') }
        ).Count
    }
    if ($hashRotationCount -gt 0) {
        Write-Log ("UserChoiceLatest/AppDefaultHashRotation is active on {0} extensions." -f $hashRotationCount) 'WARN'
        Write-Log 'SetUserFTA Personal 1.8.3 cannot set defaults while this hash rotation is active; it was not executed.' 'WARN'
        Add-Manual 'SetUserFTA Personal 1.8.3 is blocked by AppDefaultHashRotation/UserChoiceLatest on this Windows build. Registry fallbacks and Open With entries were applied instead. Verify defaults in Settings > Apps > Default apps; a licensed SetUserFTA 2.x or manual selection is required for locked extensions.'
        return
    }

    # Run only the bundled binary, pinned by SHA256; never download and elevate an unverified copy.
    $exePath = Join-Path (Join-Path $script:ToolsDir 'SetUserFTA') 'SetUserFTA.exe'
    $pinned = 'A4457C4DEE4FA2814D0480B3099088B20F762617D1AC4716F3A6A7E772B7B104'
    if (-not (Test-Path -LiteralPath $exePath -PathType Leaf) -or
        (Get-FileHash -LiteralPath $exePath -Algorithm SHA256).Hash -ne $pinned) {
        Write-Log 'Bundled SetUserFTA.exe is missing or failed SHA256; it was not run.' 'WARN'
        return
    }
    if ($DryRun) {
        Write-Log 'DRYRUN run the bundled SetUserFTA.' 'INFO'
        return
    }
    $exe = Get-Item -LiteralPath $exePath

    $pairs = @(
        @('.7z', '7-Zip.7z'),
        @('.rar', '7-Zip.rar'),
        @('.zip', '7-Zip.zip'),
        @('.docx', 'Word Document'),
        @('.xlsx', 'ASC.Sheet.12'),
        @('.pptx', 'ASC.Show.12'),
        @('.pdf', 'PDF Document'),
        @('.html', 'ChromeHTML')
    )
    $blocked = $false
    foreach ($pair in $pairs) {
        $extension = $pair[0]
        $progId = $pair[1]
        $output = & $exe.FullName $extension $progId 2>&1
        $text = ($output | Out-String).Trim()
        if ($text) { Write-Log ("SetUserFTA {0}: {1}" -f $extension, $text) 'INFO' }
        if ($text -match '(?i)does not support|AppDefaultHashRotation|UserChoiceLatest') {
            $blocked = $true
            break
        }
        if ($LASTEXITCODE -ne 0) {
            Write-Log ("SetUserFTA returned {0} for {1}." -f $LASTEXITCODE, $extension) 'WARN'
        }
    }
    if ($blocked) {
        Write-Log 'SetUserFTA Personal 1.8.3 cannot set defaults while UserChoiceLatest hash rotation is active.' 'WARN'
        Add-Manual 'SetUserFTA Personal 1.8.3 is blocked by AppDefaultHashRotation/UserChoiceLatest on this Windows build. The script applied registry fallbacks; verify defaults in Settings > Apps > Default apps. A licensed SetUserFTA 2.x or manual selection is required for locked extensions.'
    } else {
        Write-Log 'SetUserFTA finished. Verify the results in Settings > Apps > Default apps.' 'OK'
    }
}

function Invoke-DefaultAssociationTweaks {
    Write-Section 'Default applications'
    Write-Log 'Current UserChoice values:' 'INFO'
    foreach ($extension in '.7z', '.rar', '.zip', '.docx', '.xlsx', '.pptx', '.pdf', '.html') {
        $prog = Get-UserChoiceProgId -Extension $extension
        if ($prog) {
            Write-Log ("  {0,-6} -> {1}" -f $extension, $prog) 'INFO'
        } else {
            Write-Log ("  {0,-6} -> <none>" -f $extension) 'INFO'
        }
    }

    Register-7ZipAssociations
    Register-GenOfficeAssociations
    Register-ChromeAssociations
    Invoke-SetUserFTA

    Write-Log 'OpenWithProgids entries were added so the desired apps appear in "Open with" even when UserChoice is locked.' 'OK'
    Add-Manual 'Windows may still show "How do you want to open this file?" for extensions protected by UserChoice. Choose the app once and tick "Always".'
}


# ---------------------------------------------------------------------------
# Games
# ---------------------------------------------------------------------------
function Set-GpuPreference {
    param([Parameter(Mandatory = $true)][string]$ExecutablePath)
    if (-not (Test-Path -LiteralPath $ExecutablePath)) { return }
    Set-RegValue -Path 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' `
        -Name $ExecutablePath -Value 'GpuPreference=2;' -Type String
    Write-Log ("High-performance GPU preference set for {0}" -f $ExecutablePath) 'OK'
}

function Initialize-RiotJunction {
    param([switch]$Apply)
    $rows = New-Object 'System.Collections.Generic.List[object]'
    $enabled = Get-SettingValue 'games.riotJunctionToWd' $true
    if (-not $enabled) {
        $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Skipped'; Detail = 'Disabled by games.riotJunctionToWd' })
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
    }
    $gamesRoot = Join-Path $script:WdRoot '05-Games'
    $targetDir = Join-Path $gamesRoot 'Riot Games'
    $junctionPath = 'C:\Riot Games'

    Write-Section 'Valorant junction (D:\Wd\05-Games\Riot Games -> C:\Riot Games)'

    if (-not $Apply) {
        if (Test-Path -LiteralPath $junctionPath) {
            $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Planned'; Detail = 'Junction already exists at C:\Riot Games' })
        } else {
            $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Planned'; Detail = 'Will create junction C:\Riot Games -> D:\Wd\05-Games\Riot Games' })
        }
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
    }

    # Ensure target directory exists
    $null = New-Item -ItemType Directory -Path $targetDir -Force

    if (Test-Path -LiteralPath $junctionPath) {
        $isJunction = (Get-Item -LiteralPath $junctionPath).LinkType -eq 'Junction'
        if ($isJunction) {
            $target = (Get-Item -LiteralPath $junctionPath).Target
            if ($target.TrimEnd('\') -ieq $targetDir) {
                $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Exists'; Detail = 'Junction already points to D:\Wd\05-Games\Riot Games' })
            } else {
                $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Skipped'; Detail = "Junction exists but points elsewhere ($target)" })
                Add-Manual "Valorant junction exists but points to $target. Manual review needed."
            }
        } else {
            $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Skipped'; Detail = 'C:\Riot Games exists and is not a junction. Skipping.' })
            Add-Manual 'C:\Riot Games exists as a regular folder. Manual review needed.'
        }
    } else {
        try {
            & cmd.exe /c "mklink /J `\"$junctionPath`\" `\"$targetDir`\"" | Out-Null
            if (Test-Path -LiteralPath $junctionPath) {
                $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Completed'; Detail = 'Created junction C:\Riot Games -> D:\Wd\05-Games\Riot Games' })
                Write-Log 'Valorant junction created.' 'OK'
            } else {
                $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Failed'; Detail = 'mklink succeeded but junction not found' })
                Add-Issue 'Valorant junction creation reported success but junction not found'
            }
        } catch {
            $rows.Add([pscustomobject]@{ Name = 'Valorant junction'; Status = 'Failed'; Detail = $_.Exception.Message })
            Add-Issue ("Valorant junction creation failed: " + $_.Exception.Message)
        }
    }
    return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
}

function Invoke-GameDetection {
    Write-Section 'Games'

    $desktop = [Environment]::GetFolderPath('Desktop')
    if ([string]::IsNullOrWhiteSpace($desktop)) { $desktop = Join-Path $script:WdRoot 'PC\Desktop' }

    $gamesRoot = Join-Path $script:WdRoot '05-Games'
    # winget installs Riot games to the system drive by default.
    $riotRoot = Join-Path $gamesRoot 'Riot Games'
    if (-not (Test-Path -LiteralPath (Join-Path $riotRoot 'Riot Client\RiotClientServices.exe'))) {
        $riotRoot = Join-Path "$env:SystemDrive\" 'Riot Games'
    }
    $riotClient = Join-Path $riotRoot 'Riot Client\RiotClientServices.exe'
    $valorantExe = Join-Path $riotRoot 'VALORANT\live\VALORANT.exe'
    $valorantShipping = Join-Path $riotRoot 'VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe'
    if (Test-Path -LiteralPath $riotClient) {
        $clientVersion = (Get-Item -LiteralPath $riotClient).VersionInfo.FileVersion
        Write-Log ("VALORANT / Riot Client detected: {0} ({1})" -f $riotClient, $clientVersion) 'OK'
        if (Test-Path -LiteralPath $valorantExe) {
            $valorantVersion = (Get-Item -LiteralPath $valorantExe).VersionInfo.FileVersion
            if ($valorantVersion) {
                Write-Log ("VALORANT executable detected: {0} ({1})" -f $valorantExe, $valorantVersion) 'OK'
            } else {
                Write-Log ("VALORANT executable detected: {0}" -f $valorantExe) 'OK'
            }
            $shortcut = Join-Path $desktop 'VALORANT.lnk'
            if (-not (Test-Path -LiteralPath $shortcut)) {
                New-Shortcut -Path $shortcut -TargetPath $riotClient `
                    -Arguments '--launch-product=valorant --launch-patchline=live' `
                    -WorkingDirectory (Split-Path -Parent $riotClient) `
                    -IconLocation ("{0},0" -f $valorantExe) -Description 'VALORANT'
            } else {
                Write-Log 'VALORANT desktop shortcut already exists.' 'SKIP'
            }
            Set-GpuPreference -ExecutablePath $valorantExe
            if (Test-Path -LiteralPath $valorantShipping) { Set-GpuPreference -ExecutablePath $valorantShipping }
        } else {
            Write-Log 'Riot Client exists, but the VALORANT executable was not found.' 'WARN'
            Add-Manual ("Riot Client was found, but VALORANT itself is not under {0}\Riot Games\VALORANT. Install or repair VALORANT before using the shortcut." -f $gamesRoot)
        }
    } else {
        Write-Log 'VALORANT / Riot Client not found at the expected path.' 'WARN'
        Add-Manual ("VALORANT is not installed at {0}\Riot Games. Install it from https://playvalorant.com/ and choose that folder if you want it there." -f $gamesRoot)
    }

    $hoyoLauncher = Join-Path $gamesRoot 'HoYoPlay\launcher.exe'
    $genshinExe = Join-Path $gamesRoot 'Genshin Impact game\GenshinImpact.exe'
    if (Test-Path -LiteralPath $hoyoLauncher) {
        $hoyoVersion = (Get-Item -LiteralPath $hoyoLauncher).VersionInfo.FileVersion
        Write-Log ("HoYoPlay detected: {0} ({1})" -f $hoyoLauncher, $hoyoVersion) 'OK'
        $shortcut = Join-Path $desktop 'HoYoPlay.lnk'
        if (-not (Test-Path -LiteralPath $shortcut)) {
            New-Shortcut -Path $shortcut -TargetPath $hoyoLauncher `
                -WorkingDirectory (Split-Path -Parent $hoyoLauncher) `
                -IconLocation ("{0},0" -f $hoyoLauncher) -Description 'HoYoPlay'
        } else {
            Write-Log 'HoYoPlay desktop shortcut already exists.' 'SKIP'
        }
    } else {
        Write-Log 'HoYoPlay not found at the expected path.' 'WARN'
        Add-Manual ("HoYoPlay is not installed at {0}\HoYoPlay. Install it from https://hoyoplay.hoyoverse.com/ if needed." -f $gamesRoot)
    }

    if (Test-Path -LiteralPath $genshinExe) {
        $genshinVersion = (Get-Item -LiteralPath $genshinExe).VersionInfo.FileVersion
        Write-Log ("Genshin Impact detected: {0} ({1})" -f $genshinExe, $genshinVersion) 'OK'
        $shortcut = Join-Path $desktop 'Genshin Impact.lnk'
        if (-not (Test-Path -LiteralPath $shortcut)) {
            New-Shortcut -Path $shortcut -TargetPath $genshinExe `
                -WorkingDirectory (Split-Path -Parent $genshinExe) `
                -IconLocation ("{0},0" -f $genshinExe) -Description 'Genshin Impact'
        } else {
            Write-Log 'Genshin Impact desktop shortcut already exists.' 'SKIP'
        }
        Set-GpuPreference -ExecutablePath $genshinExe
    } else {
        Write-Log 'Genshin Impact not found at the expected path.' 'INFO'
        Add-Manual ("Genshin Impact was not found at {0}\Genshin Impact game. Install it through HoYoPlay if needed." -f $gamesRoot)
    }
}

# ---------------------------------------------------------------------------
# Summary and reboot
# ---------------------------------------------------------------------------
function Test-PackageManifest {
    # Compares package files with Setup-SHA256.json. Warning only: it never blocks the run.
    $manifestPath = Join-Path $PSScriptRoot 'Setup-SHA256.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
        Write-Log 'Setup-SHA256.json not found; package check skipped.' 'WARN'
        return
    }
    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        Write-Log ('Setup-SHA256.json is unreadable: ' + $_.Exception.Message) 'WARN'
        return
    }
    $problems = New-Object System.Collections.Generic.List[string]
    $checked = 0
    foreach ($entry in @($manifest.Files)) {
        $rel = [string]$entry.File
        if (-not $rel) { continue }
        $path = Join-Path $PSScriptRoot $rel
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $problems.Add('missing: ' + $rel); continue }
        try {
            $actual = (Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash
            $checked++
            if ($actual -ine [string]$entry.SHA256) { $problems.Add('changed: ' + $rel) }
        } catch {
            $problems.Add('unreadable: ' + $rel)
        }
    }
    if ($problems.Count -eq 0) {
        Write-Log ('Package check: {0} files match Setup-SHA256.json.' -f $checked) 'OK'
        return
    }
    foreach ($problem in ($problems | Select-Object -First 12)) { Write-Log ('Package check - ' + $problem) 'WARN' }
    Add-Manual ('Package files differ from Setup-SHA256.json ({0}): {1}' -f $problems.Count, (($problems | Select-Object -First 5) -join '; '))
}

function Invoke-LocationOnly {
    # Single implementation of "turn Windows location on", also used by Tools\Bat_lai_GPS.cmd.
    $oldEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Stop'
        Assert-Administrator
        $run = Join-Path $script:RunLogRoot 'location'
        $null = New-Item -ItemType Directory -Path $run -Force
        $script:tuningRun = $run
        $script:tuningGroup = 'Location'
        $script:tuningChanged = $false
        $script:tuningEvents = New-Object 'System.Collections.Generic.List[object]'
        $script:tuningRegistry = New-Object 'System.Collections.Generic.List[object]'
        $script:tuningAcl = New-Object 'System.Collections.Generic.List[object]'
        Write-TuneSection 'Bật định vị Windows'
        Enable-WindowsLocation
        foreach ($action in $script:ManualActions) { Write-Host ('  - ' + $action) -ForegroundColor Cyan }
        Write-Host 'Nếu máy do cơ quan/trường quản lý, policy có thể áp lại sau khi khởi động.' -ForegroundColor Gray
        return 0
    } catch {
        Write-Host ('ERROR: ' + $_.Exception.Message) -ForegroundColor Red
        return 1
    } finally {
        $ErrorActionPreference = $oldEap
    }
}

function Write-ResultFile {
    # Short errors-only summary meant to be pasted to an AI; the full log stays in Logs\.
    try {
        if (-not $script:LogDir -or -not (Test-Path -LiteralPath $script:LogDir)) { return }
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add(('Setup-PC {0} | {1} | Mode={2} | {3}' -f $script:Version, $env:COMPUTERNAME, $Mode, (Get-Date -Format 'yyyy-MM-dd HH:mm')))
        $lines.Add(('Log day du: ' + $script:LogFile))
        $rows = New-Object 'System.Collections.Generic.List[object]'
        if ($script:AppRows) { foreach ($item in $script:AppRows) { $rows.Add($item) } }
        if ($script:StepRows) { foreach ($item in $script:StepRows) { $rows.Add($item) } }
        $bad = @($rows | Where-Object { [string]$_.Status -match 'Fail|NeedsReview|Error|Block|Missing|Manual' })
        if ($script:Issues.Count -eq 0 -and $script:ManualActions.Count -eq 0 -and $bad.Count -eq 0) {
            $lines.Add('Khong co loi hay viec can lam tay.')
        }
        if ($script:Issues.Count -gt 0) {
            $lines.Add('')
            $lines.Add('LOI:')
            foreach ($issue in $script:Issues) { $lines.Add('- ' + $issue) }
        }
        if ($bad.Count -gt 0) {
            $lines.Add('')
            $lines.Add('MUC CAN XEM:')
            foreach ($row in $bad) { $lines.Add(('- {0} [{1}] {2}' -f $row.Name, $row.Status, $row.Detail)) }
        }
        if ($script:ManualActions.Count -gt 0) {
            $lines.Add('')
            $lines.Add('VIEC LAM TAY:')
            foreach ($action in $script:ManualActions) { $lines.Add('- ' + $action) }
        }
        $path = Join-Path $script:LogDir ('Ket-qua_{0}.txt' -f $script:RunStamp)
        Set-Content -LiteralPath $path -Value $lines -Encoding UTF8
        Copy-Item -LiteralPath $path -Destination (Join-Path $script:LogDir 'Ket-qua-moi-nhat.txt') -Force
        Write-Log ('Tom tat loi (dan cho AI): ' + $path) 'INFO'
    } catch { }
}

function Show-FinalSummary {
    Write-Section 'Summary'
    $elapsed = (Get-Date) - $script:StartedAt
    Write-Log ("Elapsed: {0:hh\:mm\:ss}" -f $elapsed) 'INFO'
    Write-Log ("Log file: {0}" -f $script:LogFile) 'INFO'
    Write-Log ("Backup folder: {0}" -f $script:BackupRoot) 'INFO'

    # XML overrides summary
    $xmlRows = @($script:StepRows | Where-Object { $_.Name -like 'XML override*' -or $_.Name -like 'Chờ tác vụ*' -or $_.Name -like 'Gỡ khoá*' -or $_.Name -like 'Nguồn điện: Balanced*' -or $_.Name -like 'SysMain' -or $_.Name -like 'Định vị: tắt mềm*' -or $_.Name -like 'Hotspot/ICS*' -or $_.Name -like 'Hoàn tác*' -or $_.Name -like 'Ảo hoá: bật*' })
    if ($xmlRows.Count -gt 0) {
        $completed = @($xmlRows | Where-Object Status -eq 'Completed')
        $skipped = @($xmlRows | Where-Object Status -eq 'Skipped')
        $failed = @($xmlRows | Where-Object Status -eq 'Failed')
        $exists = @($xmlRows | Where-Object Status -eq 'Exists')
        Write-Host ''
        Write-Host 'XML overrides (script wins over autounattend.xml):' -ForegroundColor Cyan
        Write-Host ("  Completed: {0}, Exists: {1}, Skipped: {2}, Failed: {3}" -f $completed.Count, $exists.Count, $skipped.Count, $failed.Count) -ForegroundColor Gray
        foreach ($r in $completed) { Write-Host ("  + " + $r.Detail) -ForegroundColor Green }
        foreach ($r in $failed) { Write-Host ("  - " + $r.Detail) -ForegroundColor Red }
    }

    # Account summary
    $acctRows = @($script:StepRows | Where-Object { $_.Name -like 'Tài khoản*' -or $_.Name -like 'Mật khẩu:*' -or $_.Name -like 'Đổi tên tài khoản*' -or $_.Name -like 'Hết hạn mật khẩu:*' -or $_.Name -like 'Tên máy*' })
    if ($acctRows.Count -gt 0) {
        Write-Host ''
        Write-Host 'Local account (account.txt):' -ForegroundColor Cyan
        foreach ($r in $acctRows) {
            if ($r.Status -eq 'Completed') { Write-Host ("  + " + $r.Name + ': ' + $r.Detail) -ForegroundColor Green }
            elseif ($r.Status -eq 'Planned') { Write-Host ("  ~ " + $r.Name + ': ' + $r.Detail) -ForegroundColor Yellow }
            elseif ($r.Status -eq 'Failed') { Write-Host ("  - " + $r.Name + ': ' + $r.Detail) -ForegroundColor Red }
            else { Write-Host ("  " + $r.Name + ': ' + $r.Detail) -ForegroundColor Gray }
        }
    }

    if ($script:Issues.Count -gt 0) {
        Write-Host ''
        Write-Host 'Issues that need attention:' -ForegroundColor Yellow
        foreach ($issue in $script:Issues) {
            Write-Host ("  - " + $issue) -ForegroundColor Yellow
        }
    } else {
        Write-Log 'No blocking issues were recorded.' 'OK'
    }

    if ($script:ManualActions.Count -gt 0) {
        Write-Host ''
        Write-Host 'Manual actions:' -ForegroundColor Cyan
        foreach ($action in $script:ManualActions) {
            Write-Host ("  - " + $action) -ForegroundColor Cyan
        }
    }

    Write-Host ''
    Write-Host 'Useful switches:' -ForegroundColor Gray
    Write-Host '  -Mode Plan       audit only (same as -DryRun)' -ForegroundColor Gray
    Write-Host '  -Offline         use bundled installers; fail if online-only apps are selected' -ForegroundColor Gray
    Write-Host '  -AllowPartialOffline  with -Offline, skip online-only apps explicitly' -ForegroundColor Gray
    Write-Host '  -SystemOnly      run only the Setup Windows tuning step' -ForegroundColor Gray
    Write-Host '  -ValorantSafe    disable Hyper-V/VMP/WSL/Sandbox (Valorant priority)' -ForegroundColor Gray
    Write-Host '  -EnableWSL       enable WSL2/VMP (may conflict with Vanguard)' -ForegroundColor Gray
    Write-Host '  -PowerPlan High  activate High performance after Setup Balanced' -ForegroundColor Gray
    Write-ResultFile
}

function Invoke-FinalReboot {
    if ($DryRun) { return }
    if (-not $script:ChangedSomething) {
        Write-Log 'No changes required a reboot.' 'INFO'
        return
    }
    if ($NoRestart) {
        Write-Log 'Reboot skipped (-NoRestart). Reboot before using GPU scheduling, WSL/Hyper-V or hibernate changes.' 'WARN'
        return
    }
    if ($NoPrompt) {
        Write-Log 'Reboot skipped because -NoPrompt was used. Reboot manually when convenient.' 'WARN'
        return
    }
    Write-Host ''
    $answer = Read-Host 'Reboot now? [y/N]'
    if ($answer -match '^(y|yes)$') {
        Write-Log 'Rebooting...' 'STEP'
        try { Stop-Transcript | Out-Null } catch { }
        Restart-Computer -Force
    } else {
        Write-Log 'Reboot postponed. Some changes need a restart.' 'WARN'
    }
}

# ===========================================================================
# Setup engine (embedded from the former setup library)
# AppEngine, LocalEngine, DataFolders, SetupReports and WindowsTuning are
# inlined here so Setup-PC.ps1 remains the single entry point.
# ===========================================================================

$script:WinGetHelperSource = @'
#requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory)][string]$RequestPath)
$ErrorActionPreference = 'Stop'
$request = Get-Content -LiteralPath $RequestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$process = $null; $stdoutFile = $null; $stderrFile = $null
$result = [ordered]@{ExitCode=1; ProcessId=0; Error=''}
try {
    $stdoutFile = [IO.File]::Open($request.Stdout, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    $stderrFile = [IO.File]::Open($request.Stderr, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    $start = New-Object Diagnostics.ProcessStartInfo
    $start.FileName = [string]$request.Executable
    $start.Arguments = [string]$request.Arguments
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.WorkingDirectory = $env:SystemRoot
    $process = New-Object Diagnostics.Process
    $process.StartInfo = $start
    $null = $process.Start()
    $result.ProcessId = $process.Id
    [IO.File]::WriteAllText($request.State, ([pscustomobject]@{ProcessId=$process.Id} | ConvertTo-Json))
    $stdoutTask = $process.StandardOutput.BaseStream.CopyToAsync($stdoutFile)
    $stderrTask = $process.StandardError.BaseStream.CopyToAsync($stderrFile)
    $process.WaitForExit()
    $stdoutTask.GetAwaiter().GetResult()
    $stderrTask.GetAwaiter().GetResult()
    $result.ExitCode = [long]$process.ExitCode
} catch {
    $result.Error = $_.Exception.Message
} finally {
    if ($stdoutFile) { $stdoutFile.Dispose() }
    if ($stderrFile) { $stderrFile.Dispose() }
    if ($process) { $process.Dispose() }
}
if ($result.Error) { [IO.File]::AppendAllText($request.Stderr, $result.Error + [Environment]::NewLine) }
$temporaryResult = [string]$request.Result + '.tmp'
[IO.File]::WriteAllText($temporaryResult, ($result | ConvertTo-Json))
[IO.File]::Move($temporaryResult, [string]$request.Result)
'@


# ---- AppEngine.psm1 ----
function Get-ExitHex([long]$Code) {
    return ('0x{0:X8}' -f ($Code -band 4294967295L))
}

function ConvertTo-NativeArgument([string]$Value) {
    # Windows CommandLineToArgvW quoting; no cmd.exe / Invoke-Expression.
    if ($Value -notmatch '[\s"]' -and $Value.Length -gt 0) { return $Value }
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

function Invoke-WinGet {
    param([string[]]$Arguments, [string]$LogPrefix, [int]$TimeoutSeconds = 1800)
    $command = Get-Command winget.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
    $stdout = $LogPrefix + '.stdout.txt'
    $stderr = $LogPrefix + '.stderr.txt'
    $argumentText = ($Arguments | ForEach-Object { ConvertTo-NativeArgument $_ }) -join ' '
    # A detached logger uses literal .NET file paths. Start-Process redirection
    # treats square brackets in USB/folder names as wildcards on Windows.
    # The helper keeps collecting output if the caller reaches its timeout.
    $requestPath = $LogPrefix + '.request.json'
    $resultPath = $LogPrefix + '.exit.json'
    $statePath = $LogPrefix + '.process.json'
    [IO.File]::WriteAllText($requestPath, (@{
        Executable=$command.Source; Arguments=$argumentText; Stdout=$stdout; Stderr=$stderr
        Result=$resultPath; State=$statePath
    } | ConvertTo-Json))
    $helper = $script:WinGetHelperPath
    $hostPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $helperArguments = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File ' + (ConvertTo-NativeArgument $helper) + ' -RequestPath ' + (ConvertTo-NativeArgument $requestPath)
    $process = Start-Process -FilePath $hostPath -ArgumentList $helperArguments -PassThru -WindowStyle Hidden -WorkingDirectory $env:SystemRoot
    $null = $process.Handle
    $completed = $process.WaitForExit($TimeoutSeconds * 1000)
    if ($completed) { $process.WaitForExit(); $process.Refresh() }
    $code = $null
    $processId = $process.Id
    if (Test-Path -LiteralPath $statePath) {
        try { $processId = [int](Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json).ProcessId } catch { }
    }
    if ($completed) {
        if (-not (Test-Path -LiteralPath $resultPath)) { throw ('WinGet logger did not complete. Inspect: ' + $requestPath) }
        $completion = Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $code = [long]$completion.ExitCode
    }
    $content = @()
    foreach ($path in @($stdout, $stderr)) {
        if (Test-Path -LiteralPath $path) { $content += Get-Content -LiteralPath $path -Raw -ErrorAction SilentlyContinue }
    }
    # Never kill an installer or start a second attempt after an uncertain timeout.
    [pscustomobject]@{
        ExitCode = $code
        Hex = if ($completed) { Get-ExitHex $code } else { 'TIMEOUT' }
        TimedOut = (-not $completed)
        ProcessId = $processId
        Text = ($content -join "`n")
        Log = $stdout
    }
}

function Read-AppCatalog([string]$Path) {
    $catalog = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($catalog.schemaVersion -ne 1) { throw 'Unsupported catalog schemaVersion.' }
    $keys = @{}; $identities = @{}
    foreach ($app in @($catalog.apps)) {
        foreach ($field in @('key','id','name','publisher','source','group','enabled','officialUrl','notes')) {
            if (-not $app.PSObject.Properties[$field]) { throw "Missing catalog field: $field" }
        }
        if ($app.key -notmatch '^[A-Za-z0-9][A-Za-z0-9.+_-]*$') { throw "Invalid key: $($app.key)" }
        if ($keys.ContainsKey($app.key)) { throw "Duplicate key: $($app.key)" }
        $keys[$app.key] = $true
        if ($app.enabled -isnot [bool]) { throw "enabled must be a JSON boolean: $($app.key)" }
        if ($app.source -notin @('winget','msstore','manual')) { throw "Invalid source: $($app.key)" }
        if ($app.source -ne 'manual') {
            if ($app.id -notmatch '^[A-Za-z0-9][A-Za-z0-9.+_-]*$') { throw "Invalid package ID: $($app.key)" }
            $identity = $app.source + ':' + $app.id
            if ($identities.ContainsKey($identity)) { throw "Duplicate source/ID: $identity" }
            $identities[$identity] = $true
        }
        if ($app.officialUrl) {
            $uri = [uri]$app.officialUrl
            if (-not $uri.IsAbsoluteUri -or $uri.Scheme -ne 'https') { throw "Official URL must use HTTPS: $($app.key)" }
        }
    }
    return @($catalog.apps)
}

function Invoke-CatalogApp {
    param(
        [object]$App,
        [ValidateSet('Plan','Check','Install','Update','Download')][string]$Mode,
        [string]$RunDirectory,
        [string]$CacheDirectory,
        [int]$TimeoutSeconds = 1800,
        [switch]$IncludeUnknown,
        [scriptblock]$Runner = { param($a,$p,$t) Invoke-WinGet -Arguments $a -LogPrefix $p -TimeoutSeconds $t }
    )
    $row = [ordered]@{
        Key=$App.key; Name=$App.name; Id=$App.id; Source=$App.source; Group=$App.group
        Mode=$Mode; Status='Pending'; ExitCode=''; Detail=''; OfficialUrl=$App.officialUrl
        Log=''; CachePath=''; StopBatch=$false; Time=(Get-Date).ToString('o')
    }
    if ($Mode -eq 'Plan') {
        $row.Status='Planned'; $row.Detail=$App.notes
        return [pscustomobject]$row
    }
    if ($App.source -eq 'manual') {
        $row.Status='ManualRequired'; $row.Detail=$App.notes
        return [pscustomobject]$row
    }
    $manifestPath = ''
    if ($App.PSObject.Properties['manifest'] -and $App.manifest) {
        $manifestPath = Resolve-HybridPayloadPath $script:DataRoot ([string]$App.manifest)
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
            $row.Status='MissingInstaller'; $row.Detail=('WinGet manifest not found: ' + $manifestPath)
            return [pscustomobject]$row
        }
    }
    $base = @('--id',$App.id,'--exact','--source',$App.source,'--accept-source-agreements','--disable-interactivity')
    $prefix = Join-Path $RunDirectory $App.key
    if (-not $manifestPath) {
        # show is metadata-only. An error here is never interpreted as "already current".
        $show = & $Runner (@('show') + $base) ($prefix + '-show') 180
        $row.ExitCode=$show.Hex; $row.Log=$show.Log
        if ($show.TimedOut) {
            $row.Status='TimedOut'; $row.StopBatch=$true; $row.Detail="Metadata query still running (PID $($show.ProcessId)). Inspect it before rerunning."
            return [pscustomobject]$row
        }
        if ($show.Hex -ne '0x00000000') {
            $row.Status='CatalogError'; $row.Detail='Cannot resolve exact ID in the selected source. See raw log; do not substitute a similar name.'
            return [pscustomobject]$row
        }
        if ($Mode -eq 'Check') {
            $row.Status='Available'; $row.Detail='Exact ID resolved. Raw show log contains current publisher, version and installer details; no installer was downloaded.'
            return [pscustomobject]$row
        }
        if ($Mode -eq 'Download' -and $App.source -eq 'msstore') {
            $row.Status='ManualRequired'; $row.Detail='Store offline licensing/authentication needs a separate workflow. Install this app online using Install mode.'
            return [pscustomobject]$row
        }
    } elseif ($Mode -eq 'Check') {
        $row.Status='Available'; $row.Detail='Pinned WinGet manifest found; no installer was downloaded.'
        return [pscustomobject]$row
    } elseif ($Mode -eq 'Download') {
        $row.Status='ManualRequired'; $row.Detail='Pinned WinGet manifests are installed online; use Install mode.'
        return [pscustomobject]$row
    } elseif ($Mode -eq 'Update') {
        $row.Status='NoApplicableUpdate'; $row.Detail='Pinned WinGet manifest controls the version; update the manifest file when the vendor publishes a new build.'
        return [pscustomobject]$row
    }
    $verb = 'download'
    if ($Mode -ne 'Download') {
        $list = & $Runner (@('list') + $base) ($prefix + '-before') 180
        $row.ExitCode=$list.Hex; $row.Log=$list.Log
        if ($list.TimedOut) {
            $row.Status='TimedOut'; $row.StopBatch=$true; $row.Detail="Detection timed out (PID $($list.ProcessId)); no installation started."
            return [pscustomobject]$row
        }
        if ($list.Hex -eq '0x00000000') {
            if ($Mode -eq 'Install') {
                $row.Status='AlreadyInstalled'; $row.Detail='Exact ID detected. Use Update mode to request an upgrade.'
                return [pscustomobject]$row
            }
            $verb='upgrade'
        } elseif ($list.Hex -eq '0x8A150014') {
            if ($Mode -eq 'Update') {
                $row.Status='NotInstalled'; $row.Detail='Update mode does not install missing apps.'
                return [pscustomobject]$row
            }
            $verb='install'
        } else {
            $row.Status='DetectionError'; $row.Detail='Detection failed; not treated as app absent or app current.'
            return [pscustomobject]$row
        }
    }
    if ($manifestPath) {
        $arguments = @('install','--manifest',$manifestPath,'--accept-package-agreements','--accept-source-agreements','--disable-interactivity','--silent')
    } else {
        $arguments = @($verb) + $base + @('--accept-package-agreements')
        if ($Mode -eq 'Download') {
            $destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath((Join-Path $CacheDirectory ($App.key + '/' + (Split-Path $RunDirectory -Leaf))))
            $null = New-Item -ItemType Directory -Path $destination -Force
            $row.CachePath=$destination
            # No global --architecture x64; this broke x86-only packages such as Zalo.
            $arguments += @('--download-directory',$destination)
        } else {
            if ($verb -eq 'install' -and $App.PSObject.Properties['override'] -and $App.override) {
                $arguments += @('--override', [string]$App.override)
            } else { $arguments += '--silent' }
            if ($verb -eq 'upgrade' -and $IncludeUnknown) { $arguments += '--include-unknown' }
        }
    }
    # Exactly one mutating invocation. No "probe upgrade", no automatic retry of installers.
    $result = & $Runner $arguments ($prefix + '-' + $verb) $TimeoutSeconds
    $row.ExitCode=$result.Hex; $row.Log=$result.Log
    if ($result.TimedOut) {
        $row.Status='TimedOut'; $row.StopBatch=$true
        $row.Detail="PID $($result.ProcessId) exceeded timeout. It was NOT killed. Batch stopped; check the process and child installers before running again."
        return [pscustomobject]$row
    }
    if ($result.Hex -eq '0x8A15002B' -and $verb -eq 'upgrade') {
        $row.Status='NoApplicableUpdate'; $row.Detail='WinGet found no applicable update; this does not prove the newest vendor release is installed.'
        return [pscustomobject]$row
    }
    if ($result.Hex -in @('0x00000BC2','0x00000669','0x8A150109','0x8A15010A','0x8A15010B')) {
        $row.Status='RebootRequired'
        # Only an installer that is actually rebooting the machine stops the batch.
        $row.StopBatch=($result.Hex -in @('0x00000669','0x8A15010B'))
        $row.Detail='Reboot required. Restart after the batch, then verify this app.'
        return [pscustomobject]$row
    }
    if ($result.Hex -ne '0x00000000') {
        $row.Status='Failed'; $row.Detail='Command failed. Inspect raw log and official URL. Hash, signature, source or policy checks are never bypassed.'
        return [pscustomobject]$row
    }
    if ($Mode -eq 'Download') {
        $files = @(Get-ChildItem -LiteralPath $row.CachePath -File -Recurse)
        if ($files.Count -eq 0) {
            $row.Status='VerificationPending'; $row.Detail='Download returned success but no files were found.'
        } else {
            $hashes = @($files | ForEach-Object {
                [pscustomobject]@{ File=$_.FullName.Substring($row.CachePath.Length + 1); Bytes=$_.Length; SHA256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }
            })
            ConvertTo-Json -InputObject $hashes -Depth 5 | Set-Content -LiteralPath (Join-Path $row.CachePath 'SHA256.json') -Encoding UTF8
            $row.Status='Downloaded'; $row.Detail='Files and SHA256 inventory saved. Download mode does not install and does not guarantee a fully offline installer.'
        }
        return [pscustomobject]$row
    }
    $after = & $Runner (@('list') + $base) ($prefix + '-after') 180
    if ($after.TimedOut) {
        $row.Status='VerificationPending'; $row.StopBatch=$true
        $row.Detail="Installation returned success; verification timed out (PID $($after.ProcessId))."
    } elseif ($after.Hex -ne '0x00000000') {
        $row.Status='VerificationPending'; $row.StopBatch=$true; $row.Detail='Installation returned success but exact ID was not detected afterwards. Review before retrying.'
    } else {
        $row.Status=if ($verb -eq 'install') { 'Installed' } else { 'Updated' }
        $row.Detail=if ($manifestPath) {
            'Pinned WinGet manifest returned success and exact ID is present. Raw before/after logs retained; app login and functionality were not tested.'
        } else {
            'WinGet returned success and exact ID is present. Raw before/after logs retained; app login and functionality were not tested.'
        }
    }
    return [pscustomobject]$row
}

function Write-AppReports {
    param([object[]]$Rows, [string]$Directory)
    # Atomic JSON checkpoint, unique run folder. No stale "success cache" drives decisions.
    $temp = Join-Path $Directory 'results.tmp'
    ConvertTo-Json -InputObject @($Rows) -Depth 6 | Set-Content -LiteralPath $temp -Encoding UTF8
    Move-Item -LiteralPath $temp -Destination (Join-Path $Directory 'results.json') -Force
    $Rows | Export-Csv -LiteralPath (Join-Path $Directory 'results.csv') -NoTypeInformation -Encoding UTF8
    $style='<meta charset="utf-8"><style>body{font:15px system-ui;margin:32px;color:#172033}table{border-collapse:collapse;width:100%}td,th{padding:10px;border:1px solid #dce2eb;text-align:left;vertical-align:top}th{background:#edf3fa}td{overflow-wrap:anywhere}h1{font-size:26px}</style>'
    $Rows | Select-Object Name,Id,Source,Mode,Status,ExitCode,Detail,OfficialUrl,Log,CachePath |
        ConvertTo-Html -Title 'Setup-PC - application report' -Head $style -PreContent '<h1>Setup-PC - application report</h1><p>See raw logs for version, publisher and installer diagnostics.</p>' |
        Set-Content -LiteralPath (Join-Path $Directory 'report.html') -Encoding UTF8
}

# ---- LocalEngine.psm1 ----
function Get-HybridField($Object,[string]$Name,$Default=$null) {
    if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) { return $Object.$Name }
    return $Default
}

function Get-HybridSnapshot {
    $arp=@(Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue | Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName })
    $appx=@(); $appxError=''
    try { $appx=@(Get-AppxPackage -ErrorAction Stop) } catch { $appxError=$_.Exception.Message }
    $shortcuts=New-Object 'System.Collections.Generic.List[object]'
    $shell=New-Object -ComObject WScript.Shell
    foreach($folder in @([Environment]::GetFolderPath('Programs'),[Environment]::GetFolderPath('CommonPrograms'),[Environment]::GetFolderPath('Desktop'))) {
        if(-not $folder -or -not (Test-Path -LiteralPath $folder)){continue}
        foreach($file in @(Get-ChildItem -LiteralPath $folder -Recurse -File -Filter '*.lnk' -ErrorAction SilentlyContinue)) {
            try { $link=$shell.CreateShortcut($file.FullName); if($link.TargetPath -and (Test-Path -LiteralPath $link.TargetPath -PathType Leaf)){$shortcuts.Add([pscustomobject]@{Name=$file.BaseName;Target=$link.TargetPath})} } catch { }
        }
    }
    $machine=$null; try{$machine=Get-CimInstance Win32_ComputerSystem -ErrorAction Stop}catch{}
    $drivers=@();try{$drivers=@(Get-CimInstance Win32_PnPSignedDriver -ErrorAction Stop|Where-Object {$_.DeviceName -match 'ASUS System Control|Virtual Display|FiiO|NVIDIA'}|Select-Object DeviceName,DriverVersion,InfName)}catch{}
    [pscustomobject]@{Arp=$arp;Appx=$appx;AppxError=$appxError;Shortcuts=$shortcuts.ToArray();Machine=$machine;Drivers=$drivers}
}

function Find-HybridInstalled {
    param($Entry,$Snapshot)
    $d=Get-HybridField $Entry 'detect'
    if(-not $d){return $false}
    $all=@(Get-HybridField $d 'allArp' @())
    if($all.Count -gt 0) {
        foreach($pattern in $all){if(@($Snapshot.Arp | Where-Object {$_.DisplayName -match $pattern}).Count -eq 0){return $false}}
        return $true
    }
    foreach($pattern in @(Get-HybridField $d 'arp' @())) {
        $publisher=Get-HybridField $d 'publisher' ''
        if(@($Snapshot.Arp | Where-Object { $_.DisplayName -match $pattern -and (-not $publisher -or ([string](Get-HybridField $_ 'Publisher' '')) -match $publisher) }).Count -gt 0){return $true}
    }
    foreach($package in @(Get-HybridField $d 'appx' @())) {if(@($Snapshot.Appx | Where-Object Name -eq $package).Count -gt 0){return $true}}
    foreach($pattern in @(Get-HybridField $d 'shortcuts' @())) {if(@($Snapshot.Shortcuts | Where-Object Name -match $pattern).Count -gt 0){return $true}}
    foreach($pattern in @(Get-HybridField $d 'drivers' @())) {if(@((Get-HybridField $Snapshot 'Drivers' @()) | Where-Object DeviceName -match $pattern).Count -gt 0){return $true}}
    foreach($path in @(Get-HybridField $d 'files' @())) {if(Test-Path -LiteralPath ([Environment]::ExpandEnvironmentVariables($path)) -PathType Leaf){return $true}}
    return $false
}

function Resolve-HybridPayloadPath {
    param([string]$Root,[string]$Relative)
    $base=[IO.Path]::GetFullPath($Root).TrimEnd('\','/')
    if([IO.Path]::IsPathRooted($Relative) -or $Relative -match '(^|[\\/])\.\.([\\/]|$)'){throw 'A payload path must remain inside Setup.'}
    $path=[IO.Path]::GetFullPath((Join-Path $base $Relative))
    if(-not $path.StartsWith($base+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Payload path escapes Setup.'}
    $cursor=$path
    while($cursor.Length -gt $base.Length){
        $item=Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
        if($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw ('Payload contains a link: '+$cursor)}
        $parent=[IO.Directory]::GetParent($cursor);if(-not $parent){break};$cursor=$parent.FullName
    }
    return $path
}

function Test-HybridPayload {
    param($Payload,[string]$Root)
    if(-not $Payload){return [pscustomobject]@{Ready=$false;Reason='No bundled installer.';File=''}}
    $files=@(Get-HybridField $Payload 'files' @())
    if($files.Count -eq 0){throw 'Bundled payload has no SHA256 inventory.'}
    if(@($files|Where-Object {$_.path -eq $Payload.file}).Count -ne 1){throw 'Payload entry point must be included exactly once in its SHA256 inventory.'}
    foreach($row in $files){
        $path=Resolve-HybridPayloadPath $Root ([string]$row.path)
        if(-not (Test-Path -LiteralPath $path -PathType Leaf)){return [pscustomobject]@{Ready=$false;Reason=('Missing bundled file: '+$row.path);File=''}}
        if($row.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ine $row.sha256){throw ('Bundled file failed SHA256: '+$row.path)}
        $signer=Get-HybridField $row 'signer' ''
        if($signer){
            $sig=Get-AuthenticodeSignature -LiteralPath $path
            if($sig.Status -ne 'Valid' -or -not $sig.SignerCertificate -or $sig.SignerCertificate.Subject -notmatch $signer){throw ('Bundled signer did not match: '+$row.path)}
        }
    }
    $file=Resolve-HybridPayloadPath $Root ([string]$Payload.file)
    if(-not (Test-Path -LiteralPath $file -PathType Leaf)){throw 'Payload entry point is missing.'}
    [pscustomobject]@{Ready=$true;Reason='Bundled file hashes and configured signatures verified.';File=$file}
}

function Invoke-HybridNative {
    param([string]$Executable,[string[]]$Arguments,[string]$WorkingDirectory,[int]$TimeoutSeconds=2700,[bool]$Elevate=$false,[string]$ReceiptPath)
    $start=New-Object Diagnostics.ProcessStartInfo
    $start.FileName=$Executable
    $start.Arguments=($Arguments | ForEach-Object {ConvertTo-NativeArgument ([string]$_)}) -join ' '
    $start.WorkingDirectory=$WorkingDirectory
    $start.UseShellExecute=$true
    $start.WindowStyle=[Diagnostics.ProcessWindowStyle]::Normal
    if($Elevate){$principal=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent());if(-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)){$start.Verb='runas'}}
    $p=New-Object Diagnostics.Process
    $p.StartInfo=$start
    try {
        $null=$p.Start();$pidValue=$p.Id;$null=$p.Handle
        if(-not $p.WaitForExit($TimeoutSeconds*1000)){
            $result=[pscustomobject]@{ExitCode=$null;TimedOut=$true;ProcessId=$pidValue;Error='Installer left running; inspect before a new attempt.'}
        }else{$p.WaitForExit();$result=[pscustomobject]@{ExitCode=[long]$p.ExitCode;TimedOut=$false;ProcessId=$pidValue;Error=''}}
    } catch {
        $code=1;if($_.Exception.InnerException -and $_.Exception.InnerException.PSObject.Properties['NativeErrorCode']){$code=$_.Exception.InnerException.NativeErrorCode}
        $result=[pscustomobject]@{ExitCode=[long]$code;TimedOut=$false;ProcessId=0;Error=$_.Exception.Message}
    } finally { $p.Dispose() }
    if($ReceiptPath){$result|ConvertTo-Json -Depth 4|Set-Content -LiteralPath $ReceiptPath -Encoding UTF8}
    return $result
}

function Expand-HybridArchive {
    param([string]$Archive,[string]$Destination)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $base=[IO.Path]::GetFullPath($Destination).TrimEnd('\')+'\'
    $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        foreach($entry in $zip.Entries){
            $name=$entry.FullName.Replace('/','\')
            if($name -match '(^|\\)\.\.(\\|$)' -or [IO.Path]::IsPathRooted($name) -or $name -match ':'){throw 'Unsafe path in portable archive.'}
            $path=[IO.Path]::GetFullPath((Join-Path $Destination $name))
            if(-not $path.StartsWith($base,[StringComparison]::OrdinalIgnoreCase)){throw 'Portable archive escapes destination.'}
            $mode=($entry.ExternalAttributes -shr 16) -band 61440
            if($mode -eq 40960){throw 'Links in portable archives are not supported.'}
        }
        foreach($entry in $zip.Entries){
            $name=$entry.FullName.Replace('/','\');$path=[IO.Path]::GetFullPath((Join-Path $Destination $name))
            if(-not $entry.Name){$null=[IO.Directory]::CreateDirectory($path);continue}
            $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
            if(Test-Path -LiteralPath $path){throw ('Portable extraction would overwrite an existing file: '+$path)}
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$path,$false)
        }
    }finally{$zip.Dispose()}
}

function Install-HybridPortable {
    param($Entry,$Payload,[string]$Root,[string]$RunDirectory,[string]$ProgramsDirectory,[string]$ShortcutDirectory)
    $destination=[Environment]::ExpandEnvironmentVariables([string]$Payload.destination)
    if(-not $ProgramsDirectory){$ProgramsDirectory=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Programs'}
    $base=[IO.Path]::GetFullPath($ProgramsDirectory)
    $destination=[IO.Path]::GetFullPath($destination)
    if(-not $destination.StartsWith($base.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Portable target must be under the current user Programs directory.'}
    $launch=Resolve-HybridPayloadPath $destination ([string]$Payload.launch)
    if(Test-Path -LiteralPath $launch -PathType Leaf){return [pscustomobject]@{Status='AlreadyInstalled';Detail='Portable app already exists. Existing files and settings retained.';File=$launch}}
    if(Test-Path -LiteralPath $destination){throw 'Portable target exists without its expected app. Inspect before merging files.'}
    $cursor=$destination
    while($cursor.Length -ge $base.Length){$i=Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue;if($i -and ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Portable target contains a link.'};$parent=[IO.Directory]::GetParent($cursor);if(-not $parent){break};$cursor=$parent.FullName}
    $null=[IO.Directory]::CreateDirectory($destination)
    if($Payload.kind -eq 'portableZip'){
        Expand-HybridArchive -Archive (Resolve-HybridPayloadPath $Root $Payload.file) -Destination $destination
    }else{
        $payloadRoot=Resolve-HybridPayloadPath $Root $Payload.payloadRoot
        foreach($row in $Payload.files){
            $source=Resolve-HybridPayloadPath $Root $row.path
            if(-not $source.StartsWith($payloadRoot.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Portable file is outside its declared payload root.'}
            $relative=$source.Substring($payloadRoot.Length).TrimStart('\')
            $target=Join-Path $destination $relative
            $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
            [IO.File]::Copy($source,$target,$false)
            if((Get-FileHash -LiteralPath $target).Hash -ine $row.sha256){throw 'Portable copy failed verification.'}
        }
    }
    if(-not (Test-Path -LiteralPath $launch -PathType Leaf)){throw 'Expected portable executable was not extracted.'}
    $menu=if($ShortcutDirectory){$ShortcutDirectory}else{Join-Path ([Environment]::GetFolderPath('Programs')) 'Setup Apps'}
    $null=[IO.Directory]::CreateDirectory($menu)
    $shell=New-Object -ComObject WScript.Shell
    $shortcutName=[regex]::Replace([string]$Entry.name,'[<>:"/\\|?*]','_')
    $link=$shell.CreateShortcut((Join-Path $menu ($shortcutName+'.lnk')))
    $link.TargetPath=$launch;$link.WorkingDirectory=[IO.Path]::GetDirectoryName($launch);$link.Save()
    return [pscustomobject]@{Status='Installed';Detail='Portable files verified and Start menu shortcut created.';File=$launch}
}

function New-HybridRow {
    param($Entry,[string]$Mode)
    [pscustomobject][ordered]@{Key=$Entry.key;Name=$Entry.name;Id=[string](Get-HybridField (Get-HybridField $Entry 'online') 'id' '');Source='hybrid';Group=$Entry.group;Mode=$Mode;Status='Pending';ExitCode='';Detail='';OfficialUrl=[string](Get-HybridField $Entry 'officialUrl' '');Log='';CachePath='';StopBatch=$false;Time=(Get-Date).ToString('o')}
}

function Get-HybridStatusText {
    param([string]$Status)
    $names=@{
        Planned='Xem trước';Available='Có gói cài bằng lệnh';LocalReady='Bộ cài kèm đã kiểm tra';
        AlreadyInstalled='Đã có, bỏ qua';Installed='Đã cài và nhận diện';Updated='Đã cập nhật';
        Downloaded='Đã tải file';NotInstalled='Chưa cài, bỏ qua cập nhật';NoApplicableUpdate='Chưa có bản cập nhật phù hợp';
        NoLocalUpdate='Giữ bản đang cài, không dùng bộ cài cũ';ManagedByWindows='Thành phần do Windows/OEM quản lý';
        NeedsWindowsComponent='Cần phục hồi từ Windows/OEM';NeedsLauncher='Cần hoàn tất trong trình tải game';
        NeedsSource='Chưa có nguồn cài dùng được';MissingInstaller='Thiếu file trong bộ Setup';
        NotForThisHardware='Bỏ qua: khác mẫu máy';Cancelled='Đã hủy yêu cầu quyền quản trị';
        RebootRequired='Cần khởi động lại, đã dừng lượt cài';TimedOut='Quá thời gian, đã dừng để kiểm tra';
        VerificationPending='Chưa xác minh xong, đã dừng lượt cài';VerificationFailed='File hoặc kiểm tra không đạt';
        DetectionError='Không đọc được trạng thái app';DependencyFailed='Cần cài app phụ thuộc trước';
        Failed='Cài/cập nhật chưa thành công';CatalogError='Không tìm được đúng gói trong nguồn';
        ManualRequired='Cần thao tác riêng trong Store';NotRun='Chưa chạy vì lượt cài đã dừng';Pending='Đang chờ'
    }
    if($names.ContainsKey($Status)){return $names[$Status]};return $Status
}

function Write-HybridReports {
    param([object[]]$Rows,[string]$Directory,[object[]]$Entries=@())
    Write-AppReports -Rows $Rows -Directory $Directory
    $display=foreach($row in $Rows){
        $entry=@($Entries|Where-Object key -eq $row.Key|Select-Object -First 1)
        $note=if($entry.Count){[string]$entry[0].note}else{''}
        $route=switch($row.Source){'winget'{'Lệnh WinGet'}'msstore'{'Lệnh Microsoft Store'}'bundled'{'File đi kèm Setup'}default{'Theo danh mục Setup'}}
        [pscustomobject][ordered]@{'Ứng dụng'=$row.Name;'Trạng thái'=(Get-HybridStatusText $row.Status);'Cách cài'=$route;'Ghi chú / bước tiếp theo'=$note;'Chi tiết kiểm tra'=$row.Detail;'Nhật ký'=$row.Log}
    }
    $head='<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><style>body{font:15px/1.6 "Segoe UI",sans-serif;margin:24px;color:#172033}h1{font-size:25px}table{border-collapse:collapse;width:100%}td,th{padding:10px;border-bottom:1px solid #dce2eb;text-align:left;vertical-align:top;overflow-wrap:anywhere}th{background:#edf3fa}p{max-width:1000px}</style>'
    $display|ConvertTo-Html -Title 'Setup-PC - Kết quả ứng dụng' -Head $head -PreContent '<h1>Setup-PC — Kết quả ứng dụng</h1><p>Ứng dụng đã có sẽ được bỏ qua khi cài. Game còn cần đăng nhập và tải dữ liệu trong launcher. Nếu có yêu cầu khởi động lại hoặc chưa xác minh xong, xem dòng tương ứng trước khi chạy tiếp. Chế độ kiểm tra chỉ kiểm tra nguồn/file, không chứng minh mọi bộ cài đã chạy trên Windows mới.</p>'|Set-Content -LiteralPath (Join-Path $Directory 'report.html') -Encoding UTF8
}

function Invoke-HybridUrlEntry {
    param($Entry,$Online,[ValidateSet('Plan','Check','Install','Update','Download')][string]$Mode,[string]$RunDirectory,[string]$CacheDirectory,[int]$TimeoutSeconds=2700,
        [scriptblock]$SnapshotProvider={Get-HybridSnapshot},
        [scriptblock]$NativeRunner={param($e,$a,$w,$t,$u,$r) Invoke-HybridNative -Executable $e -Arguments $a -WorkingDirectory $w -TimeoutSeconds $t -Elevate $u -ReceiptPath $r})
    $row=New-HybridRow $Entry $Mode
    try {
        $snapshot=& $SnapshotProvider $false
        $installed=Find-HybridInstalled $Entry $snapshot
        if($Mode -eq 'Install' -and $installed){$row.Status='AlreadyInstalled';$row.Detail='Detected on this Windows account; no reinstall requested.';return $row}
        if($Mode -eq 'Update' -and -not $installed){$row.Status='NotInstalled';$row.Detail='Update does not install missing apps.';return $row}
        $model=Get-HybridField $Entry 'modelRegex' ''
        if($model -and (-not $snapshot.Machine -or ([string]$snapshot.Machine.Model) -notmatch $model)){$row.Status='NotForThisHardware';$row.Detail='Hardware model could not be confirmed.';return $row}
        $fileName=[string]$Online.fileName
        if($fileName -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$'){throw 'URL package file name is unsafe.'}
        $dest=Join-Path $CacheDirectory $fileName
        $row.Source='url'
        if($Mode -eq 'Plan'){$row.Status='Planned';$row.Detail='Versioned HTTPS package pinned by SHA256; downloaded only during Apply/Check.';return $row}
        if(-not (Invoke-Download -Url ([string]$Online.url) -OutFile $dest -Sha256 ([string]$Online.sha256))){
            $row.Status='Failed';$row.Detail='Download failed or SHA256 did not match; the installer was not started.';return $row
        }
        $signer=[string](Get-HybridField $Online 'signer' '')
        if($signer){
            $sig=Get-AuthenticodeSignature -LiteralPath $dest
            if($sig.Status -ne 'Valid' -or -not $sig.SignerCertificate -or $sig.SignerCertificate.Subject -notmatch $signer){throw ('Downloaded signer did not match: '+$fileName)}
        }
        $row.CachePath=$dest
        if($Mode -in @('Check','Download')){$row.Status='Downloaded';$row.Detail='Downloaded file matched the pinned SHA256 and configured signer.';return $row}
        $file=$dest;$arguments=@(Get-HybridField $Online 'arguments' @());$elevate=[bool](Get-HybridField $Online 'elevate' $false)
        $kind=[string](Get-HybridField $Online 'kind' 'exe')
        if($kind -eq 'msi'){$arguments=@('/i',$file,'/qn','/norestart','/L*v',(Join-Path $RunDirectory ($Entry.key+'-msi.log')))+$arguments;$file=Join-Path $env:SystemRoot 'System32\msiexec.exe';$elevate=$true}
        elseif($kind -eq 'zipInstaller'){
            $extract=Join-Path $RunDirectory ($Entry.key+'-installer');$null=[IO.Directory]::CreateDirectory($extract)
            Expand-HybridArchive $dest $extract
            $file=Resolve-HybridPayloadPath $extract ([string]$Online.launch)
            if(-not (Test-Path -LiteralPath $file -PathType Leaf)){throw 'ZIP installer entry point missing.'}
        }
        elseif($kind -ne 'exe'){throw 'Unsupported URL installer kind.'}
        $receipt=Join-Path $RunDirectory ($Entry.key+'-process.json');$row.Log=$receipt
        $workingDirectory=if($kind -eq 'zipInstaller'){[IO.Path]::GetDirectoryName($file)}else{[IO.Path]::GetDirectoryName($dest)}
        $result=& $NativeRunner $file $arguments $workingDirectory $TimeoutSeconds $elevate $receipt
        if($result.TimedOut){$row.Status='TimedOut';$row.StopBatch=$true;$row.Detail=('Installer left running, PID '+$result.ProcessId+'. Review it before a new run.');return $row}
        $row.ExitCode=[string]$result.ExitCode
        if($result.ExitCode -in @(3010,1641)){$row.Status='RebootRequired';$row.StopBatch=($result.ExitCode -eq 1641);$row.Detail='Installer requests restart. Restart after the batch, then verify this app.';return $row}
        if($result.ExitCode -eq 1223){$row.Status='Cancelled';$row.Detail='Windows administrator consent was cancelled.';return $row}
        if($result.ExitCode -ne 0){$row.Status='Failed';$row.Detail=('Downloaded installer returned '+$result.ExitCode+'. '+$result.Error);return $row}
        for($i=0;$i -lt 7;$i++){
            if(Find-HybridInstalled $Entry (& $SnapshotProvider $true)){$row.Status='Installed';$row.Detail='Downloaded installer returned success and app detection passed. '+[string](Get-HybridField $Entry 'afterInstall' '');return $row}
            if($i -lt 6){Start-Sleep -Seconds 2}
        }
        $row.Status='VerificationPending';$row.StopBatch=$true;$row.Detail='Installer returned success but app is not yet detected. Inspect before retrying; no second installer was started.'
        return $row
    }catch{$row.Status='VerificationFailed';$row.StopBatch=$true;$row.Detail=$_.Exception.Message;return $row}
}

function Invoke-HybridEntry {
    param($Entry,[ValidateSet('Plan','Check','Install','Update','Download')][string]$Mode,[string]$Root,[string]$RunDirectory,[string]$CacheDirectory,[bool]$OnlineReady=$true,[int]$TimeoutSeconds=2700,
        [scriptblock]$SnapshotProvider={Get-HybridSnapshot},
        [scriptblock]$WingetRunner={param($a,$p,$t) Invoke-WinGet -Arguments $a -LogPrefix $p -TimeoutSeconds $t},
        [scriptblock]$NativeRunner={param($e,$a,$w,$t,$u,$r) Invoke-HybridNative -Executable $e -Arguments $a -WorkingDirectory $w -TimeoutSeconds $t -Elevate $u -ReceiptPath $r})
    $row=New-HybridRow $Entry $Mode
    $online=Get-HybridField $Entry 'online';$payload=Get-HybridField $Entry 'fallback'
    if($Mode -eq 'Plan'){
        try {
            $kind=Get-HybridField $Entry 'kind' 'app'
            $model=Get-HybridField $Entry 'modelRegex' ''
            if($model){
                $snapshot=& $SnapshotProvider $false
                if(-not $snapshot.Machine -or ([string]$snapshot.Machine.Model) -notmatch $model){$row.Status='NotForThisHardware';$row.Detail='Hardware model could not be confirmed.';return $row}
            }
            if($online){
                if($online.source -eq 'url'){
                    if(([string]$online.url) -notmatch '^https://' -or ([string]$online.sha256) -notmatch '^[a-fA-F0-9]{64}$'){
                        $row.Status='CatalogError';$row.Detail='URL package must use an https URL and a pinned SHA256.';return $row
                    }
                    $row.Status='Planned';$row.Detail='Versioned HTTPS package pinned by SHA256; downloaded only during Apply/Check.';return $row
                }
                if(-not $OnlineReady){$row.Status='NeedsSource';$row.Detail='Offline mode or unavailable package source; no bundled fallback is allowed.';return $row}
                $row.Status='Planned';$row.Detail='Online-only package; no bundled fallback is used.';return $row
            }
            if($payload){
                $checked=Test-HybridPayload $payload $Root
                if(-not $checked.Ready){$row.Status='MissingInstaller';$row.Detail=$checked.Reason;return $row}
                $row.Status='Planned';$row.Detail=$checked.Reason;return $row
            }
            $row.Status='Planned';$row.Detail=[string](Get-HybridField $Entry 'note' 'Launcher or Windows-managed component.')
            return $row
        } catch {
            $row.Status='VerificationFailed';$row.Detail=$_.Exception.Message;return $row
        }
    }
    try {
        $snapshot=& $SnapshotProvider $false
        $installed=Find-HybridInstalled $Entry $snapshot
        if($Mode -eq 'Install' -and $installed){$row.Status='AlreadyInstalled';$row.Detail='Detected on this Windows account; no reinstall requested.';return $row}
        if(-not $installed -and @(Get-HybridField (Get-HybridField $Entry 'detect') 'appx' @()).Count -gt 0 -and $snapshot.AppxError){$row.Status='DetectionError';$row.Detail='Cannot read installed Store apps. No installation was attempted.';return $row}
        if($Mode -eq 'Update' -and -not $installed -and -not ($online -and $OnlineReady)){$row.Status='NotInstalled';$row.Detail='Update does not install missing apps.';return $row}
        $model=Get-HybridField $Entry 'modelRegex' ''
        if($model -and (-not $snapshot.Machine -or ([string]$snapshot.Machine.Model) -notmatch $model)){$row.Status='NotForThisHardware';$row.Detail='Hardware model could not be confirmed for this bundled driver.';return $row}
        $onlineFailure=''
        if($online){
            if($online.source -eq 'url'){
                return (Invoke-HybridUrlEntry -Entry $Entry -Online $online -Mode $Mode -RunDirectory $RunDirectory -CacheDirectory $CacheDirectory -TimeoutSeconds $TimeoutSeconds -SnapshotProvider $SnapshotProvider -NativeRunner $NativeRunner)
            }
            if($OnlineReady){
                $app=[pscustomobject]@{key=$Entry.key;id=$online.id;name=$Entry.name;publisher=$online.publisher;source=$online.source;group=$Entry.group;enabled=$true;officialUrl=$Entry.officialUrl;notes='Exact reviewed command package.';manifest=$online.manifest;override=(Get-HybridField $online 'override' '')}
                $package=Invoke-CatalogApp -App $app -Mode $Mode -RunDirectory $RunDirectory -CacheDirectory $CacheDirectory -TimeoutSeconds $TimeoutSeconds -Runner $WingetRunner
                if($package.Status -notin @('CatalogError','ManualRequired')){
                    # Some installers register a valid app before WinGet correlates its ID.
                    # Independently verify the reviewed local detection, without retrying.
                    if($Mode -in @('Install','Update') -and $package.Status -eq 'VerificationPending' -and $package.ExitCode -eq '0x00000000' -and $package.Detail -eq 'Installation returned success but exact ID was not detected afterwards. Review before retrying.'){
                        for($verificationAttempt=0;$verificationAttempt -lt 7;$verificationAttempt++){
                            if(Find-HybridInstalled $Entry (& $SnapshotProvider $true)){
                                $package.Status=if($Mode -eq 'Update'){'Updated'}else{'Installed'}
                                $package.StopBatch=$false
                                $package.Detail='WinGet returned success; independent installed-app detection passed. Exact-ID correlation is not yet available. No second installer was started.'
                                break
                            }
                            if($verificationAttempt -lt 6){Start-Sleep -Seconds 2}
                        }
                    }
                    if($package.Status -in @('Installed','Updated') -and (Get-HybridField $Entry 'kind' 'app') -eq 'gameBootstrap'){$package.Status='NeedsLauncher';$package.Detail+=' Game launcher installed; sign in and finish game download in the launcher.'}
                    return $package
                }
                if($Mode -eq 'Download' -and $online.source -eq 'msstore'){return $package}
                $onlineFailure=$package.Detail
                # A failed or timed-out install is never followed by another installer.
            }else{
                $onlineFailure='Command package source unavailable. This app has an online package, so no bundled fallback is allowed.'
            }
            $row.Status='NeedsSource'
            $row.Detail=($onlineFailure+' '+[string](Get-HybridField $Entry 'note' '')).Trim()
            return $row
        }
        if($Mode -eq 'Update'){$row.Status='NoLocalUpdate';$row.Detail='No command update available. Existing app is retained; bundled installers never force a downgrade.';return $row}
        $kind=Get-HybridField $Entry 'kind' 'app'
        if(-not $payload){
            if($kind -eq 'windowsComponent'){
                $row.Status=if($installed){'ManagedByWindows'}else{'NeedsWindowsComponent'}
                $row.Detail=[string]$Entry.note
                return $row
            }
            if($kind -eq 'launcherGame'){
                $row.Status='NeedsLauncher';$row.Detail=[string]$Entry.note
                if($Mode -eq 'Install'){
                    $uri=[string](Get-HybridField $Entry 'launchUri' '')
                    $launcher=Get-HybridField $Entry 'launcher'
                    if($launcher){
                        $roots=@($snapshot.Arp|Where-Object {$_.DisplayName -match $launcher.arp}|ForEach-Object {Get-HybridField $_ 'InstallLocation' ''})
                        $roots+=@($launcher.paths|ForEach-Object {[Environment]::ExpandEnvironmentVariables($_)})
                        $launchFile=@($roots|Where-Object {$_}|ForEach-Object {Join-Path $_ $launcher.exe}|Where-Object {Test-Path -LiteralPath $_ -PathType Leaf}|Select-Object -First 1)
                        if($launchFile.Count -gt 0){$start=New-Object Diagnostics.ProcessStartInfo;$start.FileName=$launchFile[0];$start.UseShellExecute=$true;$null=[Diagnostics.Process]::Start($start);$row.Detail+=' Opened the installed launcher; game login/download is still required.';return $row}
                    }
                    if($uri -notmatch '^steam://install/[0-9]+$' -and $uri -notmatch '^https://(store\.steampowered\.com|www\.hoyoplay\.hoyoverse\.com|hoyoplay\.hoyoverse\.com)/'){throw 'Unreviewed launcher URI.'}
                    $start=New-Object Diagnostics.ProcessStartInfo;$start.FileName=$uri;$start.UseShellExecute=$true;$null=[Diagnostics.Process]::Start($start)
                    $row.Detail+=' Opened the official launcher; login/download completion is not reported as installed.'
                }
                return $row
            }
            $row.Status='NeedsSource';$row.Detail=($onlineFailure+' '+[string](Get-HybridField $Entry 'note' 'No verified bundled installer is available.')).Trim();return $row
        }
        $checked=Test-HybridPayload $payload $Root
        if(-not $checked.Ready){$row.Status='MissingInstaller';$row.Detail=$checked.Reason;return $row}
        $row.Source='bundled';$row.CachePath=$checked.File
        if($Mode -in @('Check','Download')){$row.Status='LocalReady';$row.Detail=$checked.Reason+' '+$onlineFailure;return $row}
        if($payload.kind -in @('portableZip','portableTree')){
            $portable=Install-HybridPortable $Entry $payload $Root $RunDirectory
            $row.Status=$portable.Status;$row.Detail=$portable.Detail;$row.CachePath=$portable.File;return $row
        }
        $file=$checked.File;$arguments=@(Get-HybridField $payload 'arguments' @());$elevate=[bool](Get-HybridField $payload 'elevate' $false)
        if($payload.kind -eq 'msi'){$arguments=@('/i',$file,'/qn','/norestart','/L*v',(Join-Path $RunDirectory ($Entry.key+'-msi.log')))+$arguments;$file=Join-Path $env:SystemRoot 'System32\msiexec.exe';$elevate=$true}
        elseif($payload.kind -eq 'zipInstaller'){
            $extract=Join-Path $RunDirectory ($Entry.key+'-installer');$null=[IO.Directory]::CreateDirectory($extract)
            Expand-HybridArchive $checked.File $extract
            $file=Resolve-HybridPayloadPath $extract $payload.launch
            if(-not (Test-Path -LiteralPath $file -PathType Leaf)){throw 'ZIP installer entry point missing.'}
        }
        elseif($payload.kind -ne 'exe'){throw 'Unsupported bundled installer kind.'}
        $receipt=Join-Path $RunDirectory ($Entry.key+'-process.json');$row.Log=$receipt
        $workingDirectory=if($payload.kind -eq 'zipInstaller'){[IO.Path]::GetDirectoryName($file)}else{[IO.Path]::GetDirectoryName($checked.File)}
        $result=& $NativeRunner $file $arguments $workingDirectory $TimeoutSeconds $elevate $receipt
        if($result.TimedOut){$row.Status='TimedOut';$row.StopBatch=$true;$row.Detail=('Installer left running, PID '+$result.ProcessId+'. Review it before a new run.');return $row}
        $row.ExitCode=[string]$result.ExitCode
        if($result.ExitCode -in @(3010,1641)){$row.Status='RebootRequired';$row.StopBatch=($result.ExitCode -eq 1641);$row.Detail='Installer requests restart. Restart after the batch, then verify this app.';return $row}
        if($result.ExitCode -eq 1223){$row.Status='Cancelled';$row.Detail='Windows administrator consent was cancelled.';return $row}
        if($result.ExitCode -ne 0){$row.Status='Failed';$row.Detail=('Bundled installer returned '+$result.ExitCode+'. '+$result.Error);return $row}
        $verified=$false
        for($i=0;$i -lt 7;$i++){
            if(Find-HybridInstalled $Entry (& $SnapshotProvider $true)){$verified=$true;break}
            if($i -lt 6){Start-Sleep -Seconds 2}
        }
        if($verified){
            if($kind -eq 'gameBootstrap'){$row.Status='NeedsLauncher';$row.Detail='Launcher setup completed and was detected. Sign in and finish downloading game data in the launcher; game completion is not yet verified.'}
            else{$row.Status='Installed';$row.Detail='Bundled installer returned success and app detection passed. '+[string](Get-HybridField $Entry 'afterInstall' '')}
        }
        else{$row.Status='VerificationPending';$row.StopBatch=$true;$row.Detail='Installer returned success but app is not yet detected. Inspect before retrying; no second installer was started.'}
        return $row
    }catch{$row.Status='VerificationFailed';$row.StopBatch=$true;$row.Detail=$_.Exception.Message;return $row}
}

# ---- DataFolders.psm1 ----
function Assert-PlainFolderPath {
    param([Parameter(Mandatory)][string]$Path)
    $full=[IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Path)).TrimEnd('\')
    if ($full -notmatch '^[A-Za-z]:\\.+' -or $full -eq $env:USERPROFILE) { throw "Use a specific local data folder: $full" }
    foreach ($reserved in @($env:SystemRoot,$env:ProgramFiles,${env:ProgramFiles(x86)},$env:ProgramData)) {
        if ($reserved -and ($full -ieq $reserved -or $full.StartsWith($reserved.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase))) {
            throw "System/program folder refused: $full"
        }
    }
    $cursor=$full
    while ($cursor) {
        $item=Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Reparse point refused: $cursor" }
        $parent=[IO.Directory]::GetParent($cursor)
        $cursor=if ($parent) { $parent.FullName } else { $null }
    }
    return $full
}

function Assert-FolderPair {
    param([string]$Source,[string]$Target)
    $s=Assert-PlainFolderPath $Source; $t=Assert-PlainFolderPath $Target
    if ($s -ieq $t) { return }
    if ($s.StartsWith($t+'\',[StringComparison]::OrdinalIgnoreCase) -or $t.StartsWith($s+'\',[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Source and target must not contain one another.'
    }
}

function Copy-DataTreeVerified {
    param([string]$Source,[string]$Target,[string]$Journal)
    $s=Assert-PlainFolderPath $Source; $t=Assert-PlainFolderPath $Target
    Assert-FolderPair $s $t
    if ($s -ieq $t) { return }
    if (-not (Test-Path -LiteralPath $s -PathType Container)) { throw "Source folder missing: $s" }
    $null=New-Item -ItemType Directory -Path $t -Force
    foreach ($item in @(Get-ChildItem -LiteralPath $s -Force -ErrorAction Stop)) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Source link requires manual review: $($item.FullName)" }
        $dest=Join-Path $t $item.Name
        $null=Assert-PlainFolderPath $dest
        if ($item.PSIsContainer) {
            if (Test-Path -LiteralPath $dest -PathType Leaf) {
                $dest=Join-Path $t ($item.Name+'.from-source-'+[guid]::NewGuid().ToString('N').Substring(0,8))
            }
            Copy-DataTreeVerified -Source $item.FullName -Target $dest -Journal $Journal
            continue
        }
        $before=(Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
        $status='Copied'
        if (Test-Path -LiteralPath $dest) {
            if ((Test-Path -LiteralPath $dest -PathType Leaf) -and (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -eq $before) {
                $status='IdenticalKept'
            } else {
                $dest=Join-Path $t ($item.BaseName+'.from-source-'+$before.Substring(0,12)+$item.Extension)
                $status='CollisionPreserved'
                if (Test-Path -LiteralPath $dest) {
                    if ((Test-Path -LiteralPath $dest -PathType Leaf) -and (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -eq $before) {
                        $status='IdenticalKept'
                    } else { $dest=Join-Path $t ($item.BaseName+'.from-source-'+[guid]::NewGuid().ToString('N')+$item.Extension) }
                }
            }
        }
        if ($status -ne 'IdenticalKept') {
            $inputStream=$null; $outputStream=$null
            try {
                # FileShare.Read prevents concurrent writers during this copy. CreateNew never overwrites a destination.
                $inputStream=[IO.File]::Open($item.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
                $outputStream=[IO.File]::Open($dest,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                $inputStream.CopyTo($outputStream)
            } finally {
                if ($outputStream) { $outputStream.Dispose() }
                if ($inputStream) { $inputStream.Dispose() }
            }
            $after=(Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
            if ($after -ne $before -or (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash -ne $before) {
                throw "Copy verification failed. Original retained: $($item.FullName)"
            }
            [IO.File]::SetLastWriteTimeUtc($dest,$item.LastWriteTimeUtc)
        }
        $record=[pscustomobject]@{Source=$item.FullName;Target=$dest;SHA256=$before;Status=$status}
        if ($Journal) { $record | ConvertTo-Json -Compress | Add-Content -LiteralPath $Journal -Encoding UTF8 }
    }
}

# ---- SetupReports.psm1 ----
function Write-SetupReport {
    param([string]$Directory,[string]$Title,[object[]]$Rows)
    $null=New-Item -ItemType Directory -Path $Directory -Force
    $encoding=New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText((Join-Path $Directory 'results.json'),(ConvertTo-Json -InputObject @($Rows) -Depth 14),$encoding)
    $Rows | Export-Csv -LiteralPath (Join-Path $Directory 'results.csv') -NoTypeInformation -Encoding UTF8
    $htmlRows=foreach ($row in $Rows) {
        '<tr><td>'+[Net.WebUtility]::HtmlEncode([string]$row.Name)+'</td><td>'+[Net.WebUtility]::HtmlEncode([string]$row.Status)+'</td><td>'+[Net.WebUtility]::HtmlEncode([string]$row.Detail)+'</td></tr>'
    }
    $html='<!doctype html><html lang="vi"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>'+[Net.WebUtility]::HtmlEncode($Title)+'</title><style>body{font:16px/1.55 Segoe UI,sans-serif;margin:32px;color:#15283e}table{width:100%;border-collapse:collapse}td,th{padding:10px;text-align:left;vertical-align:top;border:1px solid #cbd5df}th{background:#e7f1f4}h1{color:#096679}</style><h1>'+[Net.WebUtility]::HtmlEncode($Title)+'</h1><p>Planned = xem trước; Completed/Applied = lệnh hoàn tất; NeedsReview/Failed = cần xem log; NotApplicable/Skipped = bỏ qua có lý do; NotRun = chưa chạy.</p><table><tr><th>Bước</th><th>Kết quả</th><th>Chi tiết</th></tr>'+($htmlRows -join '')+'</table></html>'
    [IO.File]::WriteAllText((Join-Path $Directory 'report.html'),$html,$encoding)
}

# ---- WindowsTuning.psm1 ----
function Write-TuneSection { param([string]$Message) Write-Host ("`n== " + $Message + ' ==') }

function Write-Status { param([string]$Message) Add-TuningEvent 'Applied' $Message; Write-Host ('[OK] ' + $Message) }

function Write-SkipStatus { param([string]$Message) Add-TuningEvent 'NotApplicable' $Message; Write-Host ('[SKIP] ' + $Message) }

function Write-WarningStatus { param([string]$Message) Add-TuningEvent 'NeedsReview' $Message; Write-Warning $Message }

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

    if (-not $isAdmin) {
        throw 'Run this script from an elevated PowerShell session (Run as Administrator).'
    }
}

function Invoke-NativeCommand {
    param([string]$FilePath,[string[]]$ArgumentList,[switch]$AllowFailure)
    $command=Get-Command $FilePath -CommandType Application -ErrorAction Stop | Select-Object -First 1
    Write-Host ('> '+$FilePath+' '+($ArgumentList -join ' '))
    $oldPreference=$ErrorActionPreference
    try {
        $ErrorActionPreference='Continue'
        $output=@(& $command.Source @ArgumentList 2>&1)
        $nativeExit=$LASTEXITCODE
    } finally { $ErrorActionPreference=$oldPreference }
    foreach ($line in $output) { Write-Host ([string]$line) }
    if ($nativeExit -ne 0) {
        $message='Command returned '+$nativeExit+': '+$FilePath+' '+($ArgumentList -join ' ')
        if (-not $AllowFailure) { throw $message }
        Write-WarningStatus $message
    }
    [pscustomobject]@{ExitCode=$nativeExit;Output=@($output | ForEach-Object {[string]$_})}
}

function Set-DWordValue {
    param([string]$Path,[string]$Name,[uint32]$Value)
    Save-TuningRegistryBefore $Path $Name
    $before=Get-RegistryValue $Path $Name
    if (-not (Test-Path -LiteralPath $Path)) { $null=New-Item -Path $Path -Force }
    $null=New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType DWord -Force
    $observed=Get-RegistryValue $Path $Name
    if ($null -eq $observed -or [uint32]([long]$observed -band 4294967295L) -ne $Value) { throw "Registry verification failed: $Path / $Name" }
    if ($null -eq $before -or [uint32]([long]$before -band 4294967295L) -ne $Value) { $script:tuningChanged=$true }
    Write-Status "$Path / $Name = $Value (verified)"
}

function Set-StringValue {
    param([string]$Path,[string]$Name,[string]$Value)
    Save-TuningRegistryBefore $Path $Name
    $before=Get-RegistryValue $Path $Name
    if (-not (Test-Path -LiteralPath $Path)) { $null=New-Item -Path $Path -Force }
    if ($Name.Length -eq 0) { Set-Item -LiteralPath $Path -Value $Value }
    else { $null=New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType String -Force }
    if ([string](Get-RegistryValue $Path $Name) -cne $Value) { throw "Registry verification failed: $Path / $Name" }
    if ([string]$before -cne $Value) { $script:tuningChanged=$true }
    Write-Status "$Path / $Name = $Value (verified)"
}

function Get-RegistryValue {
    param([string]$Path,[AllowEmptyString()][string]$Name)
    $key=Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($key) { return $key.GetValue($Name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) }
    return $null
}

function Get-DefaultModifyTargets {
    $systemDriveRoot = [System.IO.Path]::GetPathRoot($env:SystemRoot)
    $aclFileSystems = @('NTFS', 'ReFS')
    $targets = @()

    $volumes = Get-Volume -ErrorAction Stop |
        Where-Object {
            $_.DriveLetter -and
            $_.DriveType -eq 'Fixed' -and
            $_.HealthStatus -eq 'Healthy'
        } |
        Sort-Object DriveLetter

    foreach ($volume in $volumes) {
        $root = "$($volume.DriveLetter):\"

        if ($root -ieq $systemDriveRoot) {
            Write-Status "Skipping Windows system drive $root"
            continue
        }

        if ($aclFileSystems -notcontains $volume.FileSystem) {
            Write-WarningStatus "Skipping $root because $($volume.FileSystem) does not use NTFS-style ACL permissions."
            continue
        }

        $targets += $root
    }

    $targets
}

function Grant-CurrentUserModify {
    param([string]$LiteralPath,[switch]$Recursive)
    $resolvedPath=(Resolve-Path -LiteralPath $LiteralPath -ErrorAction Stop).ProviderPath
    $systemDrive=[IO.Path]::GetPathRoot($env:SystemRoot)
    if ($resolvedPath.StartsWith($systemDrive,[StringComparison]::OrdinalIgnoreCase)) { throw "System drive ACL refused: $resolvedPath" }
    $cursor=$resolvedPath
    while ($cursor) {
        $item=Get-Item -LiteralPath $cursor -Force -ErrorAction Stop
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked ACL path refused: $cursor" }
        $parent=[IO.Directory]::GetParent($cursor)
        $cursor=if ($parent) { $parent.FullName } else { $null }
    }
    if ($Recursive) { throw 'Deep ACL repair requires selecting individual folders and their own ACL backups; it is not part of Run All.' }
    $acl=Get-Acl -LiteralPath $resolvedPath
    $entry=[pscustomobject]@{Path=$resolvedPath;Sddl=$acl.Sddl}
    $script:tuningAcl.Add($entry)
    Write-TuningJson (Join-Path $script:tuningRun 'before-acl.json') @($script:tuningAcl.ToArray())
    $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $null=Invoke-NativeCommand 'icacls.exe' @($resolvedPath,'/grant',('*'+$sid+':(OI)(CI)M'))
    Write-Status "Granted current user Modify on data drive/folder: $resolvedPath; previous ACL saved"
    return $resolvedPath
}

function Get-ObjectPropertyValue {
    param(
        [Parameter(Mandatory = $true)]$InputObject,
        [Parameter(Mandatory = $true)][string]$Name
    )

    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }

    $property.Value
}

function Get-WifiAdapters {
    try {
        $adapters = @(
            Get-NetAdapter -Physical -ErrorAction Stop |
                Where-Object {
                    $name = [string](Get-ObjectPropertyValue -InputObject $_ -Name 'Name')
                    $description = [string](Get-ObjectPropertyValue -InputObject $_ -Name 'InterfaceDescription')
                    $medium = [string](Get-ObjectPropertyValue -InputObject $_ -Name 'NdisPhysicalMedium')

                    $name -match '(?i)(wi-?fi|wireless|wlan)' -or
                    $description -match '(?i)(wi-?fi|wireless|802\.11|wlan)' -or
                    $medium -match '(?i)(802\.11|wireless)'
                } |
                Sort-Object Name
        )

        return $adapters
    }
    catch {
        Write-WarningStatus "Could not enumerate network adapters: $($_.Exception.Message)"
        return @()
    }
}

function Get-DnsTargetAdapters {
    # Trả về các adapter vật lý đang Up, loại bỏ ảo/VPN/Hyper-V/TAP/Loopback/Bluetooth
    $exclude = 'Virtual|Hyper-V|VPN|TAP|WireGuard|Tailscale|Bluetooth|Loopback'
    try {
        $adapters = @(
            Get-NetAdapter -Physical -ErrorAction Stop |
                Where-Object {
                    $name = [string](Get-ObjectPropertyValue -InputObject $_ -Name 'Name')
                    $status = [string](Get-ObjectPropertyValue -InputObject $_ -Name 'Status')
                    $description = [string](Get-ObjectPropertyValue -InputObject $_ -Name 'InterfaceDescription')

                    $status -eq 'Up' -and $description -notmatch $exclude
                } |
                Sort-Object Name
        )
        return $adapters
    }
    catch {
        Write-WarningStatus "Could not enumerate DNS target adapters: $($_.Exception.Message)"
        return @()
    }
}

function Get-TcpipInterfaceRegistryPath {
    param([Parameter(Mandatory = $true)]$Adapter)

    $interfaceGuid = Get-ObjectPropertyValue -InputObject $Adapter -Name 'InterfaceGuid'
    if ($null -eq $interfaceGuid) {
        return $null
    }

    $guidText = ([string]$interfaceGuid).Trim('{}')
    if ([string]::IsNullOrWhiteSpace($guidText)) {
        return $null
    }

    $candidatePaths = @(
        "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{$guidText}",
        "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guidText"
    ) | Select-Object -Unique

    foreach ($candidatePath in $candidatePaths) {
        if (Test-Path -LiteralPath $candidatePath) {
            return $candidatePath
        }
    }

    $null
}

function Set-ServiceAutomaticAndRunning {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$DisplayLabel
    )

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $service) {
        Write-WarningStatus "$DisplayLabel service was not found."
        return
    }

    try {
        Set-Service -Name $Name -StartupType Automatic -ErrorAction Stop
        Write-Status "$DisplayLabel service startup type set to Automatic"
    }
    catch {
        Write-WarningStatus "Could not set $DisplayLabel service startup type: $($_.Exception.Message)"
    }

    $service.Refresh()
    if ($service.Status -ne 'Running') {
        try {
            Start-Service -Name $Name -ErrorAction Stop
            Write-Status "$DisplayLabel service started"
        }
        catch {
            Write-WarningStatus "Could not start $DisplayLabel service: $($_.Exception.Message)"
        }
    }
    else {
        Write-Status "$DisplayLabel service already running"
    }
}

function Set-ServiceManualAndRunning {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$DisplayLabel
    )

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $service) {
        Write-WarningStatus "$DisplayLabel service was not found."
        return
    }

    try {
        Set-Service -Name $Name -StartupType Manual -ErrorAction Stop
        Write-Status "$DisplayLabel service startup type set to Manual"
    }
    catch {
        Write-WarningStatus "Could not set $DisplayLabel service startup type: $($_.Exception.Message)"
    }

    $service.Refresh()
    if ($service.Status -ne 'Running') {
        try {
            Start-Service -Name $Name -ErrorAction Stop
            Write-Status "$DisplayLabel service started"
        }
        catch {
            Write-WarningStatus "Could not start $DisplayLabel service: $($_.Exception.Message)"
        }
    }
    else {
        Write-Status "$DisplayLabel service already running"
    }
}

function Start-ServiceIfStopped {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$DisplayLabel
    )

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if ($null -eq $service) {
        Write-WarningStatus "$DisplayLabel service was not found."
        return
    }

    if ($service.Status -ne 'Running') {
        try {
            Start-Service -Name $Name -ErrorAction Stop
            Write-Status "$DisplayLabel service started"
        }
        catch {
            Write-WarningStatus "Could not start $DisplayLabel service: $($_.Exception.Message)"
        }
    }
    else {
        Write-Status "$DisplayLabel service already running"
    }
}

function Enable-MobileHotspotServices {
    Write-TuneSection 'Enable mobile hotspot services'
    Start-ServiceIfStopped -Name 'BFE' -DisplayLabel 'Base Filtering Engine'
    Set-ServiceAutomaticAndRunning -Name 'wcmsvc' -DisplayLabel 'Windows Connection Manager'
    Set-ServiceManualAndRunning -Name 'SharedAccess' -DisplayLabel 'Internet Connection Sharing (ICS)'
    Set-ServiceManualAndRunning -Name 'icssvc' -DisplayLabel 'Windows Mobile Hotspot'
}

function Set-BalancedPowerManagement {
    Write-TuneSection 'Configure Balanced power management'

    Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setactive', 'SCHEME_BALANCED') | Out-Null
    if (Get-IsLaptopChassis) {
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/change', 'monitor-timeout-ac', [string]$script:PowerPolicy.DisplayMinutes) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/change', 'monitor-timeout-dc', [string]$script:PowerPolicy.DisplayMinutes) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/change', 'standby-timeout-ac', [string]$script:PowerPolicy.SleepMinutes) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/change', 'standby-timeout-dc', [string]$script:PowerPolicy.SleepMinutes) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setacvalueindex', 'SCHEME_CURRENT', 'SUB_PROCESSOR', 'PROCTHROTTLEMIN', [string]$script:PowerPolicy.CpuMinPercent) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setdcvalueindex', 'SCHEME_CURRENT', 'SUB_PROCESSOR', 'PROCTHROTTLEMIN', [string]$script:PowerPolicy.CpuMinPercent) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setacvalueindex', 'SCHEME_CURRENT', 'SUB_PROCESSOR', 'PROCTHROTTLEMAX', [string]$script:PowerPolicy.CpuMaxPercent) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setdcvalueindex', 'SCHEME_CURRENT', 'SUB_PROCESSOR', 'PROCTHROTTLEMAX', [string]$script:PowerPolicy.CpuMaxPercent) | Out-Null
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setactive', 'SCHEME_CURRENT') | Out-Null

        $sleepText = if ($script:PowerPolicy.SleepMinutes -eq 0) { 'never' } else { [string]$script:PowerPolicy.SleepMinutes + ' minutes' }
        Write-Status ('Balanced plan active; display off after {0} minutes; sleep {1}; CPU {2}-{3}% (laptop).' -f $script:PowerPolicy.DisplayMinutes, $sleepText, $script:PowerPolicy.CpuMinPercent, $script:PowerPolicy.CpuMaxPercent)
    } else {
        Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setactive', 'SCHEME_CURRENT') | Out-Null
        Write-SkipStatus 'Desktop detected; Balanced plan set active. Skipping display/sleep/CPU throttle settings (laptop-only).'
    }
}

function Set-WifiPowerPlanTuning {
    $wifiSubgroup = '19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'
    $powerSavingMode = '12bbebe6-58d6-4636-95bb-3217ef867c1a'

    Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setacvalueindex', 'SCHEME_CURRENT', $wifiSubgroup, $powerSavingMode, '0') -AllowFailure | Out-Null
    Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setdcvalueindex', 'SCHEME_CURRENT', $wifiSubgroup, $powerSavingMode, '0') -AllowFailure | Out-Null
    Invoke-NativeCommand -FilePath 'powercfg.exe' -ArgumentList @('/setactive', 'SCHEME_CURRENT') -AllowFailure | Out-Null
    Write-Status 'Wireless Adapter Settings power saving mode set to Maximum Performance for AC/DC'
}

function Set-MultimediaNetworkTuning {
    $systemProfilePath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    Set-DWordValue -Path $systemProfilePath -Name 'NetworkThrottlingIndex' -Value ([uint32]::MaxValue)
    Set-DWordValue -Path $systemProfilePath -Name 'SystemResponsiveness' -Value 10
}

function Set-TcpGlobalTuning {
    if ($script:tuningBlockedTcp) { Write-SkipStatus 'Global TCP settings could not be backed up; kept unchanged.'; return }
    Invoke-NativeCommand -FilePath 'netsh.exe' -ArgumentList @('int', 'tcp', 'set', 'global', 'autotuninglevel=normal') -AllowFailure | Out-Null
    Invoke-NativeCommand -FilePath 'netsh.exe' -ArgumentList @('int', 'tcp', 'set', 'global', 'rss=enabled') -AllowFailure | Out-Null
}

function Set-NetAdapterPowerManagementBestEffort {
    param([Parameter(Mandatory = $true)][string]$Name)

    if ($script:tuningBlockedPower.ContainsKey($Name)) { Write-SkipStatus "$Name does not support reading/saving power-management state; kept unchanged."; return }
    $command = Get-Command -Name 'Set-NetAdapterPowerManagement' -ErrorAction SilentlyContinue
    if ($null -eq $command -or -not $command.Parameters.ContainsKey('NoRestart')) {
        Write-SkipStatus 'Set-NetAdapterPowerManagement without restart is not available on this Windows installation.'
        return
    }

    $desiredOptions = [ordered]@{
        AllowComputerToTurnOffDevice = 'Disabled'
        SelectiveSuspend             = 'Disabled'
        DeviceSleepOnDisconnect      = 'Disabled'
        D0PacketCoalescing           = 'Disabled'
        WakeOnMagicPacket            = 'Disabled'
        WakeOnPattern                = 'Disabled'
    }

    foreach ($optionName in $desiredOptions.Keys) {
        if (-not $command.Parameters.ContainsKey($optionName)) {
            Write-SkipStatus "$Name power management option is not supported by this OS: $optionName"
            continue
        }

        $arguments = @{
            Name        = $Name
            ErrorAction = 'Stop'
        }
        $arguments[$optionName] = $desiredOptions[$optionName]

        if ($command.Parameters.ContainsKey('NoRestart')) {
            $arguments['NoRestart'] = $true
        }

        try {
            Set-NetAdapterPowerManagement @arguments
            Write-Status "$Name power management: $optionName=$($desiredOptions[$optionName])"
        }
        catch {
            Write-WarningStatus "Could not set $Name power management option ${optionName}: $($_.Exception.Message)"
        }
    }
}

function Set-WifiAdvancedPropertyBestEffort {
    param([string]$AdapterName,[string]$DisplayNamePattern,[string[]]$DisplayValues,[string]$Label)
    if ($script:tuningBlockedAdvanced.ContainsKey($AdapterName)) { Write-SkipStatus "$AdapterName advanced state could not be backed up; kept unchanged."; return }
    $get=Get-Command Get-NetAdapterAdvancedProperty -ErrorAction SilentlyContinue
    $set=Get-Command Set-NetAdapterAdvancedProperty -ErrorAction SilentlyContinue
    if (-not $get -or -not $set -or -not $set.Parameters.ContainsKey('NoRestart')) { Write-SkipStatus "$AdapterName advanced property unavailable without adapter restart: $Label"; return }
    $property=@(Get-NetAdapterAdvancedProperty -Name $AdapterName -ErrorAction Stop | Where-Object { [string]$_.DisplayName -match $DisplayNamePattern }) | Select-Object -First 1
    if (-not $property) { Write-SkipStatus "$AdapterName does not expose $Label"; return }
    $valid=@(Get-ObjectPropertyValue $property 'ValidDisplayValues')
    $value=@($DisplayValues | Where-Object { $_ -in $valid }) | Select-Object -First 1
    if (-not $value) { Write-SkipStatus "$AdapterName has no reviewed supported value for $Label"; return }
    Set-NetAdapterAdvancedProperty -Name $AdapterName -DisplayName $property.DisplayName -DisplayValue $value -NoRestart -ErrorAction Stop
    $after=Get-NetAdapterAdvancedProperty -Name $AdapterName -DisplayName $property.DisplayName -ErrorAction Stop
    if ([string]$after.DisplayValue -ne $value) { throw "Advanced property verification failed: $AdapterName / $Label" }
    Write-Status "$AdapterName / $Label = $value (verified; driver may require reboot)"
}

function Set-WifiAdvancedTuning {
    param([Parameter(Mandatory = $true)][string]$AdapterName)

    $advancedTuningRules = @(
        [pscustomobject]@{
            Label              = 'Transmit Power'
            DisplayNamePattern = '(?i)^(Transmit Power|Tx Power|Transmission Power)$'
            DisplayValues      = @('Highest', '5. Highest', 'Maximum', '100%')
        },
        [pscustomobject]@{
            Label              = 'Preferred Band'
            DisplayNamePattern = '(?i)^(Preferred Band|Band Preference)$'
            DisplayValues      = @('Prefer 6GHz band', 'Prefer 6 GHz Band', 'Prefer 5GHz band', 'Prefer 5 GHz Band', '3. Prefer 5GHz band', '5GHz')
        },
        [pscustomobject]@{
            Label              = 'Roaming Aggressiveness'
            DisplayNamePattern = '(?i)^(Roaming Aggressiveness|Roaming Sensitivity Level|Roaming Tendency)$'
            DisplayValues      = @('2. Medium-low', 'Medium-Low', 'Medium low', 'Lowest', '1. Lowest')
        },
        [pscustomobject]@{
            Label              = 'MIMO Power Save Mode'
            DisplayNamePattern = '(?i)^(MIMO Power Save Mode|MIMO Power Save)$'
            DisplayValues      = @('No SMPS', 'Disabled', '3. No SMPS')
        },
        [pscustomobject]@{
            Label              = 'U-APSD'
            DisplayNamePattern = '(?i)^(U-APSD support|U-APSD|WMM Power Save)$'
            DisplayValues      = @('Disabled', '0. Disabled')
        },
        [pscustomobject]@{
            Label              = 'Packet Coalescing'
            DisplayNamePattern = '(?i)^(Packet Coalescing|D0 Packet Coalescing)$'
            DisplayValues      = @('Disabled', '0. Disabled')
        },
        [pscustomobject]@{
            Label              = 'Throughput Booster'
            DisplayNamePattern = '(?i)^(Throughput Booster|Throughput Enhancement)$'
            DisplayValues      = @('Enabled', '1. Enabled')
        },
        [pscustomobject]@{
            Label              = 'Fat Channel Intolerant'
            DisplayNamePattern = '(?i)^Fat Channel Intolerant$'
            DisplayValues      = @('Disabled', '0. Disabled')
        }
    )

    foreach ($rule in $advancedTuningRules) {
        Set-WifiAdvancedPropertyBestEffort -AdapterName $AdapterName -DisplayNamePattern $rule.DisplayNamePattern -DisplayValues $rule.DisplayValues -Label $rule.Label
    }
}

function Set-WifiInterfaceRegistryTuning {
    param([Parameter(Mandatory = $true)]$Adapter)

    $adapterName = [string](Get-ObjectPropertyValue -InputObject $Adapter -Name 'Name')
    $tcpInterfacePath = Get-TcpipInterfaceRegistryPath -Adapter $Adapter

    if ([string]::IsNullOrWhiteSpace($tcpInterfacePath)) {
        Write-SkipStatus "TCP/IP registry interface path was not found for $adapterName."
        return
    }

    Set-DWordValue -Path $tcpInterfacePath -Name 'TcpAckFrequency' -Value 1
    Set-DWordValue -Path $tcpInterfacePath -Name 'TCPNoDelay' -Value 1
    Set-DWordValue -Path $tcpInterfacePath -Name 'TcpDelAckTicks' -Value 0
}

function Get-DnsPresetServers {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('CloudflareGoogle', 'Cloudflare', 'Google', 'Dhcp')]
        [string]$Preset
    )

    switch ($Preset) {
        'CloudflareGoogle' {
            [pscustomobject]@{
                IPv4 = @('1.1.1.1', '1.0.0.1', '8.8.8.8', '8.8.4.4')
                IPv6 = @('2606:4700:4700::1111', '2606:4700:4700::1001', '2001:4860:4860::8888', '2001:4860:4860::8844')
            }
        }
        'Cloudflare' {
            [pscustomobject]@{
                IPv4 = @('1.1.1.1', '1.0.0.1')
                IPv6 = @('2606:4700:4700::1111', '2606:4700:4700::1001')
            }
        }
        'Google' {
            [pscustomobject]@{
                IPv4 = @('8.8.8.8', '8.8.4.4')
                IPv6 = @('2001:4860:4860::8888', '2001:4860:4860::8844')
            }
        }
        'Dhcp' {
            [pscustomobject]@{
                IPv4 = @()
                IPv6 = @()
            }
        }
    }
}

function Set-DnsClientServerAddressesForFamily {
    param(
        [Parameter(Mandatory = $true)][string]$InterfaceAlias,
        [Parameter(Mandatory = $true)][ValidateSet('IPv4', 'IPv6')][string]$AddressFamily,
        [Parameter(Mandatory = $true)][string[]]$ServerAddresses
    )

    try {
        $dnsClientAddresses = @(Get-DnsClientServerAddress -InterfaceAlias $InterfaceAlias -AddressFamily $AddressFamily -ErrorAction Stop)
        if ($dnsClientAddresses.Count -eq 0) {
            Write-SkipStatus "$InterfaceAlias has no DNS client entry for $AddressFamily."
            return
        }

        $dnsClientAddresses | Set-DnsClientServerAddress -ServerAddresses $ServerAddresses -ErrorAction Stop
        Write-Status "$InterfaceAlias $AddressFamily DNS servers = $($ServerAddresses -join ', ')"
    }
    catch {
        Write-WarningStatus "Could not set $InterfaceAlias $AddressFamily DNS servers: $($_.Exception.Message)"
    }
}

function Set-WifiDnsConfiguration {
    param(
        [Parameter(Mandatory = $true)][string]$AdapterName,
        [Parameter(Mandatory = $true)]
        [ValidateSet('CloudflareGoogle', 'Cloudflare', 'Google', 'Dhcp')]
        [string]$Preset
    )

    if ($script:tuningBlockedDns.ContainsKey($AdapterName)) { Write-SkipStatus "$AdapterName DNS state could not be backed up; kept unchanged."; return }
    if ($Preset -eq 'Dhcp') {
        try {
            Get-DnsClientServerAddress -InterfaceAlias $AdapterName -ErrorAction Stop |
                Set-DnsClientServerAddress -ResetServerAddresses -ErrorAction Stop
            Write-Status "$AdapterName DNS servers reset to DHCP"
        }
        catch {
            Write-WarningStatus "Could not reset $AdapterName DNS servers to DHCP: $($_.Exception.Message)"
        }

        return
    }

    $servers = Get-DnsPresetServers -Preset $Preset
    Set-DnsClientServerAddressesForFamily -InterfaceAlias $AdapterName -AddressFamily 'IPv4' -ServerAddresses $servers.IPv4
    Set-DnsClientServerAddressesForFamily -InterfaceAlias $AdapterName -AddressFamily 'IPv6' -ServerAddresses $servers.IPv6
}

function Wait-WifiAdapterReady {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [int]$TimeoutSeconds = 30
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    do {
        try {
            $adapter = Get-NetAdapter -Name $Name -ErrorAction Stop
            $status = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'Status')
            $linkSpeed = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'LinkSpeed')

            if ($status -eq 'Up' -and $linkSpeed -ne '0 bps') {
                Write-Status "$Name is back online: Status=$status, LinkSpeed=$linkSpeed"
                return
            }
        }
        catch {
            Write-WarningStatus "Could not query ${Name} after restart: $($_.Exception.Message)"
        }

        Start-Sleep -Seconds 2
    }
    while ((Get-Date) -lt $deadline)

    Write-WarningStatus "$Name did not report an active link within $TimeoutSeconds seconds. It may reconnect shortly after the script exits."
}

function Optimize-WifiNetworking {
    param(
        [switch]$RestartAdapters,
        [switch]$SkipDns,
        [ValidateSet('CloudflareGoogle', 'Cloudflare', 'Google', 'Dhcp')]
        [string]$DnsServerPreset = 'CloudflareGoogle'
    )

    Write-TuneSection 'Optimize Wi-Fi networking'
    Set-ServiceAutomaticAndRunning -Name 'WlanSvc' -DisplayLabel 'WLAN AutoConfig'
    Set-WifiPowerPlanTuning
    Set-MultimediaNetworkTuning
    Set-TcpGlobalTuning

    # DNS cho TẤT CẢ adapter vật lý đang Up (trừ ảo/VPN)
    if (-not $SkipDns) {
        $dnsAdapters = @(Get-DnsTargetAdapters)
        if ($dnsAdapters.Count -gt 0) {
            foreach ($adapter in $dnsAdapters) {
                $adapterName = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'Name')
                $adapterDescription = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'InterfaceDescription')
                Write-TuneSection "Configure DNS: $adapterName"
                Write-Host "Adapter: $adapterDescription"
                Set-WifiDnsConfiguration -AdapterName $adapterName -Preset $DnsServerPreset
            }
        } else {
            Write-SkipStatus 'No eligible physical adapters found for DNS configuration.'
        }
    } else {
        Write-SkipStatus 'DNS configuration skipped because -SkipDns was specified.'
    }

    $wifiAdapters = @(Get-WifiAdapters)
    if ($wifiAdapters.Count -eq 0) {
        Write-SkipStatus 'No physical Wi-Fi adapters were found. Wi-Fi hardware settings skipped; global TCP settings were handled.'
        return
    }

    foreach ($adapter in $wifiAdapters) {
        $adapterName = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'Name')
        $adapterStatus = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'Status')
        $adapterDescription = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'InterfaceDescription')

        Write-TuneSection "Tune Wi-Fi adapter: $adapterName"
        Write-Host "Adapter: $adapterDescription"
        Write-Host "Status: $adapterStatus"

        Invoke-NativeCommand -FilePath 'netsh.exe' -ArgumentList @('wlan', 'set', 'autoconfig', 'enabled=yes', ("interface=" + $adapterName)) -AllowFailure | Out-Null
        Set-NetAdapterPowerManagementBestEffort -Name $adapterName
        Set-WifiAdvancedTuning -AdapterName $adapterName
        # Nagle tweaks (TcpAckFrequency/TCPNoDelay) removed: the tweak step already lists them as placebo.

        if ($RestartAdapters) {
            try {
                Restart-NetAdapter -Name $adapterName -Confirm:$false -ErrorAction Stop
                Write-Status "$adapterName restarted to apply adapter-level Wi-Fi changes"
                Wait-WifiAdapterReady -Name $adapterName
            }
            catch {
                Write-WarningStatus "Could not restart ${adapterName}: $($_.Exception.Message)"
            }
        }
        else {
            Write-SkipStatus "$adapterName was not restarted. Reboot Windows to apply driver-level changes."
        }
    }
}

function Write-WifiVerification {
    $wlanService = Get-Service -Name 'WlanSvc' -ErrorAction SilentlyContinue
    if ($null -eq $wlanService) {
        Write-WarningStatus 'WLAN AutoConfig service was not found during verification.'
    }
    else {
        Write-Host "WLAN AutoConfig: Status=$($wlanService.Status), StartType=$($wlanService.StartType)"
    }

    $systemProfilePath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    $networkThrottling = Get-RegistryValue -Path $systemProfilePath -Name 'NetworkThrottlingIndex'
    $systemResponsiveness = Get-RegistryValue -Path $systemProfilePath -Name 'SystemResponsiveness'
    Write-Host "Network throttling: NetworkThrottlingIndex=$networkThrottling, SystemResponsiveness=$systemResponsiveness"

    $wifiAdapters = @(Get-WifiAdapters)
    if ($wifiAdapters.Count -eq 0) {
        Write-WarningStatus 'No physical Wi-Fi adapters were found during verification.'
        return
    }

    foreach ($adapter in $wifiAdapters) {
        $adapterName = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'Name')
        $adapterStatus = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'Status')
        $linkSpeed = [string](Get-ObjectPropertyValue -InputObject $adapter -Name 'LinkSpeed')
        Write-Host "Wi-Fi adapter: Name=$adapterName, Status=$adapterStatus, LinkSpeed=$linkSpeed"

        $tcpInterfacePath = Get-TcpipInterfaceRegistryPath -Adapter $adapter
        if (-not [string]::IsNullOrWhiteSpace($tcpInterfacePath)) {
            $tcpAckFrequency = Get-RegistryValue -Path $tcpInterfacePath -Name 'TcpAckFrequency'
            $tcpNoDelay = Get-RegistryValue -Path $tcpInterfacePath -Name 'TCPNoDelay'
            $tcpDelAckTicks = Get-RegistryValue -Path $tcpInterfacePath -Name 'TcpDelAckTicks'
            Write-Host "Wi-Fi TCP tuning: TcpAckFrequency=$tcpAckFrequency, TCPNoDelay=$tcpNoDelay, TcpDelAckTicks=$tcpDelAckTicks"
        }

        try {
            $dnsEntries = @(Get-DnsClientServerAddress -InterfaceAlias $adapterName -ErrorAction Stop)
            foreach ($dnsEntry in $dnsEntries) {
                $addressFamilyName = switch ([int]$dnsEntry.AddressFamily) {
                    2 { 'IPv4' }
                    23 { 'IPv6' }
                    default { [string]$dnsEntry.AddressFamily }
                }
                Write-Host "Wi-Fi DNS ${addressFamilyName}: $($dnsEntry.ServerAddresses -join ', ')"
            }
        }
        catch {
            Write-WarningStatus "Could not verify DNS servers for ${adapterName}: $($_.Exception.Message)"
        }
    }
}

function Write-TuningJson {
    param([string]$Path,$Value)
    [IO.File]::WriteAllText($Path, (ConvertTo-Json -InputObject $Value -Depth 16), (New-Object Text.UTF8Encoding($false)))
}

function Add-TuningEvent {
    param([string]$Status,[string]$Detail)
    $script:tuningEvents.Add([pscustomobject]@{Group=$script:tuningGroup;Status=$Status;Detail=$Detail;Time=(Get-Date).ToString('o')})
    Write-TuningJson (Join-Path $script:tuningRun 'events.json') @($script:tuningEvents.ToArray())
}

function Get-TuningRegistryEntry {
    param([string]$Path,[string]$Name)
    $key=Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    $exists=$key -and $Name -in @($key.GetValueNames())
    [pscustomobject]@{Path=$Path;Name=$Name;Exists=[bool]$exists;Kind=$(if($exists){[string]$key.GetValueKind($Name)}else{''});Value=$(if($exists){$key.GetValue($Name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)}else{$null})}
}

function Save-TuningRegistryBefore {
    param([string]$Path,[string]$Name)
    if (@($script:tuningRegistry | Where-Object { $_.Path -eq $Path -and $_.Name -eq $Name }).Count -eq 0) {
        $script:tuningRegistry.Add((Get-TuningRegistryEntry $Path $Name))
        Write-TuningJson (Join-Path $script:tuningRun 'before-registry.json') @($script:tuningRegistry.ToArray())
    }
}

function Restore-TuningRegistryEntry {
    param($Entry)
    if ($Entry.Exists) {
        $null=New-ItemProperty -LiteralPath $Entry.Path -Name $Entry.Name -Value $Entry.Value -PropertyType $Entry.Kind -Force
    } elseif (Test-Path -LiteralPath $Entry.Path) {
        Remove-ItemProperty -LiteralPath $Entry.Path -Name $Entry.Name -ErrorAction SilentlyContinue
    }
}

function Test-TuningRegistrySame {
    param($Left,$Right)
    return $Left.Exists -eq $Right.Exists -and (-not $Left.Exists -or ($Left.Kind -eq $Right.Kind -and [string]$Left.Value -ceq [string]$Right.Value))
}

function Enable-TuningHibernatePreservingStartup {
    $path='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
    $hibernatePath='HKLM:\SYSTEM\CurrentControlSet\Control\Power'
    $before=Get-TuningRegistryEntry $path 'HiberbootEnabled'
    Save-TuningRegistryBefore $path 'HiberbootEnabled'
    Save-TuningRegistryBefore $hibernatePath 'HibernateEnabled'
    Save-TuningRegistryBefore $hibernatePath 'HiberFileType'
    Save-TuningRegistryBefore $hibernatePath 'HiberFileSizePercent'
    try {
        $null=Invoke-NativeCommand 'powercfg.exe' @('/hibernate','on')
        $null=Invoke-NativeCommand 'powercfg.exe' @('/hibernate','/type','full')
    } finally {
        # powercfg can alter the Fast Startup value as a side effect. Preserve
        # both an explicit 0/1 and an originally absent value.
        $after=Get-TuningRegistryEntry $path 'HiberbootEnabled'
        if (-not (Test-TuningRegistrySame $before $after)) { Restore-TuningRegistryEntry $before }
    }
    if (-not (Test-TuningRegistrySame $before (Get-TuningRegistryEntry $path 'HiberbootEnabled'))) { throw 'Fast Startup preservation failed.' }
    if ((Get-RegistryValue $hibernatePath 'HibernateEnabled') -ne 1) { throw 'Hibernate could not be verified as enabled.' }
    Write-Status 'Full Hibernate enabled; original Fast Startup setting preserved and verified.'
}

function Enable-WindowsLocation {
    # Single implementation; Tools\Bat_lai_GPS.cmd calls it through -LocationOnly. Registry backup and verification included.
    foreach ($hive in 'HKLM:', 'HKCU:') {
        $policy = "$hive\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors"
        if ((Get-TuningRegistryEntry $policy 'DisableLocation').Exists) {
            Save-TuningRegistryBefore $policy 'DisableLocation'
            Remove-ItemProperty -LiteralPath $policy -Name 'DisableLocation' -ErrorAction Stop
            $script:tuningChanged = $true
            Write-Status "$policy / DisableLocation removed"
        }
        Set-StringValue "$hive\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location" 'Value' 'Allow'
    }
    Set-Service -Name 'lfsvc' -StartupType Manual -ErrorAction Stop
    Start-Service -Name 'lfsvc' -ErrorAction Stop
    Write-Status 'Geolocation Service set to Manual and started'
    Add-Manual 'Check Settings > Privacy & security > Location: Location services should be On.'
}

function Get-WindowsTuningPlan {
    param($Settings)
    if ($Settings.dnsPreset -notin @('CloudflareGoogle','Cloudflare','Google','Dhcp')) { throw 'Unknown DNS preset.' }
    $rows=New-Object 'System.Collections.Generic.List[object]'
    $items=@(
        @('Hibernate','Bật Hibernate đầy đủ; giữ nguyên Fast Startup'),
        @('Power','Balanced; màn hình 30 phút, Sleep tắt (không bao giờ), CPU 5–100% trên điện và pin (chỉ laptop)'),
        @('PowerMenu','Hiện Hibernate; ẩn mục Sleep/Lock; nút nguồn dùng Hibernate; gập màn hình không làm gì (chỉ laptop)'),
        @('TimeFormat','Đồng hồ 24 giờ cho tài khoản đang dùng'),
        @('Hotspot','BFE, Windows Connection Manager, ICS và Mobile Hotspot theo mã gốc'),
        @('Network','TCP autotuning normal, RSS; DNS '+$Settings.dnsPreset+' cho mọi adapter vật lý đang Up'),
        @('TimeSync','Múi giờ Việt Nam UTC+7; Windows Time và NTP Cloudflare/Windows')
    )
    if ($Settings.rtcUtc) { $items+=,@('RtcUtc','Đồng hồ phần cứng UTC cho máy chủ bộ Setup') }
    if ($Settings.enableLocation) { $items+=,@('Location','Bật định vị Windows: gỡ policy chặn, cho phép ứng dụng, khởi động Geolocation Service') }
    if ($Settings.dataDriveAcl) { $items+=,@('DataAcl','Cấp Modify cho tài khoản hiện tại ở gốc ổ dữ liệu NTFS/ReFS, bỏ ổ Windows; không chạy /T') }
    foreach ($item in $items) { $rows.Add([pscustomobject]@{Key=$item[0];Description=$item[1]}) }
    return $rows.ToArray()
}

function Save-TuningSystemBefore {
    # DNS snapshot cho TẤT CẢ adapter vật lý đang Up
    $dnsAdapters = @(Get-DnsTargetAdapters)
    $dnsSnapshots = foreach ($adapter in $dnsAdapters) {
        $name = [string]$adapter.Name
        $dns = @()
        try { $dns = @(Get-DnsClientServerAddress -InterfaceAlias $name -ErrorAction Stop | Select-Object AddressFamily,ServerAddresses) }
        catch { $script:tuningBlockedDns[$name] = $true; Write-SkipStatus ("$name DNS snapshot unsupported: " + $_.Exception.Message) }
        [ordered]@{ Name = $name; InterfaceGuid = [string]$adapter.InterfaceGuid; Status = [string]$adapter.Status; AdminStatus = [string]$adapter.AdminStatus; Dns = $dns }
    }

    # Wi-Fi specific snapshot (advanced + power management) chỉ cho Wi-Fi
    $wifi = @(Get-WifiAdapters)
    $wifiSnapshots = foreach ($adapter in $wifi) {
        $name = [string]$adapter.Name
        $advanced = @(); $power = @()
        try { $advanced = @(Get-NetAdapterAdvancedProperty -Name $name -ErrorAction Stop | Select-Object DisplayName,DisplayValue,RegistryKeyword,RegistryValue) }
        catch { $script:tuningBlockedAdvanced[$name] = $true; Write-SkipStatus ("$name advanced-driver snapshot unsupported: " + $_.Exception.Message) }
        try { $power = @(Get-NetAdapterPowerManagement -Name $name -ErrorAction Stop | Select-Object Name,AllowComputerToTurnOffDevice,SelectiveSuspend,DeviceSleepOnDisconnect,D0PacketCoalescing,WakeOnMagicPacket,WakeOnPattern,ArpOffload,NSOffload,RsnRekeyOffload) }
        catch { $script:tuningBlockedPower[$name] = $true; Write-SkipStatus ("$name power-management snapshot unsupported: " + $_.Exception.Message) }
        [ordered]@{
            Name = $name; InterfaceGuid = [string]$adapter.InterfaceGuid; Status = [string]$adapter.Status; AdminStatus = [string]$adapter.AdminStatus
            Advanced = $advanced; PowerManagement = $power
        }
    }

    $tcp = @(); $offload = @()
    try {
        $tcp = @(Get-NetTCPSetting -ErrorAction Stop | Select-Object SettingName,AutoTuningLevelLocal)
        $offload = @(Get-NetOffloadGlobalSetting -ErrorAction Stop | Select-Object ReceiveSideScaling,ReceiveSegmentCoalescing,Chimney,TaskOffload)
    } catch { $script:tuningBlockedTcp = $true; Write-SkipStatus ('Global TCP snapshot unsupported: ' + $_.Exception.Message) }
    $snapshot = [ordered]@{
        TimeZone = (Get-TimeZone).Id
        FastStartup = (Get-TuningRegistryEntry 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled')
        Hibernate = (Get-TuningRegistryEntry 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled')
        Services = @(Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object Name -in @('BFE','wcmsvc','SharedAccess','icssvc','SysMain','WlanSvc','w32time','lfsvc') | Select-Object Name,State,StartMode,DelayedAutoStart)
        Dns = @($dnsSnapshots)
        Wifi = @($wifiSnapshots)
        Tcp = $tcp; Offload = $offload
        NtpParameters = @(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters' -ErrorAction Stop | Select-Object Type,NtpServer)
        NtpClient = @(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient' -ErrorAction Stop | Select-Object Enabled,SpecialPollInterval,SpecialPollTimeRemaining)
        TcpipInterfaces = @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces' -ErrorAction Stop | ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath | Select-Object PSPath,NameServer,DhcpNameServer })
        Tcpip6Interfaces = @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces' -ErrorAction Stop | ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath | Select-Object PSPath,NameServer,Dhcpv6DNSServers })
    }
    Write-TuningJson (Join-Path $script:tuningRun 'before-system.json') $snapshot
    $active=Invoke-NativeCommand 'powercfg.exe' @('/getactivescheme')
    $guid=[regex]::Match(($active.Output -join ' '),'[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}').Value
    if (-not $guid) { throw 'Cannot identify active power scheme for backup. No settings applied.' }
    $null=Invoke-NativeCommand 'powercfg.exe' @('/export',(Join-Path $script:tuningRun 'before-active.pow'),$guid)
    $balanced='381b4222-f694-41f0-9685-ff5bb260df2e'
    if ($guid -ne $balanced) { $null=Invoke-NativeCommand 'powercfg.exe' @('/export',(Join-Path $script:tuningRun 'before-balanced.pow'),$balanced) }
    [IO.File]::WriteAllText((Join-Path $script:tuningRun 'before-active-guid.txt'),$guid)
    foreach ($name in @('NtpServer','Type')) { Save-TuningRegistryBefore 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters' $name }
}

function Invoke-TuningGroup {
    param([string]$Name,[scriptblock]$Action)
    $script:tuningGroup=$Name
    Write-TuneSection $Name
    $first=$script:tuningEvents.Count
    try {
        & $Action
        $events=@($script:tuningEvents.ToArray() | Select-Object -Skip $first)
        if (@($events | Where-Object Status -eq 'NeedsReview').Count) { Add-TuningEvent 'NeedsReview' ('Some settings need review: '+$Name) }
        else { Add-TuningEvent 'Completed' ('Completed supported commands: '+$Name) }
    }
    catch { Add-TuningEvent 'NeedsReview' $_.Exception.Message; Write-Warning $_.Exception.Message }
}

function Invoke-WindowsTuning {
    param($Settings,[string]$RunDirectory,[switch]$Apply,[string]$ExpectedUserSid)
    if ($Settings.fastStartup -ne 'Keep') { throw ('setup-settings.json fastStartup must be "Keep"; this package never enables or disables Fast Startup. Found: ' + [string]$Settings.fastStartup) }
    if (-not $Settings.enableHibernate) { throw 'setup-settings.json enableHibernate must be true; Hibernate is required for the power menu and sleep policy.' }
    $script:tuningRun=$RunDirectory
    $script:tuningGroup='Backup'
    $script:tuningChanged=$false
    $script:tuningEvents=New-Object 'System.Collections.Generic.List[object]'
    $script:tuningRegistry=New-Object 'System.Collections.Generic.List[object]'
    $script:tuningAcl=New-Object 'System.Collections.Generic.List[object]'
    $script:tuningBlockedPower=@{}; $script:tuningBlockedAdvanced=@{}; $script:tuningBlockedDns=@{}; $script:tuningBlockedTcp=$false
    $null=New-Item -ItemType Directory -Path $RunDirectory -Force
    $plan=@(Get-WindowsTuningPlan $Settings)
    Write-TuningJson (Join-Path $RunDirectory 'plan.json') $plan
    if (-not $Apply) {
        $plan | Format-Table -Wrap -AutoSize | Out-Host
        return [pscustomobject]@{Mode='Plan';ExitCode=0;Plan=$plan;Events=@();ChangedWindows=$false}
    }
    Assert-Administrator
    if ($ExpectedUserSid -and [Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $ExpectedUserSid) { throw 'The elevated process belongs to a different Windows user. Use the intended account; no settings were applied.' }
    $domain=[bool](Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).PartOfDomain
    Save-TuningSystemBefore
    Invoke-TuningGroup 'Hibernate' { Enable-TuningHibernatePreservingStartup }
    Invoke-TuningGroup 'Power' { Set-BalancedPowerManagement }
    Invoke-TuningGroup 'PowerMenu' {
        $p='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
        Set-DWordValue $p 'ShowHibernateOption' 1; Set-DWordValue $p 'ShowSleepOption' 0; Set-DWordValue $p 'ShowLockOption' 0
        if (Get-IsLaptopChassis) {
            $null=Invoke-NativeCommand 'powercfg.exe' @('/setacvalueindex','SCHEME_CURRENT','SUB_BUTTONS','PBUTTONACTION',[string]$script:PowerPolicy.PowerButton)
            $null=Invoke-NativeCommand 'powercfg.exe' @('/setdcvalueindex','SCHEME_CURRENT','SUB_BUTTONS','PBUTTONACTION',[string]$script:PowerPolicy.PowerButton)
            $null=Invoke-NativeCommand 'powercfg.exe' @('/setacvalueindex','SCHEME_CURRENT','SUB_BUTTONS','LIDACTION',[string]$script:PowerPolicy.LidAc)
            $null=Invoke-NativeCommand 'powercfg.exe' @('/setdcvalueindex','SCHEME_CURRENT','SUB_BUTTONS','LIDACTION',[string]$script:PowerPolicy.LidDc)
            $null=Invoke-NativeCommand 'powercfg.exe' @('/setactive','SCHEME_CURRENT')
        } else {
            Write-SkipStatus 'Desktop detected; power button/lid actions not changed (laptop-only).'
        }
    }
    Invoke-TuningGroup 'TimeFormat' {
        $p='HKCU:\Control Panel\International'
        foreach ($item in @{sShortTime='HH:mm';sTimeFormat='HH:mm:ss';iTime='1';iTLZero='1'}.GetEnumerator()) { Set-StringValue $p $item.Key $item.Value }
    }
    if ($Settings.rtcUtc) { Invoke-TuningGroup 'RtcUtc' { Set-DWordValue 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' 'RealTimeIsUniversal' 1 } }
    Invoke-TuningGroup 'Hotspot' { Enable-MobileHotspotServices }
    if ($Settings.enableLocation) { Invoke-TuningGroup 'Location' { Enable-WindowsLocation } }
    Invoke-TuningGroup 'Network' {
        if ($domain) { Write-SkipStatus 'Domain-joined device: keep managed DNS; continue hardware-supported Wi-Fi settings.' }
        Optimize-WifiNetworking -SkipDns:$domain -DnsServerPreset $Settings.dnsPreset
    }
    Invoke-TuningGroup 'TimeSync' {
        Set-TimeZone -Id 'SE Asia Standard Time' -ErrorAction Stop
        if ((Get-TimeZone).Id -ne 'SE Asia Standard Time') { throw 'Timezone verification failed.' }
        Set-ServiceAutomaticAndRunning 'w32time' 'Windows Time'
        if ($domain) { Write-SkipStatus 'Keep the domain time source; no public NTP override.' }
        else {
            $p='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DateTime\Servers'
            Set-StringValue $p '' '1'; Set-StringValue $p '1' 'time.cloudflare.com'; Set-StringValue $p '2' 'time.windows.com'
            $null=Invoke-NativeCommand 'w32tm.exe' @('/config','/syncfromflags:manual','/manualpeerlist:time.cloudflare.com,0x9 time.windows.com,0x9','/update')
        }
        $null=Invoke-NativeCommand 'w32tm.exe' @('/resync','/rediscover') -AllowFailure
        $null=Invoke-NativeCommand 'w32tm.exe' @('/query','/status') -AllowFailure
    }
    if ($Settings.dataDriveAcl) {
        Invoke-TuningGroup 'DataAcl' {
            $targets=@(Get-DefaultModifyTargets)
            if (-not $targets.Count) { Write-SkipStatus 'No non-system NTFS/ReFS data drives.' }
            foreach ($target in $targets) { $null=Grant-CurrentUserModify $target }
        }
    }
    Invoke-TuningGroup 'Verification' {
        $p='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
        $before=Get-Content -LiteralPath (Join-Path $RunDirectory 'before-system.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not (Test-TuningRegistrySame $before.FastStartup (Get-TuningRegistryEntry $p 'HiberbootEnabled'))) { throw 'Final check: Fast Startup differs from its saved value.' }
        if ((Get-RegistryValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' 'HibernateEnabled') -ne 1) { throw 'Final check: Hibernate is not enabled.' }
        Write-Status 'Fast Startup preserved; Hibernate enabled (final registry check).'
        $null=Invoke-NativeCommand 'powercfg.exe' @('/a') -AllowFailure
        Write-WifiVerification
    }
    $needsReview=@($script:tuningEvents | Where-Object Status -eq 'NeedsReview').Count
    return [pscustomobject]@{Mode='Apply';ExitCode=$(if($needsReview){2}else{0});Plan=$plan;Events=@($script:tuningEvents.ToArray());ChangedWindows=[bool]$script:tuningChanged;NeedsReview=$needsReview;BackupDirectory=$RunDirectory}
}

# ===========================================================================
# Setup orchestration (converted from Install-Complete.ps1, Configure-System.ps1,
# Setup-WD.ps1, Move-DefaultFolders.ps1, Apply-RevoLicense.ps1, Sync-Models.ps1
# and Run-Setup.ps1). Everything runs in-process; no wrapper scripts remain.
# ===========================================================================

function Initialize-WinGetHelper {
    if ($script:PlanOnly) { return }
    if (-not $script:WinGetHelperSource) { throw 'Embedded WinGetProcess helper is missing.' }
    $dir = Split-Path -Parent $script:WinGetHelperPath
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    [IO.File]::WriteAllText($script:WinGetHelperPath, $script:WinGetHelperSource, (New-Object Text.UTF8Encoding($false)))
}

function Invoke-PortableAppsMigration {
    $programs = Join-Path $env:LOCALAPPDATA 'Programs'
    $legacyRoot = Join-Path $programs 'ADMIN Apps'
    $targetRoot = Join-Path $programs 'Setup Apps'
    $legacyMenu = Join-Path ([Environment]::GetFolderPath('Programs')) 'ADMIN Apps'
    $targetMenu = Join-Path ([Environment]::GetFolderPath('Programs')) 'Setup Apps'
    Write-Section 'Portable app folders'
    if (-not (Test-Path -LiteralPath $legacyRoot -PathType Container)) {
        if (Test-Path -LiteralPath $targetRoot -PathType Container) {
            Write-Log ('Portable apps already use ' + $targetRoot) 'INFO'
        } else {
            Write-Log 'No portable app folder is present yet.' 'INFO'
        }
        return
    }
    if (Test-Path -LiteralPath $targetRoot -PathType Container) {
        Write-Log 'Both ADMIN Apps and Setup Apps exist. Nothing was merged.' 'WARN'
        Add-Manual 'Merge %LOCALAPPDATA%\Programs\ADMIN Apps into Setup Apps manually, verify the apps, then remove the old folder.'
        return
    }
    if ($script:PlanOnly) {
        Write-Log ('DRYRUN move portable apps {0} -> {1}' -f $legacyRoot, $targetRoot) 'INFO'
        if (Test-Path -LiteralPath $legacyMenu -PathType Container) {
            Write-Log ('DRYRUN move Start Menu {0} -> {1}' -f $legacyMenu, $targetMenu) 'INFO'
        }
        Write-Log 'DRYRUN rewrite Start Menu shortcut paths from ADMIN Apps to Setup Apps.' 'INFO'
        return
    }
    try {
        $null = New-Item -ItemType Directory -Path $programs -Force
        Move-Item -LiteralPath $legacyRoot -Destination $targetRoot -ErrorAction Stop
        Write-Log ('Moved portable apps: {0} -> {1}' -f $legacyRoot, $targetRoot) 'OK'
    } catch {
        Write-Log ('Could not move portable apps: ' + $_.Exception.Message) 'FAIL'
        Add-Issue 'Portable apps could not move from ADMIN Apps to Setup Apps.'
        return
    }
    if (Test-Path -LiteralPath $legacyMenu -PathType Container) {
        try {
            if (Test-Path -LiteralPath $targetMenu -PathType Container) {
                Write-Log 'Both Start Menu ADMIN Apps and Setup Apps folders exist; merge them manually.' 'WARN'
                Add-Manual 'Merge the Start Menu ADMIN Apps folder into Setup Apps and remove the old one.'
            } else {
                Move-Item -LiteralPath $legacyMenu -Destination $targetMenu -ErrorAction Stop
                Write-Log ('Moved Start Menu folder: {0} -> {1}' -f $legacyMenu, $targetMenu) 'OK'
            }
        } catch {
            Write-Log ('Could not move the Start Menu folder: ' + $_.Exception.Message) 'WARN'
            Add-Manual 'Move the Start Menu ADMIN Apps folder to Setup Apps manually.'
        }
    }
    $oldFragment = [IO.Path]::Combine('Programs', 'ADMIN Apps')
    $newFragment = [IO.Path]::Combine('Programs', 'Setup Apps')
    $shell = $null
    foreach ($menu in @($targetMenu, $legacyMenu)) {
        if (-not (Test-Path -LiteralPath $menu -PathType Container)) { continue }
        foreach ($link in @(Get-ChildItem -LiteralPath $menu -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
            try {
                if (-not $shell) { $shell = New-Object -ComObject WScript.Shell }
                $shortcut = $shell.CreateShortcut($link.FullName)
                $changed = $false
                foreach ($name in @('TargetPath', 'WorkingDirectory')) {
                    $value = [string]$shortcut.$name
                    if ($value -and $value.IndexOf($oldFragment, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        $shortcut.$name = [regex]::Replace($value, [regex]::Escape($oldFragment), $newFragment, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
                        $changed = $true
                    }
                }
                if ($changed) {
                    $shortcut.Save()
                    Write-Log ('Updated shortcut: ' + $link.FullName) 'OK'
                }
            } catch {
                Write-Log ('Could not update shortcut {0}: {1}' -f $link.FullName, $_.Exception.Message) 'WARN'
                Add-Manual ('Update the shortcut manually: ' + $link.FullName)
            }
        }
    }
}

function Add-SetupResult {
    param($Result)
    if (-not $Result) { return }
    if ($Result.RunDirectory) { $script:ReportDirs.Add([string]$Result.RunDirectory) | Out-Null }
    if ($Result.Rows) {
        foreach ($row in @($Result.Rows)) { $script:AppRows.Add($row) | Out-Null }
    }
}

function Invoke-CatalogApps {
    param(
        [ValidateSet('Plan', 'Check', 'Install', 'Update', 'Download')][string]$Mode = 'Plan',
        [ValidateSet('Current', 'All', 'Core', 'Hardware', 'Games')][string]$Profile = 'Current',
        [string[]]$Keys = @(),
        [string]$CatalogPath = $script:CatalogPath,
        [string]$CacheDirectory,
        [ValidateRange(1, 240)][int]$TimeoutMinutes = 45,
        [switch]$NoSourceRefresh,
        [switch]$Offline,
        [switch]$AllowPartialOffline
    )
    $oldEap = $ErrorActionPreference
    $lock = $null
    $run = ''
    try {
        $ErrorActionPreference = 'Stop'
        if (-not $CatalogPath -or -not (Test-Path -LiteralPath $CatalogPath -PathType Leaf)) {
            throw ('Setup catalog not found: ' + $CatalogPath)
        }
        if (-not $CacheDirectory) { $CacheDirectory = $script:AppCacheDir }
        $CacheDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CacheDirectory)
        $run = Join-Path $script:RunLogRoot ('apps_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        $null = [IO.Directory]::CreateDirectory($run)

        $catalog = Get-Content -LiteralPath $CatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($catalog.schemaVersion -ne 1) { throw 'Unsupported complete-apps catalog.' }
        $seen = @{}
        foreach ($entry in @($catalog.apps)) {
            foreach ($field in @('key', 'name', 'group', 'enabled', 'current', 'officialUrl', 'detect', 'online', 'fallback', 'kind', 'note')) {
                if (-not $entry.PSObject.Properties[$field]) { throw ('Missing catalog field: ' + $field) }
            }
            if ($entry.key -notmatch '^[A-Za-z0-9][A-Za-z0-9.+_-]*$' -or $seen.ContainsKey($entry.key)) { throw 'Invalid or duplicate complete-apps key.' }
            $seen[$entry.key] = $true
            if ($entry.enabled -isnot [bool] -or $entry.current -isnot [bool]) { throw 'enabled/current must be JSON booleans.' }
            if ($entry.online) {
                if ($entry.fallback) { throw ('Catalog entry has both an online package and a bundled fallback: ' + $entry.key) }
                if ($entry.online.source -eq 'url') {
                    if ([string]$entry.online.url -notmatch '^https://[^\s]+$') { throw ('URL package must use a versioned HTTPS URL: ' + $entry.key) }
                    if ([string]$entry.online.sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw ('URL package must pin SHA256: ' + $entry.key) }
                    if ([string]$entry.online.fileName -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { throw ('URL package file name is unsafe: ' + $entry.key) }
                    if ([string](Get-HybridField $entry.online 'kind' 'exe') -notin @('exe', 'msi', 'zipInstaller')) { throw ('URL package kind is unsupported: ' + $entry.key) }
                    if ([string](Get-HybridField $entry.online 'kind' 'exe') -eq 'zipInstaller' -and -not $entry.online.launch) { throw ('URL ZIP package needs a launch entry point: ' + $entry.key) }
                } else {
                    if ($entry.online.id -notmatch '^[A-Za-z0-9][A-Za-z0-9.+_-]*$' -or $entry.online.source -notin @('winget', 'msstore')) { throw 'Invalid exact command-package identity.' }
                    if ($entry.online.manifest) {
                        $manifestPath = Resolve-HybridPayloadPath $script:DataRoot ([string]$entry.online.manifest)
                        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw ('WinGet manifest not found: ' + $entry.online.manifest) }
                    }
                }
            }
            foreach ($regex in @((Get-HybridField $entry.detect 'arp' @())) + @((Get-HybridField $entry.detect 'allArp' @())) + @((Get-HybridField $entry.detect 'shortcuts' @()))) {
                $null = [regex]::new($regex)
            }
            if ($entry.fallback) {
                $null = Resolve-HybridPayloadPath $script:DataRoot $entry.fallback.file
                foreach ($file in $entry.fallback.files) {
                    $null = Resolve-HybridPayloadPath $script:DataRoot $file.path
                    if ($file.sha256 -notmatch '^[a-fA-F0-9]{64}$') { throw 'Invalid payload SHA256.' }
                }
            }
        }
        $script:Catalog = $catalog

        $Keys = @($Keys | ForEach-Object { $_ -split '[,;]' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ($Keys.Count -gt 0) {
            $normalized = New-Object 'System.Collections.Generic.List[string]'
            foreach ($rawKey in $Keys) {
                $match = @($catalog.apps | Where-Object { $_.key -eq $rawKey -or $_.name -eq $rawKey } | Select-Object -First 1)
                if ($match.Count -eq 0) { throw ('Unknown app key or name: ' + $rawKey) }
                if (-not $normalized.Contains($match[0].key)) { $normalized.Add([string]$match[0].key) }
            }
            $pending = New-Object 'System.Collections.Generic.List[string]'
            foreach ($key in $normalized) { $pending.Add($key) }
            for ($index = 0; $index -lt $pending.Count; $index++) {
                $item = @($catalog.apps | Where-Object key -eq $pending[$index])[0]
                foreach ($dependency in @(Get-HybridField $item 'requires' @())) {
                    if (-not $seen.ContainsKey($dependency)) { throw ('Unknown dependency: ' + $dependency) }
                    if ($dependency -notin $pending) { $pending.Add($dependency) }
                }
            }
            $Keys = $pending.ToArray()
            $selected = @($catalog.apps | Where-Object { $_.enabled -and $_.key -in $Keys })
        } else {
            $selected = @($catalog.apps | Where-Object { $_.enabled -and ($Profile -eq 'All' -or ($Profile -eq 'Current' -and $_.current) -or $_.group -eq $Profile) })
        }
        if ($selected.Count -eq 0) { throw 'No apps selected.' }
        if ($Offline -and -not $AllowPartialOffline) {
            $onlineSelected = @($selected | Where-Object { $_.online })
            if ($onlineSelected.Count -gt 0) {
                throw ('Offline mode selected ' + $onlineSelected.Count + ' online-only app(s), which cannot be installed without a network: ' + (($onlineSelected | Select-Object -First 8 | ForEach-Object key) -join ', ') + '. Use -AllowPartialOffline to skip them explicitly, or select only fallback apps with -Keys.')
            }
        }
        $selected = @($selected | Sort-Object @{ Expression = { if ($_.PSObject.Properties['order']) { [int]$_.order } else { 100 } } }, name)
        Write-Host ('Setup | ' + $Mode + ' | ' + $Profile + ' | ' + $selected.Count + ' ứng dụng') -ForegroundColor Cyan
        if ($Offline) {
            Write-Host 'Chế độ offline: chỉ cài ứng dụng không có gói online bằng bộ cài kèm đã kiểm tra SHA256.' -ForegroundColor Yellow
        } elseif ($Mode -eq 'Plan') {
            Write-Host 'Chế độ online: ứng dụng có gói chỉ dùng winget/msstore; bộ cài kèm chỉ dành cho ứng dụng không có gói online.' -ForegroundColor Yellow
        }

        $ready = @{}
        if ($Mode -eq 'Plan') {
            foreach ($source in @($selected | Where-Object { $_.online -and $_.online.source -in @('winget', 'msstore') } | ForEach-Object { $_.online.source } | Sort-Object -Unique)) {
                $ready[$source] = (-not $Offline)
            }
        } elseif (-not $Offline) {
            if (-not (Test-Path -LiteralPath $script:ToolsDir)) {
                $null = New-Item -ItemType Directory -Path $script:ToolsDir -Force
            }
            $lock = [IO.File]::Open($script:AppsLockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
            Initialize-WinGetHelper
            $winget = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            $available = $false
            if ($winget) {
                $version = Invoke-WinGet -Arguments @('--version') -LogPrefix (Join-Path $run 'winget-version') -TimeoutSeconds 60
                $available = (-not $version.TimedOut -and $version.Hex -eq '0x00000000')
            }
            foreach ($source in @($selected | Where-Object { $_.online -and $_.online.source -in @('winget', 'msstore') } | ForEach-Object { $_.online.source } | Sort-Object -Unique)) {
                $ready[$source] = $available
                if ($available -and -not $NoSourceRefresh) {
                    $refresh = Invoke-WinGet -Arguments @('source', 'update', '--name', $source, '--disable-interactivity') -LogPrefix (Join-Path $run ('source-' + $source)) -TimeoutSeconds 120
                    if ($refresh.TimedOut -or $refresh.Hex -ne '0x00000000') {
                        # A refresh failure is not proof that the source is unusable.
                        # Keep the source ready and let each package report its own result.
                        Write-Log ('Package source refresh failed for ' + $source + '; continuing with the installed source cache.') 'WARN'
                    }
                }
                if (-not $ready[$source]) { Write-Host ('Nguồn ' + $source + ' chưa dùng được; ứng dụng online sẽ báo NeedsSource và không dùng bộ cài kèm.') -ForegroundColor Yellow }
            }
        } else {
            foreach ($source in @($selected | Where-Object { $_.online -and $_.online.source -in @('winget', 'msstore') } | ForEach-Object { $_.online.source } | Sort-Object -Unique)) { $ready[$source] = $false }
        }

        $manifestSelected = @($selected | Where-Object { $_.online -and $_.online.manifest })
        if ($manifestSelected.Count -gt 0 -and $Mode -eq 'Install' -and -not $Offline) {
            $settingsResult = Invoke-WinGet -Arguments @('settings', 'export') -LogPrefix (Join-Path $run 'winget-settings') -TimeoutSeconds 60
            $localManifestEnabled = $false
            if ($settingsResult.Hex -eq '0x00000000' -and $settingsResult.Text) {
                try { $localManifestEnabled = [bool](($settingsResult.Text | ConvertFrom-Json).adminSettings.LocalManifestFiles) } catch { }
            }
            if (-not $localManifestEnabled) {
                if (-not $script:IsAdmin) { throw 'WinGet LocalManifestFiles must be enabled by an administrator before installing manifest-based packages.' }
                Write-Log 'Enabling WinGet LocalManifestFiles for manifest-based packages...' 'INFO'
                $enableResult = Invoke-WinGet -Arguments @('settings', '--enable', 'LocalManifestFiles') -LogPrefix (Join-Path $run 'winget-local-manifest') -TimeoutSeconds 60
                if ($enableResult.Hex -ne '0x00000000') { throw 'WinGet LocalManifestFiles could not be enabled; manifest-based apps cannot be installed.' }
            }
        }

        $rows = New-Object 'System.Collections.Generic.List[object]'
        $script:SnapshotCache = $null
        # No GetNewClosure(): a closure cannot see script-scoped functions when run as .\Setup-PC.ps1.
        $snapshotProvider = { param([bool]$Refresh = $false) if ($Refresh -or -not $script:SnapshotCache) { $script:SnapshotCache = Get-HybridSnapshot }; return $script:SnapshotCache }
        foreach ($entry in $selected) {
            Write-Host ('[' + ($rows.Count + 1) + '/' + $selected.Count + '] ' + $entry.name)
            $onlineReady = $false
            if ($entry.online -and $ready.ContainsKey($entry.online.source)) { $onlineReady = $ready[$entry.online.source] }
            $failedDependency = @(Get-HybridField $entry 'requires' @() | Where-Object { $dep = $_; @($rows | Where-Object { $_.Key -eq $dep -and $_.Status -notin @('Installed', 'AlreadyInstalled', 'Updated', 'NoApplicableUpdate', 'Planned', 'Available', 'LocalReady', 'Downloaded') }).Count -gt 0 })
            if ($failedDependency.Count -gt 0) {
                $row = New-HybridRow $entry $Mode
                $row.Status = 'DependencyFailed'
                $row.Detail = 'Install prerequisite first: ' + ($failedDependency -join ', ')
            } else {
                $row = Invoke-HybridEntry -Entry $entry -Mode $Mode -Root $script:DataRoot -RunDirectory $run -CacheDirectory $CacheDirectory -OnlineReady $onlineReady -TimeoutSeconds ($TimeoutMinutes * 60) -SnapshotProvider $snapshotProvider
            }
            if ($Offline -and $row.Status -eq 'NeedsSource') {
                $row.Status = 'SkippedOffline'
                $row.Detail = 'Offline mode: online-only app; skipped because no bundled fallback is allowed. Run without -Offline to use winget/msstore.'
            }
            $rows.Add($row)
            Write-HybridReports -Rows $rows.ToArray() -Directory $run -Entries $selected
            $statusText = if ($row.Status -eq 'SkippedOffline') { 'Bỏ qua: chế độ offline' } else { Get-HybridStatusText $row.Status }
            Write-Host ('  ' + $statusText)
            if ($row.Status -in @('NeedsLauncher', 'NeedsWindowsComponent', 'NotForThisHardware', 'Failed', 'VerificationFailed', 'MissingInstaller', 'Cancelled')) {
                Write-Host ('  ' + $entry.note + ' ' + $row.Detail) -ForegroundColor Yellow
            }
            if ($row.Status -in @('Installed', 'Updated')) { $script:SnapshotCache = $null }
            if ($row.StopBatch) { break }
        }
        $finished = @($rows | ForEach-Object Key)
        foreach ($entry in @($selected | Where-Object { $_.key -notin $finished })) {
            $row = New-HybridRow $entry $Mode
            $row.Status = 'NotRun'
            $row.Detail = 'Batch stopped at an earlier app; inspect the report before another run.'
            $rows.Add($row)
        }
        Write-HybridReports -Rows $rows.ToArray() -Directory $run -Entries $selected
        Write-Host ('Báo cáo: ' + (Join-Path $run 'report.html'))
        $hard = @($rows | Where-Object { $_.Status -in @('VerificationFailed', 'Failed', 'TimedOut', 'VerificationPending', 'Cancelled', 'MissingInstaller', 'DetectionError', 'DependencyFailed', 'CatalogError', 'NeedsSource') })
        $reboot = @($rows | Where-Object Status -eq 'RebootRequired')
        $code = if ($hard.Count -gt 0) { 2 } elseif ($reboot.Count -gt 0) { 3010 } else { 0 }
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = $code; RunDirectory = $run; Selected = $selected.Count }
    } catch {
        $message = $_.Exception.Message
        if ($run) { $message | Set-Content -LiteralPath (Join-Path $run 'fatal-error.txt') -Encoding UTF8 }
        Write-Host ('Lỗi Setup apps: ' + $message) -ForegroundColor Red
        return [pscustomobject]@{ Rows = @(); ExitCode = 1; RunDirectory = $run; Selected = 0; Error = $message }
    } finally {
        if ($lock) { $lock.Dispose() }
        $ErrorActionPreference = $oldEap
    }
}

function Invoke-SystemTuning {
    param([switch]$Apply, [string]$ExpectedUserSid)
    $oldEap = $ErrorActionPreference
    $run = ''
    try {
        $ErrorActionPreference = 'Stop'
        if (-not $script:Settings) { throw 'Setup-PC setup-settings.json was not found.' }
        if ($script:Settings.schemaVersion -ne 1 -or $script:Settings.edition -ne 'SETUP') { throw 'This package only supports the SETUP edition.' }
        $run = Join-Path $script:RunLogRoot ('system_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        $null = New-Item -ItemType Directory -Path $run -Force
        $result = Invoke-WindowsTuning -Settings $script:Settings -RunDirectory $run -Apply:$Apply -ExpectedUserSid $ExpectedUserSid
        [IO.File]::WriteAllText((Join-Path $run 'summary.json'), (ConvertTo-Json -InputObject $result -Depth 16), (New-Object Text.UTF8Encoding($false)))
        $rows = if ($Apply) {
            @($result.Events | ForEach-Object { [pscustomobject]@{ Name = $_.Group; Status = $_.Status; Detail = $_.Detail } })
        } else {
            @($result.Plan | ForEach-Object { [pscustomobject]@{ Name = $_.Key; Status = 'Planned'; Detail = $_.Description } })
        }
        Write-SetupReport $run ('Cấu hình Windows - Setup') $rows
        Write-Host ('Báo cáo: ' + (Join-Path $run 'report.html'))
        return [pscustomobject]@{ Rows = $rows; ExitCode = $result.ExitCode; RunDirectory = $run }
    } catch {
        $message = $_.Exception.Message
        if ($run) {
            $message | Set-Content -LiteralPath (Join-Path $run 'fatal-error.txt') -Encoding UTF8
            Write-SetupReport $run 'Cấu hình Windows cần xem lại' @([pscustomobject]@{ Name = 'Configuration'; Status = 'Failed'; Detail = $message })
        }
        Write-Host ('ERROR: ' + $message) -ForegroundColor Red
        return [pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'Windows'; Status = 'Failed'; Detail = $message }); ExitCode = 1; RunDirectory = $run }
    } finally { $ErrorActionPreference = $oldEap }
}

# =============================================================================
# Account-Step.ps1 - khối code bước account.txt (xem Setup-Ke-Hoach-Sua.md, mục 4)
# =============================================================================

function Read-AccountFile {
    param([Parameter(Mandatory = $true)][string]$Path)
    $warnings = New-Object 'System.Collections.Generic.List[string]'
    $r = [pscustomobject]@{
        Exists = $false; Found = $false
        HasName = $false; Name = ''
        HasPass = $false; Pass = ''
        Warnings = @()
    }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $r }
    $r.Exists = $true

    $bytes = [IO.File]::ReadAllBytes($Path)
    $text = ''
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $text = [Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3)
    } elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $text = [Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    } elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        $text = [Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2)
    } elseif ([Array]::IndexOf($bytes, [byte]0) -ge 0) {
        # Không BOM nhưng có byte 0 -> UTF-16 LE không BOM.
        $text = [Text.Encoding]::Unicode.GetString($bytes)
    } else {
        try {
            $text = (New-Object Text.UTF8Encoding($false, $true)).GetString($bytes)
        } catch {
            # Không phải UTF-8 hợp lệ (ví dụ lưu ANSI): thử Windows-1258 (tiếng Việt).
            try { $text = [Text.Encoding]::GetEncoding(1258).GetString($bytes) }
            catch { $text = [Text.Encoding]::Default.GetString($bytes) }
        }
    }
    $text = $text.TrimStart([char]0xFEFF)

    foreach ($line in ($text -split "\r\n|\r|\n")) {
        $m = [regex]::Match($line, '^\s*(Name|Pass)\s*:(.*)$', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if (-not $m.Success) { continue }
        $key = $m.Groups[1].Value.ToLowerInvariant()
        $value = $m.Groups[2].Value.Trim()
        if ($key -eq 'name') {
            if ($r.HasName) { $warnings.Add('Có nhiều dòng Name: chỉ dùng dòng đầu tiên.'); continue }
            $r.HasName = $true; $r.Name = $value
        } else {
            if ($r.HasPass) { $warnings.Add('Có nhiều dòng Pass: chỉ dùng dòng đầu tiên.'); continue }
            $r.HasPass = $true; $r.Pass = $value
        }
    }
    $r.Found = ($r.HasName -or $r.HasPass)
    $r.Warnings = @($warnings.ToArray())
    return $r
}

function Test-AccountNameValid {
    # Trả về $null nếu hợp lệ, ngược lại là lý do (chuỗi).
    param([string]$Name, [string[]]$GroupNames = @())
    if ([string]::IsNullOrWhiteSpace($Name)) { return 'Tên trống.' }
    if ($Name.Length -gt 20) { return 'Tên dài quá 20 ký tự (giới hạn của Windows).' }
    if ($Name -match '["/\\\[\]:;|=,+*?<>@]') { return 'Tên chứa ký tự Windows không cho phép: " / \ [ ] : ; | = , + * ? < > @' }
    if ($Name -match '^[\s.]+$') { return 'Tên chỉ gồm dấu chấm hoặc khoảng trắng.' }
    if ($Name -match '[\x00-\x1F]') { return 'Tên chứa ký tự điều khiển.' }
    $reserved = @('Administrator', 'Guest', 'DefaultAccount', 'WDAGUtilityAccount', 'SYSTEM', 'Everyone',
        'Administrators', 'Users', 'Guests', 'None', 'Authenticated Users')
    foreach ($r in $reserved) { if ($Name -ieq $r) { return ('Tên "' + $Name + '" là tên hệ thống, không dùng.') } }
    foreach ($g in $GroupNames) { if ($g -and $Name -ieq $g) { return ('Tên trùng tên nhóm cục bộ "' + $g + '".') } }
    return $null
}

function Test-ComputerNameValid {
    # Trả về $true nếu dùng được làm tên máy (NetBIOS, tối đa 15 ký tự, chữ/số/gạch nối).
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    if ($Name -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9-]{0,13}[A-Za-z0-9])?$') { return $false }
    if ($Name -match '^[0-9]+$') { return $false }
    return $true
}

function Get-AccountPlan {
    param(
        [Parameter(Mandatory = $true)]$Parsed,
        [Parameter(Mandatory = $true)][string]$CurrentUser,
        [bool]$CurrentIsMicrosoftAccount = $false,
        [string[]]$ExistingUsers = @(),
        [string]$CurrentComputerName = '',
        [string[]]$GroupNames = @()
    )
    $plan = [pscustomobject]@{
        Action = 'Skip'; Reason = ''
        OldName = $CurrentUser; NewName = ''; Target = ''
        BlankPassword = $false
        RenameComputer = $false; NewComputerName = ''
        Notes = @()
    }
    $notes = New-Object 'System.Collections.Generic.List[string]'

    if (-not $Parsed.Exists) { $plan.Reason = 'Không có account.txt.'; return $plan }
    if (-not $Parsed.Found) { $plan.Reason = 'account.txt không có dòng Name: hay Pass: nào (file rỗng hoặc hỏng); không đổi gì.'; return $plan }
    if ($CurrentIsMicrosoftAccount) { $plan.Reason = 'Tài khoản đang dùng là tài khoản Microsoft; không đổi được kiểu local.'; return $plan }

    $explicitName = (-not [string]::IsNullOrEmpty($Parsed.Name))
    $name = $Parsed.Name
    if (-not $explicitName) { $name = 'Admin'; $notes.Add('Không có Name: dùng "Admin".') }
    $bad = Test-AccountNameValid -Name $name -GroupNames $GroupNames
    if ($bad) { $plan.Reason = 'Name không hợp lệ: ' + $bad; return $plan }

    $plan.NewName = $name
    $plan.Target = $name
    $plan.BlankPassword = [string]::IsNullOrEmpty($Parsed.Pass)
    if (-not $Parsed.HasPass) { $notes.Add('Không có dòng Pass: coi như không mật khẩu.') }

    $existsOther = $false
    foreach ($u in $ExistingUsers) { if ($u -ieq $name -and $u -ine $CurrentUser) { $existsOther = $true } }

    if ($name -ieq $CurrentUser) {
        $plan.Action = 'SetPassword'
        $plan.Target = $CurrentUser
    } elseif ($existsOther) {
        $plan.Action = 'SetPasswordOther'
        $notes.Add('Tài khoản đã có trên máy, chỉ thay đổi mật khẩu.')
    } else {
        $plan.Action = 'RenameAndSetPassword'
        $notes.Add('Đổi tên tài khoản "' + $CurrentUser + '" thành "' + $name + '"; thư mục profile giữ nguyên.')
    }

    if ($explicitName -and (Test-ComputerNameValid -Name $name) -and ($name -ine $CurrentComputerName)) {
        $plan.RenameComputer = $true
        $plan.NewComputerName = $name
    } elseif ($explicitName -and -not (Test-ComputerNameValid -Name $name)) {
        $notes.Add('Name không dùng được làm tên máy (tối đa 15 ký tự, chỉ chữ/số/gạch nối); giữ nguyên tên máy.')
    }
    $plan.Notes = @($notes.ToArray())
    return $plan
}

# ---------------------------------------------------------------------------
# Phần có tác động hệ thống (chỉ chạy trên Windows, quyền Administrator)
# ---------------------------------------------------------------------------

function Initialize-AccountNative {
    if ('SetupAcct.Native' -as [type]) { return }
    Add-Type -Namespace SetupAcct -Name Native -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("advapi32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern bool LogonUser(string user, string domain, string password, int logonType, int logonProvider, out System.IntPtr token);
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)]
public static extern bool CloseHandle(System.IntPtr handle);
'@
}

function Test-LocalLogon {
    # Trả về 'Ok' | 'Wrong' | 'Unverified'. Đăng nhập thử kiểu Interactive (không tạo phiên thật).
    param([string]$Name, [string]$Password)
    try {
        Initialize-AccountNative
        $token = [IntPtr]::Zero
        $ok = [SetupAcct.Native]::LogonUser($Name, '.', $Password, 2, 0, [ref]$token)
        $err = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
        if ($ok) { [void][SetupAcct.Native]::CloseHandle($token); return 'Ok' }
        if ($err -eq 1326) { return 'Wrong' }       # sai tên/mật khẩu
        return 'Unverified'                          # ví dụ 1327 (hạn chế mật khẩu rỗng), 1385...
    } catch { return 'Unverified' }
}

function Set-LocalPasswordPolicyRelaxed {
    # Hạ độ dài tối thiểu về 0 và tắt độ phức tạp. Chỉ gọi khi đặt mật khẩu bị từ chối.
    $null = & net.exe accounts /minpwlen:0 2>&1
    $stamp = [guid]::NewGuid().ToString('N')
    $cfg = Join-Path $env:TEMP ('secpol_' + $stamp + '.inf')
    $db = Join-Path $env:TEMP ('secpol_' + $stamp + '.sdb')
    try {
        $null = & secedit.exe /export /cfg $cfg /areas SECURITYPOLICY 2>&1
        if (Test-Path -LiteralPath $cfg) {
            $content = Get-Content -LiteralPath $cfg -Encoding Unicode
            $content = $content -replace 'PasswordComplexity\s*=\s*1', 'PasswordComplexity = 0'
            $content = $content -replace 'MinimumPasswordLength\s*=\s*\d+', 'MinimumPasswordLength = 0'
            $content | Set-Content -LiteralPath $cfg -Encoding Unicode
            $null = & secedit.exe /configure /db $db /cfg $cfg /areas SECURITYPOLICY /quiet 2>&1
        }
    } finally {
        Remove-Item -LiteralPath $cfg, $db -Force -ErrorAction SilentlyContinue
    }
}

function Set-LocalPasswordOnce {
    # Một lần thử đặt mật khẩu; ném lỗi nếu mọi cách đều thất bại. Không bao giờ in mật khẩu.
    param([string]$Name, [string]$Password)
    $errors = New-Object 'System.Collections.Generic.List[string]'
    $secure = New-Object System.Security.SecureString
    foreach ($ch in $Password.ToCharArray()) { $secure.AppendChar($ch) }
    $secure.MakeReadOnly()
    try { Set-LocalUser -Name $Name -Password $secure -ErrorAction Stop; return } catch { $errors.Add('Set-LocalUser: ' + $_.Exception.Message) }
    try {
        $user = [ADSI]('WinNT://./' + $Name + ',user')
        $user.SetPassword($Password)
        $user.SetInfo()
        return
    } catch { $errors.Add('ADSI: ' + $_.Exception.Message) }
    if ($Password.Length -eq 0) {
        # Cách cuối cho mật khẩu rỗng: qua cmd để tham số "" không bị PowerShell 5.1 làm rơi.
        $out = & cmd.exe /c ('net user "' + $Name + '" ""') 2>&1
        if ($LASTEXITCODE -eq 0) { return }
        $errors.Add('net user: ' + ($out -join ' '))
    }
    throw ($errors -join ' | ')
}

function Set-LocalPasswordSafe {
    param([string]$Name, [string]$Password)
    try {
        Set-LocalPasswordOnce -Name $Name -Password $Password
    } catch {
        # Có thể do chính sách mật khẩu (độ dài tối thiểu/độ phức tạp): hạ chính sách rồi thử lại 1 lần.
        Write-Log 'Đặt mật khẩu bị từ chối; hạ chính sách mật khẩu cục bộ (độ dài tối thiểu = 0) rồi thử lại.' 'WARN'
        Set-LocalPasswordPolicyRelaxed
        Set-LocalPasswordOnce -Name $Name -Password $Password
    }
}

function Update-UserBoundTasks {
    # Sau khi đổi tên tài khoản: ghi lại UserId (theo SID) cho các tác vụ do script tạo.
    param([string]$Sid, [string[]]$TaskNames = @('EVKey - Vietnamese Keyboard'))
    $rows = @()
    foreach ($taskName in $TaskNames) {
        try {
            $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            if (-not $task) { continue }
            [xml]$xml = Export-ScheduledTask -TaskName $taskName -ErrorAction Stop
            $ns = New-Object System.Xml.XmlNamespaceManager($xml.NameTable)
            $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
            foreach ($node in @($xml.SelectNodes('//t:UserId', $ns))) { $node.InnerText = $Sid }
            Register-ScheduledTask -TaskName $taskName -Xml $xml.OuterXml -Force -ErrorAction Stop | Out-Null
            $rows += ('Tác vụ "' + $taskName + '" đã gắn lại theo SID.')
        } catch {
            $rows += ('Không cập nhật được tác vụ "' + $taskName + '": ' + $_.Exception.Message)
        }
    }
    return $rows
}

function Invoke-LocalAccountSetup {
    param([Parameter(Mandatory = $true)][string]$Path, [switch]$Apply)
    $rows = New-Object 'System.Collections.Generic.List[object]'
    $exit = 0
    $plain = $null
    try {
        $parsed = Read-AccountFile -Path $Path
        foreach ($w in $parsed.Warnings) { Write-Log $w 'WARN' }

        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $curName = ($identity.Name -split '\\')[-1]
        $curSid = $identity.User.Value
        $isMs = $false
        try { $isMs = ((Get-LocalUser -SID $curSid -ErrorAction Stop).PrincipalSource.ToString() -eq 'MicrosoftAccount') } catch { }
        $existing = @(); $groups = @()
        try { $existing = @(Get-LocalUser -ErrorAction Stop | ForEach-Object { $_.Name }) } catch { }
        try { $groups = @(Get-LocalGroup -ErrorAction Stop | ForEach-Object { $_.Name }) } catch { }

        $plan = Get-AccountPlan -Parsed $parsed -CurrentUser $curName -CurrentIsMicrosoftAccount $isMs `
            -ExistingUsers $existing -CurrentComputerName $env:COMPUTERNAME -GroupNames $groups

        if ($plan.Action -eq 'Skip') {
            $rows.Add([pscustomobject]@{ Name = 'Tài khoản (account.txt)'; Status = 'Skipped'; Detail = $plan.Reason })
            Write-Log ('Bước tài khoản bỏ qua: ' + $plan.Reason) 'SKIP'
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
        }

        $passText = 'có mật khẩu'
        if ($plan.BlankPassword) { $passText = 'KHÔNG mật khẩu' }
        $summary = ('{0}: "{1}" -> "{2}" ({3})' -f $plan.Action, $plan.OldName, $plan.Target, $passText)
        foreach ($n in $plan.Notes) { Write-Log $n 'INFO' }
        if ($plan.RenameComputer) { Write-Log ('Sẽ đổi tên máy thành "' + $plan.NewComputerName + '" (cần Restart).') 'INFO' }

        if (-not $Apply) {
            $rows.Add([pscustomobject]@{ Name = 'Tài khoản (account.txt)'; Status = 'Planned'; Detail = $summary })
            if ($plan.RenameComputer) { $rows.Add([pscustomobject]@{ Name = 'Tên máy'; Status = 'Planned'; Detail = ($env:COMPUTERNAME + ' -> ' + $plan.NewComputerName) }) }
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
        }

        Write-Log 'Lưu ý: đổi tên/mật khẩu có thể làm mã PIN Windows Hello hiện có không dùng được; script không tự xoá PIN.' 'WARN'
        Add-Manual 'Tài khoản: nếu PIN Windows Hello không đăng nhập được, tạo lại PIN trong Settings > Accounts > Sign-in options.'

        # 1) Đổi tên (nếu cần)
        if ($plan.Action -eq 'RenameAndSetPassword') {
            try {
                Rename-LocalUser -Name $plan.OldName -NewName $plan.NewName -ErrorAction Stop
                $profilePath = ''
                try { $profilePath = (Get-CimInstance Win32_UserProfile -Filter ("SID='" + $curSid + "'") -ErrorAction Stop).LocalPath } catch { }
                $rows.Add([pscustomobject]@{ Name = 'Đổi tên tài khoản'; Status = 'Completed'; Detail = ($plan.OldName + ' -> ' + $plan.NewName + '; profile giữ ' + $profilePath) })
                Write-Log ('Đã đổi tên tài khoản: ' + $plan.OldName + ' -> ' + $plan.NewName) 'OK'
                $fixed = @(Update-UserBoundTasks -Sid $curSid)
                foreach ($f in $fixed) { Write-Log $f 'INFO' }
                Add-Manual 'G-Helper: nếu mục "Run on startup" không chạy sau khi đổi tên tài khoản, tắt rồi bật lại trong cài đặt G-Helper.'
            } catch {
                $rows.Add([pscustomobject]@{ Name = 'Đổi tên tài khoản'; Status = 'Failed'; Detail = $_.Exception.Message })
                Add-Issue ('Không đổi được tên tài khoản: ' + $_.Exception.Message)
                return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 2; RunDirectory = '' }
            }
        }

        # 2) Đặt mật khẩu
        $plain = [string]$parsed.Pass
        try {
            Set-LocalPasswordSafe -Name $plan.Target -Password $plain
            $verify = Test-LocalLogon -Name $plan.Target -Password $plain
            if ($verify -eq 'Wrong') { throw 'Đã đặt mật khẩu nhưng đăng nhập thử báo sai mật khẩu.' }
            $detail = $passText
            if ($verify -eq 'Unverified') { $detail = $passText + ' (chưa xác minh được bằng đăng nhập thử)' }
            $rows.Add([pscustomobject]@{ Name = ('Mật khẩu: ' + $plan.Target); Status = 'Completed'; Detail = $detail })
            Write-Log ('Đã đặt mật khẩu cho "' + $plan.Target + '" (' + $detail + ').') 'OK'
        } catch {
            $msg = $_.Exception.Message
            if ($plain) { $msg = $msg.Replace($plain, '***') }
            $rows.Add([pscustomobject]@{ Name = ('Mật khẩu: ' + $plan.Target); Status = 'Failed'; Detail = $msg })
            Add-Issue ('Không đặt được mật khẩu cho "' + $plan.Target + '": ' + $msg)
            $exit = 2
        }

        # 3) Mật khẩu không hết hạn
        try {
            Set-LocalUser -Name $plan.Target -PasswordNeverExpires $true -ErrorAction Stop
            $rows.Add([pscustomobject]@{ Name = ('Hết hạn mật khẩu: ' + $plan.Target); Status = 'Completed'; Detail = 'Không bao giờ hết hạn' })
        } catch {
            $rows.Add([pscustomobject]@{ Name = ('Hết hạn mật khẩu: ' + $plan.Target); Status = 'Failed'; Detail = $_.Exception.Message })
            $exit = 2
        }

        # 4) Tên máy
        if ($plan.RenameComputer) {
            try {
                Rename-Computer -NewName $plan.NewComputerName -Force -ErrorAction Stop
                $rows.Add([pscustomobject]@{ Name = 'Tên máy'; Status = 'Completed'; Detail = ($env:COMPUTERNAME + ' -> ' + $plan.NewComputerName + ' (hiệu lực sau Restart)') })
            } catch {
                $rows.Add([pscustomobject]@{ Name = 'Tên máy'; Status = 'Failed'; Detail = $_.Exception.Message })
                Add-Issue ('Không đổi được tên máy: ' + $_.Exception.Message)
                $exit = 2
            }
        }

        Add-Manual 'Tài khoản/tên máy: dùng Restart (Khởi động lại), KHÔNG dùng Shut down, vì Fast Startup làm tên/phiên cũ không được nạp lại hoàn toàn.'
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = $exit; RunDirectory = '' }
    } catch {
        $rows.Add([pscustomobject]@{ Name = 'Tài khoản (account.txt)'; Status = 'Failed'; Detail = $_.Exception.Message })
        Add-Issue ('Bước tài khoản lỗi: ' + $_.Exception.Message)
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 2; RunDirectory = '' }
    } finally {
        $plain = $null
        [GC]::Collect()
    }
}

# =============================================================================
# XmlOverrides-Step.ps1 - BẢN THAM CHIẾU cho nhóm "script thắng XML"
# (xem Setup-Ke-Hoach-Sua.md, mục 5)
# =============================================================================

function Get-OverrideFlag {
    # Đọc cờ trong setup-settings.json > xmlOverrides; thiếu thì dùng mặc định.
    param([string]$Name, [bool]$Default = $true)
    $o = $null
    if ($script:Settings -and $script:Settings.PSObject.Properties['xmlOverrides']) { $o = $script:Settings.xmlOverrides }
    if ($o -and $o.PSObject.Properties[$Name]) { return [bool]$o.$Name }
    return $Default
}

# ---- hàm thuần --------------------------------------------------------------

function Test-IsLaptopChassis {
    # ChassisTypes của Win32_SystemEnclosure: 8 Portable, 9 Laptop, 10 Notebook, 11 Handheld,
    # 12 Docking Station, 14 Sub Notebook, 18 Expansion Chassis(?), 21 Peripheral(?), 30 Tablet,
    # 31 Convertible, 32 Detachable.
    param([int[]]$ChassisTypes)
    foreach ($t in $ChassisTypes) { if (@(8, 9, 10, 11, 14, 30, 31, 32) -contains $t) { return $true } }
    return $false
}

function Get-IsLaptopChassis {
    $types = @()
    try { $types = @((Get-CimInstance Win32_SystemEnclosure -ErrorAction Stop).ChassisTypes) } catch { }
    return (Test-IsLaptopChassis -ChassisTypes $types)
}

function Get-SysMainTarget {
    # Quyết định đã chốt: tắt SysMain mọi máy. Bảo vệ thêm: ổ hệ thống là HDD thì để Automatic;
    # không rõ loại ổ thì KHÔNG đụng.
    param([string]$MediaType)
    switch ($MediaType) {
        'SSD' { return 'Disabled' }
        'SCM' { return 'Disabled' }
        'HDD' { return 'Automatic' }
        default { return 'Leave' }
    }
}

function Get-VirtualizationFeatureSet {
    # Home không có Hyper-V / Sandbox. Trả về danh sách tính năng DISM cần bật.
    param([string]$EditionId)
    $homeEditions = @('Core', 'CoreN', 'CoreSingleLanguage', 'CoreCountrySpecific')
    $set = @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform')
    if ($homeEditions -notcontains $EditionId) {
        $set += @('Microsoft-Hyper-V-All', 'Containers-DisposableClientVM', 'HypervisorPlatform')
    }
    return $set
}

# ---- hàm có tác động hệ thống ------------------------------------------------

function Get-SystemDiskMediaType {
    try {
        $letter = $env:SystemDrive.TrimEnd(':')
        $disk = Get-Partition -DriveLetter $letter -ErrorAction Stop | Get-Disk -ErrorAction Stop
        $pd = Get-PhysicalDisk -ErrorAction Stop | Where-Object { $_.DeviceId -eq [string]$disk.Number } | Select-Object -First 1
        if ($pd) { return [string]$pd.MediaType }
    } catch { }
    return 'Unspecified'
}

function Wait-XmlPostRestart {
    # XML đăng ký tác vụ 'PostRestartOnlineMaintenance' (XML dòng 147). Tác vụ tự huỷ đăng ký khi xong
    # (dòng 410). Chỉ chờ khi nó ĐANG CHẠY; Ready/không có thì đi tiếp sang bước dọn phần sót.
    param([int]$TimeoutMinutes = 15)
    $name = 'PostRestartOnlineMaintenance'
    $task = Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
    if (-not $task) { return 'Không có tác vụ sau-restart của XML (đã xong hoặc chưa từng có).' }
    if ([string]$task.State -ne 'Running') { return ('Tác vụ XML đang ở trạng thái ' + $task.State + '; không chờ, sẽ dọn phần còn sót.') }
    Write-Log ('Đang chờ tác vụ XML "' + $name + '" chạy xong (tối đa ' + $TimeoutMinutes + ' phút)...') 'INFO'
    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 10
        $task = Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
        if (-not $task -or [string]$task.State -ne 'Running') { return 'Tác vụ XML đã chạy xong.' }
    }
    return 'Hết thời gian chờ tác vụ XML; sẽ dọn phần còn sót.'
}

function Remove-XmlOfflineGuardLeftovers {
    # Đảo lại "offline guard" của XML nếu còn sót (XML dòng 177-199 đặt, 252-272 gỡ).
    # Trả về danh sách mô tả những gì đã gỡ (rỗng = không có gì sót).
    $done = New-Object 'System.Collections.Generic.List[string]'

    # 1) Luật firewall chặn mọi kết nối ra (dòng 148, 198)
    $guard = '[Setup] PreRestart Offline Guard'
    $rules = @(Get-NetFirewallRule -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -eq $guard })
    foreach ($r in $rules) { $r | Remove-NetFirewallRule -ErrorAction SilentlyContinue }
    if ($rules.Count -gt 0) { $done.Add('Gỡ luật firewall chặn mọi kết nối ra (' + $rules.Count + ').') }

    # 2) Policy chặn Windows Update (dòng 179-184, 257-260). KHÔNG gỡ ExcludeWUDriversInQualityUpdate (đã chốt giữ).
    $wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    foreach ($pair in @(@("$wu\AU", 'NoAutoUpdate'), @($wu, 'DisableWindowsUpdateAccess'), @($wu, 'WUServer'), @($wu, 'WUStatusServer'))) {
        if ((Test-Path -LiteralPath $pair[0]) -and ($null -ne (Get-ItemProperty -LiteralPath $pair[0] -Name $pair[1] -ErrorAction SilentlyContinue))) {
            Remove-ItemProperty -LiteralPath $pair[0] -Name $pair[1] -ErrorAction SilentlyContinue
            $done.Add('Gỡ policy ' + $pair[1] + '.')
        }
    }

    # 3) Ba policy cập nhật Defender (dòng 187-190) - XML KHÔNG tự gỡ; quyết định X10: gỡ.
    $sig = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender\Signature Updates'
    foreach ($n in @('DisableUpdateOnStartupWithoutEngine', 'ForceUpdateFromMU', 'FallbackOrder')) {
        if ((Test-Path -LiteralPath $sig) -and ($null -ne (Get-ItemProperty -LiteralPath $sig -Name $n -ErrorAction SilentlyContinue))) {
            Remove-ItemProperty -LiteralPath $sig -Name $n -ErrorAction SilentlyContinue
            $done.Add('Gỡ policy Defender Signature Updates: ' + $n + '.')
        }
    }

    # 4) Dịch vụ cập nhật bị đặt Start=4 (dòng 192-195); XML gỡ về 3 (dòng 266-271).
    foreach ($svc in @('BITS', 'wuauserv', 'UsoSvc', 'WaaSMedicSvc')) {
        $key = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $svc
        $start = $null
        try { $start = (Get-ItemProperty -LiteralPath $key -Name Start -ErrorAction Stop).Start } catch { }
        if ($start -eq 4) {
            & reg.exe add ('HKLM\SYSTEM\CurrentControlSet\Services\' + $svc) /v Start /t REG_DWORD /d 3 /f | Out-Null
            $done.Add('Đặt lại dịch vụ ' + $svc + ' từ Disabled về Manual.')
        }
    }

    # 5) Mục hosts chặn Windows Update (dòng 235-238 chỉ có 2 tên miền)
    $hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
    try {
        $content = Get-Content -LiteralPath $hostsPath -Raw -ErrorAction Stop
        $new = $content
        foreach ($d in @('sls.update.microsoft.com.akadns.net', 'fe2.update.microsoft.com.akadns.net')) {
            $new = $new -replace ('(?im)^\s*0\.0\.0\.0\s+' + [regex]::Escape($d) + '\s*(?:#.*)?\r?\n?'), ''
        }
        if ($new -ne $content) {
            Set-Content -LiteralPath $hostsPath -Value $new.TrimEnd() -Encoding ASCII -ErrorAction Stop
            $done.Add('Gỡ mục hosts chặn Windows Update.')
        }
    } catch { Write-Log ('Không dọn được hosts: ' + $_.Exception.Message) 'WARN' }

    return @($done.ToArray())
}

function Set-PowerSchemeCleanup {
    # XML nhân bản scheme "Ultimate Performance" (dòng 1834) và đặt boost Aggressive (1886-1887).
    # Quyết định X1: Balanced thắng; xoá scheme Ultimate thừa (không xoá scheme đang active).
    $done = New-Object 'System.Collections.Generic.List[string]'
    $balanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
    $active = (& powercfg.exe /getactivescheme 2>&1) -join ' '
    if ($active -notmatch $balanced) {
        & powercfg.exe /setactive SCHEME_BALANCED | Out-Null
        $done.Add('Đặt Balanced làm scheme đang dùng.')
        $active = (& powercfg.exe /getactivescheme 2>&1) -join ' '
    }
    foreach ($line in (& powercfg.exe /list 2>&1)) {
        $m = [regex]::Match([string]$line, '([0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})\s+\((.+?)\)')
        if (-not $m.Success) { continue }
        $guid = $m.Groups[1].Value; $nm = $m.Groups[2].Value
        if ($nm -match 'Ultimate Performance' -and $active -notmatch $guid) {
            & powercfg.exe /delete $guid | Out-Null
            $done.Add('Xoá scheme "' + $nm + '" (' + $guid + ').')
        }
    }
    return @($done.ToArray())
}

function Set-SysMainPolicy {
    $media = Get-SystemDiskMediaType
    $target = Get-SysMainTarget -MediaType $media
    $svc = Get-Service -Name 'SysMain' -ErrorAction SilentlyContinue
    if (-not $svc) { return 'Không có dịch vụ SysMain.' }
    if ($target -eq 'Leave') { return ('Ổ hệ thống loại "' + $media + '": không đụng SysMain.') }
    if ($target -eq 'Disabled') {
        if ([string]$svc.StartType -eq 'Disabled') { return 'SysMain đã Disabled (ổ ' + $media + ').' }
        Set-Service -Name 'SysMain' -StartupType Disabled -ErrorAction Stop
        Stop-Service -Name 'SysMain' -Force -ErrorAction SilentlyContinue
        return 'Tắt SysMain (ổ ' + $media + ').'
    }
    if ([string]$svc.StartType -eq 'Automatic') { return 'SysMain đã Automatic (ổ HDD).' }
    Set-Service -Name 'SysMain' -StartupType Automatic -ErrorAction Stop
    Start-Service -Name 'SysMain' -ErrorAction SilentlyContinue
    return 'Bật lại SysMain (ổ HDD cần).'
}

function Set-LocationSoftOff {
    # Quyết định X6 a: "tắt mềm". XML đặt policy khoá cứng (dòng 596, 1579) + tắt lfsvc/MapsBroker.
    $done = New-Object 'System.Collections.Generic.List[string]'
    foreach ($hive in @('HKLM:', 'HKCU:')) {
        $policy = $hive + '\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors'
        if ((Test-Path -LiteralPath $policy) -and ($null -ne (Get-ItemProperty -LiteralPath $policy -Name DisableLocation -ErrorAction SilentlyContinue))) {
            Remove-ItemProperty -LiteralPath $policy -Name DisableLocation -ErrorAction SilentlyContinue
            $done.Add('Gỡ policy DisableLocation (' + $hive + ').')
        }
        $consent = $hive + '\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location'
        if (-not (Test-Path -LiteralPath $consent)) { New-Item -Path $consent -Force | Out-Null }
        $cur = (Get-ItemProperty -LiteralPath $consent -Name Value -ErrorAction SilentlyContinue).Value
        if ($cur -ne 'Deny') {
            Set-ItemProperty -LiteralPath $consent -Name Value -Value 'Deny' -Type String
            $done.Add('Đặt công tắc định vị = Off (' + $hive + ').')
        }
    }
    foreach ($s in @('lfsvc', 'MapsBroker')) {
        $svc = Get-Service -Name $s -ErrorAction SilentlyContinue
        if ($svc -and [string]$svc.StartType -eq 'Disabled') {
            Set-Service -Name $s -StartupType Manual -ErrorAction SilentlyContinue
            $done.Add('Dịch vụ ' + $s + ': Disabled -> Manual.')
        }
    }
    return @($done.ToArray())
}

function Undo-XmlRegistryTweaks {
    # Quyết định X18 (chưa được trả lời -> dùng mặc định ★ "H" = hoàn tác về mặc định Windows):
    #   disable8dot3 (dòng 1859), DisablePagingExecutive (1863), TCP DefaultTTL/Tcp1323Opts/TcpMaxDupAcks (1828-1830),
    #   TcpAckFrequency/TCPNoDelay theo từng interface (1807-1808), cache DNS (1871-1874).
    # GIỮ (G): disableLastAccess (1855), LargeSystemCache (1882), NetworkThrottlingIndex (1813/1878), SystemResponsiveness (1814/2052).
    $done = New-Object 'System.Collections.Generic.List[string]'

    $behavior = (& fsutil.exe behavior query disable8dot3 2>&1) -join ' '
    if ($behavior -match '=\s*1\b' -or $behavior -match 'DisableNameCreation\s*=\s*1') {
        & fsutil.exe behavior set disable8dot3 2 | Out-Null
        $done.Add('disable8dot3 về mặc định (2 = theo từng ổ).')
    }

    $mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
    $dpe = (Get-ItemProperty -LiteralPath $mm -Name DisablePagingExecutive -ErrorAction SilentlyContinue).DisablePagingExecutive
    if ($dpe -eq 1) { Set-ItemProperty -LiteralPath $mm -Name DisablePagingExecutive -Value 0 -Type DWord; $done.Add('DisablePagingExecutive = 0.') }

    $tcp = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'
    foreach ($n in @('DefaultTTL', 'Tcp1323Opts', 'TcpMaxDupAcks')) {
        if ($null -ne (Get-ItemProperty -LiteralPath $tcp -Name $n -ErrorAction SilentlyContinue)) {
            Remove-ItemProperty -LiteralPath $tcp -Name $n -ErrorAction SilentlyContinue
            $done.Add('Xoá TCP ' + $n + ' (về mặc định).')
        }
    }
    $ifRoot = $tcp + '\Interfaces'
    if (Test-Path -LiteralPath $ifRoot) {
        foreach ($k in (Get-ChildItem -LiteralPath $ifRoot -ErrorAction SilentlyContinue)) {
            foreach ($n in @('TcpAckFrequency', 'TCPNoDelay')) {
                if ($null -ne (Get-ItemProperty -LiteralPath $k.PSPath -Name $n -ErrorAction SilentlyContinue)) {
                    Remove-ItemProperty -LiteralPath $k.PSPath -Name $n -ErrorAction SilentlyContinue
                    $done.Add('Xoá ' + $n + ' ở interface ' + $k.PSChildName + '.')
                }
            }
        }
    }
    $dns = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters'
    foreach ($n in @('CacheHashTableBucketSize', 'CacheHashTableSize', 'MaxCacheEntryTtlLimit', 'MaxSOACacheEntryTtlLimit')) {
        if ($null -ne (Get-ItemProperty -LiteralPath $dns -Name $n -ErrorAction SilentlyContinue)) {
            Remove-ItemProperty -LiteralPath $dns -Name $n -ErrorAction SilentlyContinue
            $done.Add('Xoá DNS cache ' + $n + ' (về mặc định).')
        }
    }
    return @($done.ToArray())
}

function Undo-XmlBcdeditCpuTweaks {
    # XML [9D] (dòng 2000-2042) áp tinh chỉnh bcdedit riêng cho i5-12500H lên MỌI máy.
    # Máy không phải 12500H: xoá các giá trị dễ phản tác dụng (disabledynamictick tốn pin, tscsyncpolicy, x2apicpolicy).
    $cpu = ''
    try { $cpu = [string](Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).Name } catch { }
    if ($cpu -match '12500H') { return @('CPU là i5-12500H: giữ tinh chỉnh bcdedit của XML.') }
    $done = New-Object 'System.Collections.Generic.List[string]'
    $enum = (& bcdedit.exe /enum '{current}' 2>&1) -join "`n"
    foreach ($v in @('disabledynamictick', 'tscsyncpolicy', 'x2apicpolicy')) {
        if ($enum -match ('(?im)^\s*' + $v + '\s')) {
            & bcdedit.exe /deletevalue $v | Out-Null
            $done.Add('bcdedit: xoá ' + $v + ' (CPU "' + $cpu + '" không phải i5-12500H).')
        }
    }
    return @($done.ToArray())
}

function Enable-AllVirtualization {
    # Quyết định V1/V4: bật cả WSL2 + VMP + Hyper-V + Sandbox (Home thì chỉ WSL/VMP). Vanguard: xem rủi ro trong kế hoạch.
    $edition = ''
    try { $edition = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop).EditionID } catch { }
    $done = New-Object 'System.Collections.Generic.List[string]'
    $needReboot = $false
    foreach ($f in (Get-VirtualizationFeatureSet -EditionId $edition)) {
        $state = $null
        try { $state = [string](Get-WindowsOptionalFeature -Online -FeatureName $f -ErrorAction Stop).State } catch { $done.Add('Không đọc được trạng thái ' + $f + ' (bỏ qua).'); continue }
        if ($state -eq 'Enabled') { continue }
        $r = Enable-WindowsOptionalFeature -Online -FeatureName $f -All -NoRestart -ErrorAction Stop
        $done.Add('Bật tính năng ' + $f + '.')
        if ($r.RestartNeeded) { $needReboot = $true }
    }
    & bcdedit.exe /set hypervisorlaunchtype auto | Out-Null
    if ($needReboot) { Add-Manual 'Ảo hoá (WSL2/Hyper-V/Sandbox): cần Restart để các tính năng mới bật có hiệu lực.' }
    return @($done.ToArray())
}

function Invoke-XmlOverrides {
    param([switch]$Apply)
    $rows = New-Object 'System.Collections.Generic.List[object]'
    $exit = 0
    $steps = @(
        @{ Name = 'Chờ tác vụ sau-restart của XML'; Flag = 'waitPostRestart'; Do = { Wait-XmlPostRestart -TimeoutMinutes 15 } },
        @{ Name = 'Gỡ khoá offline/Windows Update/Defender còn sót'; Flag = 'removeGuardLeftovers'; Do = { Remove-XmlOfflineGuardLeftovers } },
        @{ Name = 'Nguồn điện: Balanced thắng, xoá Ultimate thừa'; Flag = 'powerBalanced'; Do = { Set-PowerSchemeCleanup } },
        @{ Name = 'SysMain'; Flag = 'sysMainDisabled'; Do = { Set-SysMainPolicy } },
        @{ Name = 'Định vị: tắt mềm'; Flag = 'locationSoftOff'; Do = { Set-LocationSoftOff } },
        @{ Name = 'Hotspot/ICS luôn bật lại'; Flag = 'hotspotAlways'; Do = { Enable-MobileHotspotServices; 'Đã gọi Enable-MobileHotspotServices.' } },
        @{ Name = 'Hoàn tác tinh chỉnh registry/TCP/DNS cache'; Flag = 'revertRegistryTweaks'; Do = { Undo-XmlRegistryTweaks } },
        @{ Name = 'Hoàn tác bcdedit riêng i5-12500H trên CPU khác'; Flag = 'revertBcdeditCpuTweaks'; Do = { Undo-XmlBcdeditCpuTweaks } },
        @{ Name = 'Ảo hoá: bật WSL2/VMP/Hyper-V/Sandbox'; Flag = 'enableVirtualization'; Do = { Enable-AllVirtualization } }
    )
    foreach ($s in $steps) {
        if (-not (Get-OverrideFlag -Name $s.Flag -Default $true)) {
            $rows.Add([pscustomobject]@{ Name = $s.Name; Status = 'Skipped'; Detail = ('Tắt bằng setup-settings.json (' + $s.Flag + ')') })
            continue
        }
        if (-not $Apply) {
            $rows.Add([pscustomobject]@{ Name = $s.Name; Status = 'Planned'; Detail = 'Sẽ kiểm tra và đảo nếu cần' })
            continue
        }
        try {
            $out = @(& $s.Do) | Where-Object { $_ }
            if ($out.Count -eq 0) {
                $rows.Add([pscustomobject]@{ Name = $s.Name; Status = 'Exists'; Detail = 'Không có gì cần đổi' })
            } else {
                $rows.Add([pscustomobject]@{ Name = $s.Name; Status = 'Completed'; Detail = ($out -join ' | ') })
                foreach ($o in $out) { Write-Log ('XML override - ' + $s.Name + ': ' + $o) 'OK' }
            }
        } catch {
            $rows.Add([pscustomobject]@{ Name = $s.Name; Status = 'Failed'; Detail = $_.Exception.Message })
            Add-Issue ('XML override lỗi (' + $s.Name + '): ' + $_.Exception.Message)
            $exit = 2
        }
    }
    return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = $exit; RunDirectory = '' }
}

function Invoke-WdStructure {
    param([string]$Root = $script:WdRoot, [switch]$Apply)
    $oldEap = $ErrorActionPreference
    $run = ''
    try {
        $ErrorActionPreference = 'Stop'
        $rootPath = Assert-PlainFolderPath $Root
        if (-not (Test-Path -LiteralPath ([IO.Path]::GetPathRoot($rootPath)) -PathType Container)) { throw 'Destination drive is missing.' }
        $relativePaths = @('01-Study', '02-Software', '03-Projects', '04-Media', '05-Games', '06-gguf', 'PC', 'PC\Desktop', 'PC\Downloads')
        $paths = @($rootPath) + @($relativePaths | ForEach-Object { Join-Path $rootPath $_ })
        $rows = New-Object 'System.Collections.Generic.List[object]'
        foreach ($path in $paths) {
            $null = Assert-PlainFolderPath $path
            if ((Test-Path -LiteralPath $path) -and -not (Test-Path -LiteralPath $path -PathType Container)) { throw ('A file occupies the folder path: ' + $path) }
            $exists = Test-Path -LiteralPath $path -PathType Container
            if (-not $exists -and $Apply) { $null = New-Item -ItemType Directory -Path $path -ErrorAction Stop }
            $rows.Add([pscustomobject]@{
                Name   = $path
                Status = $(if ($exists) { 'Exists' } elseif ($Apply) { 'Completed' } else { 'Planned' })
                Detail = $(if ($exists) { 'Already present' } else { 'Create folder' })
            })
        }
        $run = Join-Path $script:RunLogRoot ('wd_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff'))
        $null = New-Item -ItemType Directory -Path $run -Force
        Write-SetupReport $run 'Cấu trúc thư mục WD' @($rows.ToArray())
        if ($Apply) { Write-Host 'WD folder structure is ready. No files were moved.' }
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = $run }
    } catch {
        $message = $_.Exception.Message
        Write-Host ('ERROR: ' + $message) -ForegroundColor Red
        return [pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'WD'; Status = 'Failed'; Detail = $message }); ExitCode = 1; RunDirectory = $run }
    } finally { $ErrorActionPreference = $oldEap }
}

function Invoke-MoveFolders {
    param(
        [string]$DestDesktop = (Join-Path $script:WdRoot 'PC\Desktop'),
        [string]$DestDownloads = (Join-Path $script:WdRoot 'PC\Downloads'),
        [switch]$Apply,
        [string]$ExpectedUserSid,
        [bool]$DeleteOriginalsAfterVerify = (Get-SettingValue 'moveFolders.deleteOriginalsAfterVerify' $true)
    )
    $oldEap = $ErrorActionPreference
    $run = ''
    try {
        $ErrorActionPreference = 'Stop'
        if ($Apply -and $ExpectedUserSid -and [Security.Principal.WindowsIdentity]::GetCurrent().User.Value -ne $ExpectedUserSid) {
            throw 'The elevated process belongs to a different Windows user. No folder was moved.'
        }
        if (-not ('WdSetup.KnownFolders' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace WdSetup {
  public static class KnownFolders {
    [DllImport("shell32.dll", CharSet=CharSet.Unicode, ExactSpelling=true)]
    static extern int SHGetKnownFolderPath(ref Guid id,uint flags,IntPtr token,out IntPtr path);
    [DllImport("shell32.dll", CharSet=CharSet.Unicode, ExactSpelling=true)]
    static extern int SHSetKnownFolderPath(ref Guid id,uint flags,IntPtr token,string path);
    public static string Get(Guid id) {
      IntPtr p; int result=SHGetKnownFolderPath(ref id,0x4000,IntPtr.Zero,out p);
      Marshal.ThrowExceptionForHR(result);
      try { return Marshal.PtrToStringUni(p); } finally { Marshal.FreeCoTaskMem(p); }
    }
    public static void Set(Guid id,string path) { Marshal.ThrowExceptionForHR(SHSetKnownFolderPath(ref id,0,IntPtr.Zero,path)); }
  }
}
'@
        }
        $folders = @(
            [pscustomobject]@{ Name = 'Desktop'; Id = [guid]'B4BFCC3A-DB2C-424C-B029-7FE99A87C641'; Source = ''; Target = $DestDesktop },
            [pscustomobject]@{ Name = 'Downloads'; Id = [guid]'374DE290-123F-4565-9164-39C4925E467B'; Source = ''; Target = $DestDownloads }
        )
        foreach ($folder in $folders) {
            $folder.Source = [WdSetup.KnownFolders]::Get($folder.Id)
            $folder.Target = Assert-PlainFolderPath $folder.Target
            Assert-FolderPair $folder.Source $folder.Target
            $drive = [IO.Path]::GetPathRoot($folder.Target)
            if (-not (Test-Path -LiteralPath $drive)) { throw ("Destination drive missing: $drive") }
            if ($folder.Source -match '\\OneDrive(?: - [^\\]+)?\\') {
                throw ("OneDrive manages $($folder.Name). Turn off its folder backup in OneDrive before changing this location.")
            }
            Write-Host ($folder.Name + ': ' + $folder.Source + ' -> ' + $folder.Target)
        }
        if ($folders[0].Target -ieq $folders[1].Target -or $folders[0].Target.StartsWith($folders[1].Target + '\', [StringComparison]::OrdinalIgnoreCase) -or $folders[1].Target.StartsWith($folders[0].Target + '\', [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Desktop and Downloads must have separate, non-nested destinations.'
        }
        foreach ($sourceFolder in $folders) {
            foreach ($targetFolder in $folders) {
                if ($sourceFolder.Name -eq $targetFolder.Name) { continue }
                if ($sourceFolder.Source.TrimEnd('\') -ieq $targetFolder.Target) { throw 'A destination is the other Known Folder source.' }
                Assert-FolderPair $sourceFolder.Source $targetFolder.Target
            }
        }
        $changes = @($folders | Where-Object { $_.Source.TrimEnd('\') -ine $_.Target })
        $rows = New-Object 'System.Collections.Generic.List[object]'
        if ($changes.Count -eq 0) {
            foreach ($folder in $folders) { $rows.Add([pscustomobject]@{ Name = $folder.Name; Status = 'AlreadyRedirected'; Detail = ($folder.Source + ' -> ' + $folder.Target) }) }
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = $run }
        }
        if (-not $Apply) {
            foreach ($folder in $changes) { $rows.Add([pscustomobject]@{ Name = $folder.Name; Status = 'Planned'; Detail = ('Copy and verify ' + $folder.Source + ' -> ' + $folder.Target) }) }
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = $run }
        }
        $run = Join-Path $script:RunLogRoot ('folders_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff'))
        $null = New-Item -ItemType Directory -Path $run -Force
        $journalPath = Join-Path $run 'files.jsonl'
        $folders | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $run 'before.json') -Encoding UTF8
        foreach ($folder in $changes) {
            if (Test-Path -LiteralPath $folder.Source -PathType Container) {
                Copy-DataTreeVerified -Source $folder.Source -Target $folder.Target -Journal $journalPath
            } else {
                $null = New-Item -ItemType Directory -Path $folder.Target -Force
            }
        }
        $redirected = New-Object 'System.Collections.Generic.List[object]'
        try {
            foreach ($folder in $changes) {
                [WdSetup.KnownFolders]::Set($folder.Id, $folder.Target)
                $redirected.Add($folder)
                if ([WdSetup.KnownFolders]::Get($folder.Id).TrimEnd('\') -ine $folder.Target) { throw ("Known Folder verification failed: $($folder.Name)") }
                $rows.Add([pscustomobject]@{ Name = $folder.Name; Status = 'Completed'; Detail = ('Verified ' + $folder.Source + ' -> ' + $folder.Target) })
            }
        } catch {
            foreach ($folder in $redirected) {
                try { [WdSetup.KnownFolders]::Set($folder.Id, $folder.Source) }
                catch { Write-Warning "Could not restore $($folder.Name). Original path is recorded in $run\before.json" }
            }
            throw
        }
        Write-SetupReport $run 'Chuyển Desktop và Downloads' @($rows.ToArray())

        # Xoá bản gốc sau khi xác minh (nếu bật)
        if ($DeleteOriginalsAfterVerify -and (Test-Path -LiteralPath $journalPath)) {
            $copiedFiles = @()
            try {
                $copiedFiles = Get-Content -LiteralPath $journalPath -Encoding UTF8 | ForEach-Object { $_ | ConvertFrom-Json }
            } catch { }
            foreach ($record in $copiedFiles) {
                $sourcePath = $record.Source
                $targetPath = $record.Target
                $expectedHash = $record.SHA256
                $status = $record.Status

                if ($status -eq 'IdenticalKept') { continue }
                if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) { continue }
                if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) { continue }

                $canDelete = $false
                try {
                    $srcSize = (Get-Item -LiteralPath $sourcePath).Length
                    $dstSize = (Get-Item -LiteralPath $targetPath).Length
                    if ($srcSize -eq $dstSize) {
                        if ($srcSize -gt 100MB) {
                            $srcTime = (Get-Item -LiteralPath $sourcePath).LastWriteTimeUtc
                            $dstTime = (Get-Item -LiteralPath $targetPath).LastWriteTimeUtc
                            if ($srcTime -eq $dstTime) { $canDelete = $true }
                        } else {
                            $srcHash = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash
                            $dstHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash
                            if ($srcHash -eq $expectedHash -and $dstHash -eq $expectedHash) { $canDelete = $true }
                        }
                    }
                } catch { }

                if ($canDelete) {
                    try {
                        Remove-Item -LiteralPath $sourcePath -Force -ErrorAction Stop
                        $rows.Add([pscustomobject]@{ Name = 'Xoá bản gốc'; Status = 'Completed'; Detail = $sourcePath })
                    } catch {
                        $rows.Add([pscustomobject]@{ Name = 'Xoá bản gốc'; Status = 'Skipped'; Detail = ("File bị khoá/lỗi, giữ lại: $sourcePath - " + $_.Exception.Message) })
                        Add-Manual ("Còn file chưa xoá ở $sourcePath")
                    }
                } else {
                    $rows.Add([pscustomobject]@{ Name = 'Xoá bản gốc'; Status = 'Skipped'; Detail = ("Xác minh không khớp, giữ lại: $sourcePath") })
                    Add-Manual ("Còn file chưa xoá ở $sourcePath")
                }
            }

            foreach ($folder in $changes) {
                if (Test-Path -LiteralPath $folder.Source -PathType Container) {
                    try {
                        Get-ChildItem -LiteralPath $folder.Source -Recurse -Force -Directory | Sort-Object FullName -Descending | ForEach-Object {
                            if (-not (Get-ChildItem -LiteralPath $_.FullName -Force)) {
                                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
                            }
                        }
                    } catch { }
                }
            }
        } else {
            Write-Log 'Bản gốc được giữ nguyên (theo cài đặt moveFolders.deleteOriginalsAfterVerify).' 'INFO'
        }

        Write-Host "Verified. Original data retained. Sign out and back in to refresh Explorer. Journal: $run"
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = $run }
    } catch {
        $message = $_.Exception.Message
        Write-Host ('ERROR: ' + $message) -ForegroundColor Red
        return [pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'Folders'; Status = 'Failed'; Detail = $message }); ExitCode = 1; RunDirectory = $run }
    } finally { $ErrorActionPreference = $oldEap }
}

function Invoke-RevoLicense {
    param([switch]$Apply)
    $oldEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Stop'
        $bundled = $script:RevoLicensePath
        $source = if ($bundled -and (Test-Path -LiteralPath $bundled -PathType Leaf)) { $bundled } else { Join-Path $script:WdRoot '02-Software\ASoftware\Revo\revouninstallerpro5.lic' }
        $targetDir = Join-Path $env:ProgramData 'VS Revo Group\Revo Uninstaller Pro'
        $rows = New-Object 'System.Collections.Generic.List[object]'
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            $rows.Add([pscustomobject]@{ Name = 'Revo license'; Status = 'NotApplicable'; Detail = ('License file not found: ' + $source) })
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
        }
        $hash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
        $target = Join-Path $targetDir ([IO.Path]::GetFileName($source))
        Write-Host ('License file: ' + $source)
        Write-Host ('Destination: ' + $target)
        if (-not $Apply) {
            $rows.Add([pscustomobject]@{ Name = 'Revo license'; Status = 'Planned'; Detail = ('Restore ' + $source + ' -> ' + $target) })
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
        }
        $installed = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match '^Revo Uninstaller Pro' })
        if ($installed.Count -eq 0) {
            $rows.Add([pscustomobject]@{ Name = 'Revo license'; Status = 'NotApplicable'; Detail = 'Revo Uninstaller Pro is not installed.' })
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
        }
        $cursor = [IO.Path]::GetFullPath($targetDir)
        while ($cursor) {
            $item = Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue
            if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Destination contains a reparse point.' }
            $parent = [IO.Directory]::GetParent($cursor)
            $cursor = if ($parent) { $parent.FullName } else { $null }
        }
        $null = New-Item -ItemType Directory -Path $targetDir -Force
        if ((Test-Path -LiteralPath $target -PathType Leaf) -and (Get-FileHash -LiteralPath $target).Hash -eq $hash) {
            $rows.Add([pscustomobject]@{ Name = 'Revo license'; Status = 'Skipped'; Detail = 'Identical license file is already present.' })
            return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
        }
        if (Test-Path -LiteralPath $target) {
            $targetItem = Get-Item -LiteralPath $target -Force
            if ($targetItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'License destination is a link.' }
        }
        $pending = $target + '.pending-' + [guid]::NewGuid().ToString('N')
        [IO.File]::Copy($source, $pending, $false)
        if ((Get-FileHash -LiteralPath $pending).Hash -ne $hash) { throw 'License copy failed verification.' }
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            [IO.File]::Replace($pending, $target, ($target + '.before-' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff')))
        } else {
            [IO.File]::Move($pending, $target)
        }
        $rows.Add([pscustomobject]@{ Name = 'Revo license'; Status = 'Completed'; Detail = 'License file restored and verified. Check license acceptance inside Revo.' })
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = 0; RunDirectory = '' }
    } catch {
        $message = $_.Exception.Message
        Write-Host ('ERROR: ' + $message) -ForegroundColor Red
        return [pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'Revo license'; Status = 'Failed'; Detail = $message }); ExitCode = 1; RunDirectory = '' }
    } finally { $ErrorActionPreference = $oldEap }
}

function Invoke-SyncModels {
    param(
        [string]$ModelRoot = (Join-Path $script:WdRoot '06-gguf'),
        [string[]]$ImportFile = @(),
        [switch]$Apply,
        [string]$UserDirectory = $env:USERPROFILE
    )
    $oldEap = $ErrorActionPreference
    $run = ''
    try {
        $ErrorActionPreference = 'Stop'
        $modelRootPath = Assert-PlainFolderPath $ModelRoot
        $userRoot = [IO.Path]::GetFullPath($UserDirectory).TrimEnd('\')
        $parent = Assert-PlainFolderPath (Join-Path $userRoot '.lmstudio')
        $bionic = Assert-PlainFolderPath (Join-Path $parent 'apps\bionic\settings.json')
        $link = Join-Path $parent 'models'
        $applyNow = [bool]$Apply
        $run = Join-Path $script:RunLogRoot ('models_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        $null = New-Item -ItemType Directory -Path $run -Force
        $rows = New-Object 'System.Collections.Generic.List[object]'
        $save = { Write-SetupReport $run 'Đồng bộ Bionic / LM Studio' @($rows.ToArray()) }
        $assertChild = {
            param([string]$Path, [string]$RootPath)
            $full = [IO.Path]::GetFullPath($Path)
            if (-not $full.StartsWith($RootPath.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw ('Model target is outside its root: ' + $full) }
            return Assert-PlainFolderPath $full
        }
        if (-not (Test-Path -LiteralPath $modelRootPath)) {
            if ($applyNow) { $null = New-Item -ItemType Directory -Path $modelRootPath -Force }
            else { $rows.Add([pscustomobject]@{ Name = 'Root'; Status = 'Planned'; Detail = ('Tạo ' + $modelRootPath) }) }
        }
        if (Test-Path -LiteralPath $bionic -PathType Leaf) {
            $settings = Get-Content -LiteralPath $bionic -Raw -Encoding UTF8 | ConvertFrom-Json
            $alreadySet = [string]$settings.downloadsFolder -ieq $modelRootPath
            if ($applyNow -and -not $alreadySet) {
                Copy-Item -LiteralPath $bionic -Destination (Join-Path $run 'bionic-settings.before.json')
                $settings | Add-Member -NotePropertyName downloadsFolder -NotePropertyValue $modelRootPath -Force
                $text = ConvertTo-Json -InputObject $settings -Depth 50
                [IO.File]::WriteAllText($bionic, $text, (New-Object Text.UTF8Encoding($false)))
                $after = Get-Content -LiteralPath $bionic -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($after.downloadsFolder -ne $modelRootPath) { throw 'Bionic settings verification failed.' }
            }
            $rows.Add([pscustomobject]@{ Name = 'Bionic'; Status = $(if ($alreadySet) { 'Skipped' } elseif ($applyNow) { 'Completed' } else { 'Planned' }); Detail = ('downloadsFolder -> ' + $modelRootPath) })
        } else {
            $rows.Add([pscustomobject]@{ Name = 'Bionic'; Status = 'NotApplicable'; Detail = 'Chưa có settings.json của Bionic; mở ứng dụng lần đầu rồi chạy lại.' })
        }
        $existing = Get-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue
        $create = $true
        if ($existing) {
            if ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                $targets = @($existing.Target)
                if ($targets.Count -eq 1 -and [IO.Path]::GetFullPath($targets[0]).TrimEnd('\') -ieq $modelRootPath.TrimEnd('\')) { $create = $false }
            } elseif (-not $existing.PSIsContainer -or @(Get-ChildItem -LiteralPath $link -Force).Count -gt 0) {
                $create = $false
                $rows.Add([pscustomobject]@{ Name = 'Models junction'; Status = 'NeedsReview'; Detail = ('Giữ nguyên dữ liệu đang có tại ' + $link + '; cần chọn cách gộp trước khi đổi đường dẫn.') })
            }
        }
        if ($create) {
            if ($applyNow) {
                $null = New-Item -ItemType Directory -Path $parent -Force
                if ($existing) {
                    $backupName = 'models.before-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
                    $backupPath = [IO.Path]::GetFullPath((Join-Path $parent $backupName))
                    if (-not $backupPath.StartsWith($parent + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid model junction backup path.' }
                    Rename-Item -LiteralPath $link -NewName $backupName
                    $rows.Add([pscustomobject]@{ Name = 'Models backup'; Status = 'Completed'; Detail = $backupPath })
                }
                $null = New-Item -ItemType Junction -Path $link -Target ([Management.Automation.WildcardPattern]::Escape($modelRootPath))
                $created = Get-Item -LiteralPath $link -Force
                if (-not ($created.Attributes -band [IO.FileAttributes]::ReparsePoint) -or [IO.Path]::GetFullPath(@($created.Target)[0]).TrimEnd('\') -ine $modelRootPath.TrimEnd('\')) { throw 'Model junction verification failed.' }
            }
            $rows.Add([pscustomobject]@{ Name = 'Models junction'; Status = $(if ($applyNow) { 'Completed' } else { 'Planned' }); Detail = ($link + ' -> ' + $modelRootPath) })
        } elseif ($existing -and $existing.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            $rows.Add([pscustomobject]@{ Name = 'Models junction'; Status = 'Skipped'; Detail = 'Liên kết đã trỏ đúng thư mục model.' })
        }
        $files = @()
        if (Test-Path -LiteralPath $modelRootPath -PathType Container) { $files += @(Get-ChildItem -LiteralPath $modelRootPath -File -Filter '*.gguf') }
        $files += @($ImportFile | ForEach-Object { Get-Item -LiteralPath $_ -ErrorAction Stop })
        foreach ($file in $files) {
            if ($file.PSIsContainer -or $file.Extension -ine '.gguf' -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw ('Only plain GGUF files can be imported: ' + $file.FullName) }
            $destination = & $assertChild (Join-Path $modelRootPath ('imported\' + $file.BaseName + '\' + $file.Name)) $modelRootPath
            $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
            if (Test-Path -LiteralPath $destination) {
                if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -eq $hash) {
                    $rows.Add([pscustomobject]@{ Name = $file.Name; Status = 'Skipped'; Detail = 'File giống hệt đã có; giữ nguyên cả hai nguồn.' })
                    continue
                }
                $destination = & $assertChild (Join-Path (Split-Path -Parent $destination) ($file.BaseName + '-' + $hash.Substring(0, 12) + $file.Extension)) $modelRootPath
                if (Test-Path -LiteralPath $destination) { throw ('Model name conflict; existing files retained: ' + $destination) }
            }
            $isLoose = [IO.Path]::GetDirectoryName($file.FullName).TrimEnd('\') -ieq $modelRootPath.TrimEnd('\')
            if ($applyNow) {
                $null = New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force
                if ($isLoose) {
                    $source = & $assertChild $file.FullName $modelRootPath
                    [IO.File]::Move($source, $destination)
                } else {
                    [IO.File]::Copy($file.FullName, $destination, $false)
                }
                if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $hash) { throw ('Model verification failed: ' + $destination) }
            }
            $rows.Add([pscustomobject]@{
                Name   = $file.Name
                Status = $(if ($applyNow) { 'Completed' } else { 'Planned' })
                Detail = ($(if ($isLoose) { 'Sắp xếp: ' } else { 'Nhập bản sao: ' }) + $file.FullName + ' -> ' + $destination)
                SHA256 = $hash
            })
            & $save
        }
        $modelFiles = New-Object 'System.Collections.Generic.List[object]'
        $queue = New-Object 'System.Collections.Generic.Queue[string]'
        if (Test-Path -LiteralPath $modelRootPath -PathType Container) { $queue.Enqueue($modelRootPath) }
        while ($queue.Count) {
            foreach ($entry in @(Get-ChildItem -LiteralPath $queue.Dequeue() -Force)) {
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                if ($entry.PSIsContainer) { $queue.Enqueue($entry.FullName) }
                elseif ($entry.Extension -ieq '.gguf') { $modelFiles.Add([pscustomobject]@{ Path = $entry.FullName; Bytes = $entry.Length }) }
            }
        }
        ConvertTo-Json -InputObject @($modelFiles.ToArray()) -Depth 4 | Set-Content -LiteralPath (Join-Path $run 'models.json') -Encoding UTF8
        $lms = Join-Path $parent 'bin\lms.exe'
        if ($applyNow -and (Test-Path -LiteralPath $lms -PathType Leaf)) {
            & $lms ls 2>&1 | Set-Content -LiteralPath (Join-Path $run 'lms-list.txt') -Encoding UTF8
            if ($LASTEXITCODE -ne 0) { $rows.Add([pscustomobject]@{ Name = 'LMS scan'; Status = 'NeedsReview'; Detail = 'lms ls chưa hoàn tất; xem lms-list.txt.' }) }
        }
        & $save
        Write-Host ('Báo cáo model: ' + (Join-Path $run 'report.html'))
        $code = if (@($rows | Where-Object Status -eq 'NeedsReview').Count) { 2 } else { 0 }
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = $code; RunDirectory = $run }
    } catch {
        $message = $_.Exception.Message
        if ($run) {
            Write-SetupReport $run 'Đồng bộ model cần xem lại' @([pscustomobject]@{ Name = 'Models'; Status = 'Failed'; Detail = $message })
        }
        Write-Host ('ERROR: ' + $message) -ForegroundColor Red
        return [pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'Models'; Status = 'Failed'; Detail = $message }); ExitCode = 1; RunDirectory = $run }
    } finally { $ErrorActionPreference = $oldEap }
}

function Invoke-LegacyApps {
    $oldEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Stop'
        if (-not $script:LegacyMode -or -not $script:OnlineMode) { return [pscustomobject]@{ Rows = @(); ExitCode = 0; RunDirectory = '' } }
        $catalogIds = @{}
        if ($script:Catalog) {
            foreach ($app in @($script:Catalog.apps)) {
                if ($app.online -and $app.online.id) { $catalogIds[[string]$app.online.id] = $true }
            }
        }
        $skipNamePatterns = @('^ChatGPT$', '^Hermes')
        # The catalog deliberately replaces these exact original packages with a
        # maintained edition. Installing both would duplicate a runtime or
        # uninstaller; report the replacement instead of forcing the old one.
        $supersededBy = @{
            'Python.Python.3.13'              = 'Python.Python.3.14'
            'RevoUninstaller.RevoUninstaller' = 'RevoUninstaller.RevoUninstallerPro'
        }
        $run = Join-Path $script:RunLogRoot ('legacy_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff'))
        $null = New-Item -ItemType Directory -Path $run -Force
        $rows = New-Object 'System.Collections.Generic.List[object]'
        foreach ($app in $script:WingetApps) {
            if ($catalogIds.ContainsKey($app.Id)) { continue }
            if (@($skipNamePatterns | Where-Object { $app.Name -match $_ }).Count -gt 0) { continue }
            if ($supersededBy.ContainsKey($app.Id)) {
                $rows.Add([pscustomobject]@{
                    Name   = $app.Name
                    Status = 'Skipped'
                    Detail = ('Superseded by catalog app ' + $supersededBy[$app.Id] + '; install that app instead.')
                })
                continue
            }
            $ok = Install-WingetPackage @app
            $rows.Add([pscustomobject]@{ Name = $app.Name; Status = $(if ($ok) { if ($script:PlanOnly) { 'Planned' } else { 'Completed' } } else { 'Failed' }); Detail = ('winget ' + $app.Id) })
        }
        foreach ($app in $script:StoreApps) {
            if ($catalogIds.ContainsKey($app.Id)) { continue }
            if ($app.Name -match '^Hermes') { continue }
            $ok = Install-WingetPackage @app -Source 'msstore'
            $rows.Add([pscustomobject]@{ Name = $app.Name; Status = $(if ($ok) { if ($script:PlanOnly) { 'Planned' } else { 'Completed' } } else { 'Failed' }); Detail = ('msstore ' + $app.Id) })
        }
        Write-SetupReport $run 'Ứng dụng gốc Setup-PC (ngoài catalog)' @($rows.ToArray())
        $failed = @($rows | Where-Object Status -eq 'Failed').Count
        return [pscustomobject]@{ Rows = @($rows.ToArray()); ExitCode = $(if ($failed) { 2 } else { 0 }); RunDirectory = $run }
    } catch {
        $message = $_.Exception.Message
        Write-Host ('ERROR legacy apps: ' + $message) -ForegroundColor Red
        return [pscustomobject]@{ Rows = @([pscustomobject]@{ Name = 'Legacy apps'; Status = 'Failed'; Detail = $message }); ExitCode = 1; RunDirectory = '' }
    } finally { $ErrorActionPreference = $oldEap }
}

function Show-SetupReportSummary {
    if ($script:AppRows.Count -eq 0 -and $script:ReportDirs.Count -eq 0) { return }
    Write-Section 'Setup results'
    $groups = @($script:AppRows | Group-Object Status | Sort-Object Name)
    foreach ($group in $groups) {
        Write-Host ('  {0,-24} {1}' -f $group.Name, $group.Count) -ForegroundColor Gray
    }
    foreach ($dir in $script:ReportDirs) {
        $report = Join-Path $dir 'report.html'
        if (Test-Path -LiteralPath $report) { Write-Host ('  ' + $report) -ForegroundColor Gray }
    }
}

# ---------------------------------------------------------------------------
# Start logging and confirm
# ---------------------------------------------------------------------------
try {
    if (-not (Test-Path -LiteralPath $script:LogDir)) {
        New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
    }
    if (-not (Test-Path -LiteralPath $script:RunLogRoot)) {
        New-Item -ItemType Directory -Path $script:RunLogRoot -Force | Out-Null
    }
} catch {
    Write-Host "Could not create log folder: $($_.Exception.Message)" -ForegroundColor Yellow
}

try {
    Start-Transcript -Path $script:TranscriptFile -Append -ErrorAction Stop | Out-Null
} catch {
    Write-Host "Transcript could not be started: $($_.Exception.Message)" -ForegroundColor Yellow
}

Write-Section 'Setup-PC - Windows 11 configuration'
Write-Log ("Version: {0}" -f $script:Version) 'INFO'
Write-Log ("Computer: {0}" -f $env:COMPUTERNAME) 'INFO'
Write-Log ("User: {0}" -f $env:USERNAME) 'INFO'
Write-Log ("Admin: {0}  Mode: {1}  Online: {2}  PowerShell: {3}" -f $script:IsAdmin, $Mode, $script:OnlineMode, $PSVersionTable.PSVersion) 'INFO'
Write-Log ("AppMode: {0}  Profile: {1}  Keys: {2}" -f $AppMode, $Profile, $(if ($Keys.Count) { $Keys -join ',' } else { '<profile>' })) 'INFO'
Write-Log ("Log: {0}" -f $script:LogFile) 'INFO'
Write-Log ("Backup: {0}" -f $script:BackupRoot) 'INFO'
Write-Log ("Setup data: {0}" -f $script:DataRoot) 'INFO'
Write-Log ("WD root: {0}" -f $script:WdRoot) 'INFO'

if ($LocationOnly) {
    $locationExit = Invoke-LocationOnly
    try { Stop-Transcript | Out-Null } catch { }
    exit $locationExit
}
if (-not $SkipManifestCheck) { Test-PackageManifest }

$script:Winget = (Get-Command winget.exe -ErrorAction SilentlyContinue).Source
$script:HasCurl = [bool](Get-Command curl.exe -ErrorAction SilentlyContinue)
if (-not $script:Winget) {
    Write-Log 'winget was not found. Offline payload installers remain available.' 'INFO'
} else {
    Write-Log ("winget: {0}" -f $script:Winget) 'OK'
}
if (-not (Test-Path -LiteralPath $script:PayloadDir)) {
    Write-Log ("Payload folder not present: {0}" -f $script:PayloadDir) 'INFO'
}

$needsCatalog = -not $SkipApps -and -not $SystemOnly
if ($needsCatalog -and -not (Test-Path -LiteralPath $script:CatalogPath -PathType Leaf)) {
    Add-Issue 'Setup data was not found. Set -DataRoot or place complete-apps.json in the data root.'
}

# Whole-script elevation must stay on the same Windows account. If UAC was
# answered with different administrator credentials, user-profile installs and
# HKCU tweaks would land in the wrong profile.
if (-not $script:PlanOnly -and $script:ExpectedUserSid) {
    $effectiveSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    if ($effectiveSid -ne $script:ExpectedUserSid) {
        Write-Host 'The elevated process belongs to a different Windows user. No changes were made.' -ForegroundColor Red
        Write-Host 'Run the script again and approve UAC with the intended account.' -ForegroundColor Yellow
        try { Stop-Transcript | Out-Null } catch { }
        exit 2
    }
}

# Logs are open for writing, so the verified copy would fail if the package sat inside a moved folder.
if (-not $script:PlanOnly -and -not $SkipWD -and -not $SystemOnly) {
    $downloadsNow = Get-RegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' `
        -Name '{374DE290-123F-4565-9164-39C4925E467B}' -Default (Join-Path $env:USERPROFILE 'Downloads')
    foreach ($pair in @(
            @([Environment]::GetFolderPath('Desktop'), (Join-Path $script:WdRoot 'PC\Desktop')),
            @($downloadsNow, (Join-Path $script:WdRoot 'PC\Downloads')))) {
        $from = ([string]$pair[0]).TrimEnd('\')
        if (-not $from -or $from -ieq $pair[1]) { continue }
        if (($script:DataRoot.TrimEnd('\') + '\').StartsWith($from + '\', [StringComparison]::OrdinalIgnoreCase)) {
            Write-Host ('This package is inside ' + $from + ', which is about to be moved. No changes were made.') -ForegroundColor Red
            Write-Host 'Move the Setup folder somewhere else (for example D:\Wd\Setup), or run with -SkipWD.' -ForegroundColor Yellow
            try { Stop-Transcript | Out-Null } catch { }
            exit 2
        }
    }
}

if (-not $script:PlanOnly -and -not $NoPrompt -and -not $SystemOnly) {
    Write-Host ''
    if ($Keys.Count -gt 0) {
        Write-Host ('This script will back up settings and install only: ' + ($Keys -join ', ')) -ForegroundColor Yellow
    } else {
        Write-Host 'This script will:' -ForegroundColor Yellow
        Write-Host '  - back up G-Helper settings and create a restore point;' -ForegroundColor Yellow
        Write-Host '  - create the WD folders and copy/verify/redirect Desktop and Downloads;' -ForegroundColor Yellow
        Write-Host '  - apply the Setup Windows tuning preset;' -ForegroundColor Yellow
        Write-Host '  - install the selected application catalog (online-only for apps with a package; verified bundled installers only for apps without one);' -ForegroundColor Yellow
        Write-Host '  - restore the Revo license;' -ForegroundColor Yellow
        Write-Host '  - apply XML overrides (script wins over autounattend.xml);' -ForegroundColor Yellow
        Write-Host '  - set the local account from account.txt (last step).' -ForegroundColor Yellow
    }
    Write-Host 'A reboot may be required.' -ForegroundColor Yellow
    $answer = Read-Host 'Continue? [Y/n]'
    if ($answer -match '^(n|no)$') {
        Write-Log 'Cancelled by the user.' 'WARN'
        try { Stop-Transcript | Out-Null } catch { }
        exit 0
    }
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
$script:StartedAt = Get-Date

if ($SystemOnly) {
    if ($SkipSystem) {
        Add-Issue 'SystemOnly and SkipSystem cannot be combined.'
        try { Stop-Transcript | Out-Null } catch { }
        exit 1
    }
    Write-Section 'Setup Windows tuning (SystemOnly)'
    $sys = Invoke-SystemTuning -Apply:(-not $script:PlanOnly) -ExpectedUserSid $script:ExpectedUserSid
    Add-SetupResult $sys
    if ($sys.ExitCode -ne 0) {
        $script:ExitCode = 2
        Add-Issue ('Windows tuning exit code ' + $sys.ExitCode)
    } elseif (-not $script:PlanOnly -and $sys.ChangedWindows) {
        $script:ChangedSomething = $true
    }

    if (-not $SkipXmlOverrides -and $Keys.Count -eq 0) {
        Write-Section 'XML overrides (script wins over autounattend.xml)'
        $xo = Invoke-XmlOverrides -Apply:(-not $script:PlanOnly)
        Add-SetupResult $xo
        if ($xo.ExitCode -ne 0) { Add-Issue ('XML overrides exit code ' + $xo.ExitCode) }
        elseif (-not $script:PlanOnly -and @($xo.Rows | Where-Object Status -eq 'Completed').Count -gt 0) { $script:ChangedSomething = $true }
    }

    Show-SetupReportSummary
    Show-FinalSummary
    Invoke-FinalReboot
    try { Stop-Transcript | Out-Null } catch { }
    exit $script:ExitCode
}

try {
    Invoke-PortableAppsMigration
    Invoke-Backup

    if (-not $SkipXmlOverrides -and $Keys.Count -eq 0) {
        Write-Section 'XML overrides (script wins over autounattend.xml)'
        $xo = Invoke-XmlOverrides -Apply:(-not $script:PlanOnly)
        Add-SetupResult $xo
        if ($xo.ExitCode -ne 0) { Add-Issue ('XML overrides exit code ' + $xo.ExitCode) }
        elseif (-not $script:PlanOnly -and @($xo.Rows | Where-Object Status -eq 'Completed').Count -gt 0) { $script:ChangedSomething = $true }
    }

    if (-not $SkipWD) {
        $wd = Invoke-WdStructure -Root $script:WdRoot -Apply:(-not $script:PlanOnly)
        Add-SetupResult $wd
        if ($wd.ExitCode -ne 0) {
            Add-Issue ('WD structure exit code ' + $wd.ExitCode)
        } elseif (-not $script:PlanOnly -and @($wd.Rows | Where-Object Status -eq 'Completed').Count -gt 0) {
            $script:ChangedSomething = $true
        }

        $folders = Invoke-MoveFolders -DestDesktop (Join-Path $script:WdRoot 'PC\Desktop') -DestDownloads (Join-Path $script:WdRoot 'PC\Downloads') -Apply:(-not $script:PlanOnly) -ExpectedUserSid $script:ExpectedUserSid -DeleteOriginalsAfterVerify (Get-SettingValue 'moveFolders.deleteOriginalsAfterVerify' $true)
        Add-SetupResult $folders
        if ($folders.ExitCode -ne 0) {
            Add-Issue ('Folder move exit code ' + $folders.ExitCode)
        } elseif (-not $script:PlanOnly -and @($folders.Rows | Where-Object Status -eq 'Completed').Count -gt 0) {
            $script:ChangedSomething = $true
        }
    } else {
        Write-Section 'WD folders and Desktop/Downloads'
        Write-Log 'Skipped (-SkipWD).' 'SKIP'
    }

    # Valorant junction (must run after WD structure, before app install)
    if (-not $SkipWD -and -not $SkipGames) {
        $riot = Initialize-RiotJunction -Apply:(-not $script:PlanOnly)
        Add-SetupResult $riot
        if ($riot.ExitCode -ne 0) { Add-Issue ('Valorant junction exit code ' + $riot.ExitCode) }
        elseif (-not $script:PlanOnly -and @($riot.Rows | Where-Object Status -eq 'Completed').Count -gt 0) { $script:ChangedSomething = $true }
    }

    if (-not $SkipSystem) {
        $sys = Invoke-SystemTuning -Apply:(-not $script:PlanOnly) -ExpectedUserSid $script:ExpectedUserSid
        Add-SetupResult $sys
        if ($sys.ExitCode -ne 0) {
            Add-Issue ('Windows tuning exit code ' + $sys.ExitCode)
        } elseif (-not $script:PlanOnly -and $sys.ChangedWindows) {
            $script:ChangedSomething = $true
        }
    } else {
        Write-Section 'Setup Windows tuning'
        Write-Log 'Skipped (-SkipSystem).' 'SKIP'
    }

    $appsFailed = $false
    if (-not $SkipApps) {
        $effectiveAppMode = if ($script:PlanOnly) { 'Plan' } else { $AppMode }
        $apps = Invoke-CatalogApps -Mode $effectiveAppMode -Profile $Profile -Keys $Keys -Offline:$script:OfflineMode -AllowPartialOffline:$AllowPartialOffline
        Add-SetupResult $apps
        if (@($apps.Rows | Where-Object Status -eq 'RebootRequired').Count -gt 0) {
            $script:ChangedSomething = $true
            Add-Manual 'Some apps need a reboot. Verify them after restarting.'
        }
        if ($apps.ExitCode -eq 3010) {
            Write-Log 'Applications finished; a reboot is pending.' 'WARN'
        } elseif ($apps.ExitCode -ne 0) {
            $appsFailed = $true
            Add-Issue ('Setup apps exit code ' + $apps.ExitCode)
        } elseif (-not $script:PlanOnly -and @($apps.Rows | Where-Object { $_.Status -in @('Installed', 'Updated') }).Count -gt 0) {
            $script:ChangedSomething = $true
        }

        $updates = $null
        if ($UpgradeApps -and $AppMode -eq 'Install' -and $script:OnlineMode -and -not $script:PlanOnly) {
            Write-Section 'Catalog update pass'
            $updates = Invoke-CatalogApps -Mode 'Update' -Profile $Profile -Keys $Keys -Offline:$false
            Add-SetupResult $updates
            if ($updates.ExitCode -ne 0) {
                $appsFailed = $true
                Add-Issue ('Setup update pass exit code ' + $updates.ExitCode)
            } elseif (@($updates.Rows | Where-Object Status -eq 'Updated').Count -gt 0) {
                $script:ChangedSomething = $true
            }
        }

        if (-not $script:PlanOnly) {
            $appResults = @($apps)
            if ($updates) { $appResults += $updates }
            foreach ($appResult in $appResults) {
                if (-not $appResult.Rows) { continue }
                $gRow = @($appResult.Rows | Where-Object Key -eq 'seerge.g-helper' | Select-Object -First 1)
                if ($gRow.Count -gt 0 -and $gRow[0].Status -in @('Installed', 'Updated')) {
                    $script:GHelperUpdated = $true
                    Restore-GHelperConfig
                }
            }
        }

        Write-Section 'HEVC playback'
        Install-HEVC

        Show-DeveloperAudit

        if ($Keys.Count -eq 0 -and $Profile -in @('Current', 'All')) {
            Install-EVKey
        }
    } else {
        Write-Section 'Applications'
        Write-Log 'Skipped (-SkipApps).' 'SKIP'
    }

    if (-not $SkipRevo) {
        Write-Section 'Revo license'
        $revo = Invoke-RevoLicense -Apply:(-not $script:PlanOnly)
        Add-SetupResult $revo
        if ($revo.ExitCode -ne 0) {
            Add-Issue ('Revo license exit code ' + $revo.ExitCode)
        } elseif (-not $script:PlanOnly -and @($revo.Rows | Where-Object Status -eq 'Completed').Count -gt 0) {
            $script:ChangedSomething = $true
        }
    } else {
        Write-Section 'Revo license'
        Write-Log 'Skipped (-SkipRevo).' 'SKIP'
    }

    if (-not $SkipTweaks) {
        Invoke-PowerTweaks
        Write-Log 'Known-folder move is handled by the verified Setup step.' 'INFO'
        Invoke-PerformanceTweaks
        Set-ClassicContextMenu
        Invoke-VirtualizationTweaks
    } else {
        Write-Section 'Windows tweaks'
        Write-Log 'Skipped (-SkipTweaks).' 'SKIP'
    }

    if (-not $SkipDefaults) {
        Invoke-DefaultAssociationTweaks
    } else {
        Write-Section 'Default applications'
        Write-Log 'Skipped (-SkipDefaults).' 'SKIP'
    }

    if (-not $SkipGames) {
        Invoke-GameDetection
    } else {
        Write-Section 'Games'
        Write-Log 'Skipped (-SkipGames).' 'SKIP'
    }

    if (-not $SkipAccount -and (Get-SettingValue 'account.enabled' $true)) {
        Write-Section 'Local account (account.txt)'
        $acct = Invoke-LocalAccountSetup -Path (Join-Path $script:DataRoot 'account.txt') -Apply:(-not $script:PlanOnly)
        Add-SetupResult $acct
        if ($acct.ExitCode -ne 0) { Add-Issue ('Account step exit code ' + $acct.ExitCode) }
        elseif (-not $script:PlanOnly -and @($acct.Rows | Where-Object Status -eq 'Completed').Count -gt 0) { $script:ChangedSomething = $true }
    }

    Show-SetupReportSummary
    Show-FinalSummary
    Invoke-FinalReboot
} catch {
    Add-Issue ("Unexpected error: {0}" -f $_.Exception.Message)
    Write-Log ("Stack: {0}" -f $_.ScriptStackTrace) 'FAIL'
    try { Show-FinalSummary } catch { }
} finally {
    try { Stop-Transcript | Out-Null } catch { }
}

if ($script:Issues.Count -gt 0) { $script:ExitCode = 2 }
exit $script:ExitCode
