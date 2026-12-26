@echo off
setlocal
cd /d "%~dp0"
:menu
cd /d "%~dp0"
echo.
echo  BAYSHORE  /  SERVER PC
echo  ----------------------
echo  1  Manual setup
echo  2  Start or restart all services
echo  3  Stop all services
echo  4  Configure MaxiTerminal and player IPs
echo  5  Check relay status
echo  6  Back up player data
echo  7  Player database and garage preview
echo  Q  Quit menu (services keep running)
choice /c 1234567Q /n /m "Select: "
if errorlevel 8 exit /b
if errorlevel 7 goto database
if errorlevel 6 goto backup
if errorlevel 5 goto status
if errorlevel 4 goto terminal
if errorlevel 3 goto stop
if errorlevel 2 goto startstack
call Configure-Server.bat
goto menu
:startstack
choice /m "This restarts services. Are the games closed"
if errorlevel 2 goto menu
call server-terminal-setup\Start-Bayshore-And-Terminal.bat
goto menu
:stop
choice /m "Stop services for all players"
if errorlevel 2 goto menu
call server-terminal-setup\Stop-Bayshore-And-Terminal.bat
goto menu
:terminal
echo Stop services first. After changes, use option 2.
call server-terminal-setup\Configure-Server-Terminal.bat
goto menu
:status
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "server-terminal-setup\scripts\Invoke-ServerControl.ps1" -Action Status
pause
goto menu
:backup
call Backup-Player-Data.bat
goto menu
:database
call Bayshore-Database-Editor.bat
goto menu
