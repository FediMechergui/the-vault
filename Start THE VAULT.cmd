@echo off
setlocal
cd /d "%~dp0"
if exist "runtime\python.exe" goto portable
if not exist ".venv\Scripts\python.exe" (
    powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\setup.ps1"
    if errorlevel 1 goto finished
)
".venv\Scripts\python.exe" "scripts\start.py" --local --backend auto
goto finished
:portable
set "PYTHONHOME="
set "PYTHONPATH="
set "PYTHONNOUSERSITE=1"
"runtime\python.exe" -c "import ctypes; ctypes.WinDLL('msvcp140.dll')" >nul 2>&1
if errorlevel 1 (
    echo The face models need the Microsoft Visual C++ x64 runtime.
    echo Follow the bundled Microsoft installer's prompts to continue.
    start "" /wait "%~dp0prerequisites\VC_redist.x64.exe"
    "runtime\python.exe" -c "import ctypes; ctypes.WinDLL('msvcp140.dll')" >nul 2>&1
    if errorlevel 1 (
        echo Install prerequisites\VC_redist.x64.exe, then start THE VAULT again.
        goto finished
    )
)
"runtime\python.exe" "scripts\start.py" --local --backend python-reference
:finished
set "vaultExitCode=%errorlevel%"
pause
exit /b %vaultExitCode%
