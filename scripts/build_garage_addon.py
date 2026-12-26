"""Build the optional editor add-on strictly from a public file list."""
from pathlib import Path
from build_setup_packages import write_zip

root = Path(__file__).resolve().parents[1]
editor = root / "database-editor"
output = root / "releases" / "Bayshore-Garage-Preview-v1.8.1.zip"
entries = {"README.md":(editor / "GARAGE.md").read_bytes(),
           "PLAYER/garage3d.py":(editor / "garage3d.py").read_bytes()}
for name in ("BayshoreDatabaseEditor.pyw","garage.png","garage3d.html","garage3d.py","README.md","GARAGE.md"):
    entries["SERVER/database-editor/"+name] = (editor/name).read_bytes()
entries["SERVER/Bayshore-Database-Editor.bat"] = (root/"Bayshore-Database-Editor.bat").read_bytes()
entries["PLAYER/Export-Garage.bat"] = b"""@echo off
setlocal
cd /d "%~dp0"
echo Use your own WMMT6 files. Keep your exported pack private.
py.exe -3 -c "import sys,tkinter; assert sys.version_info >= (3,10)" >nul 2>&1
if not errorlevel 1 (
  py.exe -3 garage3d.py
  pause
  exit /b
)
python.exe -c "import sys,tkinter; assert sys.version_info >= (3,10)" >nul 2>&1
if errorlevel 1 (
  echo Install Python 3.10 or newer with Tkinter for this optional export.
  pause
  exit /b 1
)
python.exe garage3d.py
pause
""".replace(b"\n",b"\r\n")
digest = write_zip(output,entries)
output.with_suffix(".zip.sha256").write_text(f"{digest}  {output.name}\n",encoding="ascii")
print(output.name, digest)
