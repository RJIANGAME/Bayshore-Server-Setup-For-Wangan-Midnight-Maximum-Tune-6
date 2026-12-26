@echo off
setlocal
cd /d "%~dp0"
set "autoServer=%~dp0server-setup\Auto-Server.ps1"
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "try { $p = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent()); if ($p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { & $env:autoServer } else { $process = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' + [char]34 + $env:autoServer + [char]34); exit $process.ExitCode } } catch { Write-Error $_; exit 1 }"
if errorlevel 1 (
  echo Startup failed. See server-start.log or use SERVER-MENU.bat for manual options.
  timeout /t 20 /nobreak >nul
  exit /b 1
)
timeout /t 8 /nobreak >nul
