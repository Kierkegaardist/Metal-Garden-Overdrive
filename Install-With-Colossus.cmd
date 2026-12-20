@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Setup.ps1" -Action Install -WithColossus
set "result=%errorlevel%"
pause
exit /b %result%
