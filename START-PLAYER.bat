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
echo  3  Check MaxiTerminal TCP and UDP relay
echo  4  Test Wi-Fi versus with other players
echo  5  Check ping to another player
echo  6  Game settings in English
echo  7  Export private 3D garage pack for the server
echo  8  Install Android NFC reader over USB (optional)
echo  9  Check phone USB connection (game closed)
echo  A  Reset LAN test menu Up and Down to arrow keys
echo  Q  Quit
choice /c 123456789AQ /n /m "Select: "
if errorlevel 11 exit /b
if errorlevel 10 goto arrows
if errorlevel 9 goto usb
if errorlevel 8 goto tap
if errorlevel 7 goto exportgarage
if errorlevel 6 goto settings
if errorlevel 5 goto pingtest
if errorlevel 4 goto peers
if errorlevel 3 goto relay
if errorlevel 2 goto play
call Configure-Client.bat
goto menu
:usb
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\USB.ps1"
pause
goto menu
:arrows
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "scripts\Arrows.ps1"
pause
goto menu
:tap
set "adb=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"
if not exist "%adb%" set "adb=adb.exe"
echo Connect one unlocked phone and approve USB debugging.
"%adb%" -d install -r "BayshoreTap\BayshoreTap.apk"
if errorlevel 1 echo Check Android Platform Tools or install BayshoreTap.apk directly on the phone.
pause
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
:exportgarage
echo Export for your own server only. Do not share game assets publicly.
set "exportScript=scripts\garage3d.py"
if not exist "%exportScript%" set "exportScript=..\database-editor\garage3d.py"
py.exe -3 -c "import sys,tkinter; assert sys.version_info >= (3,10)" >nul 2>&1
if not errorlevel 1 (
  py.exe -3 "%exportScript%"
  goto menu
)
python.exe -c "import sys,tkinter; assert sys.version_info >= (3,10)" >nul 2>&1
if errorlevel 1 (
  echo Optional export needs Python 3.10 or newer with Tkinter.
  pause
  goto menu
)
python.exe "%exportScript%"
goto menu
