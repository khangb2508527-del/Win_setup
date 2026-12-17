@echo off
setlocal EnableExtensions
title Setup-PC
set "ROOT=%~dp0"
set "PS1=%ROOT%Setup-PC.ps1"

if not exist "%PS1%" (
    echo [ERROR] Missing "%PS1%".
    pause
    exit /b 2
)

rem ---------------------------------------------------------------------------
rem  Setup-PC.cmd - double-click launcher for Setup-PC.ps1
rem
rem  - Requests Administrator rights through UAC before doing anything.
rem  - Runs the script with ExecutionPolicy Bypass and no profile.
rem  - Passes extra arguments through, for example:
rem        Setup-PC.cmd -Mode Plan
rem        Setup-PC.cmd -Mode Apply -Profile Current -NoPrompt
rem  - Keeps the window open so the summary can be read.
rem  - Set NOPAUSE=1 before calling it to skip the final pause.
rem ---------------------------------------------------------------------------

fltmc >nul 2>&1
if errorlevel 1 (
    echo Administrator rights are required.
    echo Requesting elevation through UAC...
    if "%~1"=="" (
        powershell -NoProfile -ExecutionPolicy Bypass -Command "try { Start-Process -FilePath '%~f0' -Verb RunAs -ErrorAction Stop } catch { Write-Host 'Elevation was cancelled.'; exit 1 }"
    ) else (
        powershell -NoProfile -ExecutionPolicy Bypass -Command "try { Start-Process -FilePath '%~f0' -ArgumentList '%*' -Verb RunAs -ErrorAction Stop } catch { Write-Host 'Elevation was cancelled.'; exit 1 }"
    )
    if errorlevel 1 (
        echo.
        echo Elevation was cancelled or failed.
        pause
        exit /b 2
    )
    exit /b 0
)

echo Running "%PS1%" %*
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
set "RC=%ERRORLEVEL%"
echo.
echo Setup-PC finished with exit code %RC%.
if not defined NOPAUSE pause
exit /b %RC%
