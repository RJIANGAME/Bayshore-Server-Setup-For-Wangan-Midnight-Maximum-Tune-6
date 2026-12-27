@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Test-OpenParrot.ps1" %*
set "result=%errorlevel%"
pause
exit /b %result%
