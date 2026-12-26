@echo off
setlocal
set "setupFile=%~f0"
cd /d "%~dp0"
fltmc >nul 2>&1
if not "%errorlevel%"=="0" (
  powershell.exe -NoProfile -Command "Start-Process -FilePath $env:setupFile -Verb RunAs -Wait"
  exit /b
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Configure-Server-Terminal.ps1" -ConfigureLan
if errorlevel 1 (
  echo.
  echo Server terminal setup failed. Review the error above.
  pause
  exit /b 1
)
echo.
echo Server terminal setup completed.
pause
