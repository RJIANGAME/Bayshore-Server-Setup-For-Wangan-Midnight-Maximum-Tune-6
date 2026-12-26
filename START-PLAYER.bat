@echo off
setlocal
cd /d "%~dp0client-setup"
:menu
echo.
echo  WMMT6  /  PLAYER PC
echo  -------------------
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\Player.ps1" -Mode Info
echo.
echo  1  Set up or change this cabinet
echo  2  Play WMMT6
echo  3  Check server relay reception
echo  4  Test Wi-Fi versus with other players
echo  5  Check ping to another player
echo  6  Game settings in English
echo  Q  Quit
choice /c 123456Q /n /m "Select: "
if errorlevel 7 exit /b
if errorlevel 6 goto settings
if errorlevel 5 goto pingtest
if errorlevel 4 goto peers
if errorlevel 3 goto relay
if errorlevel 2 goto play
call Configure-Client.bat
goto menu
:play
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\Player.ps1" -Mode Play
goto menu
:relay
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\Player.ps1" -Mode Relay
goto menu
:peers
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\Player.ps1" -Mode Peers
goto menu
:pingtest
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\Test-Multiplayer-Network.ps1"
pause
goto menu
:settings
powershell.exe -Sta -NoProfile -ExecutionPolicy Bypass -File "scripts\GameSettings.ps1"
goto menu
