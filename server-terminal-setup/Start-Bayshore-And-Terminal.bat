@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Invoke-ServerControl.ps1" -Action Restart
if errorlevel 1 (
  echo.
  echo PostgreSQL, Bayshore, or the WMMT6 terminal failed to start. Review the error above.
  pause
  exit /b 1
)
echo.
echo Startup checks completed.
pause
