@echo off
setlocal
title Bat dinh vi Windows (Enable Windows Location)
set "PS1=%~dp0..\Setup-PC.ps1"

if not exist "%PS1%" (
  echo [ERROR] Missing "%PS1%".
  pause
  exit /b 2
)

%SystemRoot%\System32\fltmc.exe >nul 2>&1
if errorlevel 1 (
  echo Requesting Administrator approval...
  powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

rem The only implementation of this step lives in Setup-PC.ps1 (-LocationOnly):
rem it backs up the registry values it changes, verifies them and starts lfsvc.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -LocationOnly
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" echo NOTE: location step finished with exit code %RC%. See the messages above.

echo Opening Windows Location settings for verification...
start "" "ms-settings:privacy-location"
echo Press any key to close this window.
pause >nul
exit /b %RC%
