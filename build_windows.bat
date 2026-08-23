@echo off
REM =====================================================================
REM  NetHunter ADB Manager - Windows build script
REM
REM  Builds a standalone Windows executable using PyInstaller. Run this
REM  from a Windows machine (or Windows VM) with Python 3.12+ installed.
REM  It does NOT require Python on the target machine that will run the
REM  resulting .exe.
REM
REM  IMPORTANT: This script does NOT bundle adb.exe. Android SDK
REM  Platform-Tools is distributed by Google under its own license terms
REM  (see LICENSE and README.md). Users must download Platform-Tools
REM  separately, or point the app at an existing installation, via
REM  Settings -> ADB executable.
REM
REM  Usage:
REM    build_windows.bat          Normal windowed build (no console)
REM    build_windows.bat debug    Also builds a console-attached debug
REM                                build (dist\NetHunterADBManagerDebug.exe)
REM                                that prints startup errors directly to
REM                                its console window - useful if the
REM                                normal build ever exits immediately
REM                                with no visible error.
REM
REM  IMPORTANT: Do NOT run this via "Run as administrator". It doesn't
REM  need admin rights, and building the virtual environment while
REM  elevated can leave files with permissions that cause confusing
REM  failures later. Just double-click it, or run it from a normal
REM  (non-admin) cmd.exe / PowerShell window.
REM
REM  NOTE: every step below is followed by "pause" so this window will
REM  NEVER auto-close, even on success - including when launched by
REM  double-clicking in Explorer (which normally closes the console the
REM  instant the script exits, hiding any error). Press any key at each
REM  pause to continue, or read the error and close the window yourself.
REM =====================================================================

setlocal enabledelayedexpansion

REM Pin the working directory to wherever THIS script actually lives.
REM Without this, launching via "Run as administrator" resets the working
REM directory to C:\Windows\System32 (a well-known UAC/ShellExecute quirk)
REM - which is exactly what caused ".venv" and "requirements.txt" to be
REM looked for (and even created!) inside System32 instead of the project
REM folder. %~dp0 always expands to this .bat file's own folder, so this
REM makes the script's location correct regardless of how or where it was
REM launched from.
cd /d "%~dp0"

echo.
echo === NetHunter ADB Manager - Windows Build ===
echo Working directory: %CD%
echo.

net session >nul 2>nul
if not errorlevel 1 (
    echo [WARNING] This looks like it's running elevated ^(as Administrator^).
    echo This is not required for a normal build. It's fine now that this
    echo script pins its own folder, but if you still hit unexplained
    echo errors, try closing this window and re-running WITHOUT "Run as
    echo administrator" instead.
    echo.
)

where python >nul 2>nul
if errorlevel 1 (
    echo [ERROR] Python was not found on PATH.
    echo Install Python 3.12+ from https://www.python.org/downloads/
    echo IMPORTANT: on the installer's first screen, check "Add python.exe to PATH".
    echo.
    pause
    exit /b 1
)

echo Using Python:
where python
python --version
echo.

echo [1/5] Creating virtual environment ^(.venv^)...
if not exist ".venv" (
    python -m venv .venv
    if errorlevel 1 (
        echo [ERROR] Failed to create the virtual environment. See the output above.
        echo.
        pause
        exit /b 1
    )
) else (
    echo .venv already exists, reusing it.
)

call .venv\Scripts\activate.bat
if errorlevel 1 (
    echo [ERROR] Failed to activate the virtual environment ^(.venv\Scripts\activate.bat^).
    echo This can happen if .venv was created by a different Python version or
    echo got corrupted partway through. Try deleting the ".venv" folder next
    echo to this script and running build_windows.bat again.
    echo.
    pause
    exit /b 1
)
echo Virtual environment active: %VIRTUAL_ENV%
echo.

echo [2/5] Upgrading pip...
python -m pip install --upgrade pip
if errorlevel 1 (
    echo [ERROR] Failed to upgrade pip. See the output above for the real error
    echo ^(common causes: no internet access, a corporate proxy blocking pypi.org,
    echo or antivirus interference^). This is usually NOT fatal - you can try
    echo re-running the script; pip may already be new enough.
    echo.
    pause
)
echo.

echo [3/5] Installing dependencies from requirements.txt...
echo ^(this downloads PySide6, which is a large ^(~600 MB^) package - it can
echo take several minutes depending on your connection^)
echo.
pip install -r requirements.txt
if errorlevel 1 (
    echo.
    echo [ERROR] Failed to install dependencies. See the pip output above for
    echo the specific package/error - that's the actual thing to fix or send
    echo back for help with.
    echo.
    pause
    exit /b 1
)
echo.
echo Dependencies installed successfully.
echo.

echo [4/5] Cleaning previous build artifacts...
if exist "build" rmdir /s /q build
if exist "dist" rmdir /s /q dist
if exist "NetHunterADBManager.spec" del /q NetHunterADBManager.spec
if exist "NetHunterADBManagerDebug.spec" del /q NetHunterADBManagerDebug.spec
echo.

echo [5/5] Building executable with PyInstaller...
set ICON_ARG=
if exist "assets\icon.ico" set ICON_ARG=--icon assets\icon.ico

pyinstaller --noconfirm --windowed --onefile ^
    --name NetHunterADBManager ^
    --paths . ^
    %ICON_ARG% ^
    --add-data "assets;assets" ^
    run.py

if errorlevel 1 (
    echo.
    echo [ERROR] PyInstaller build failed. See the output above for the real
    echo error - that's what actually needs fixing.
    echo.
    pause
    exit /b 1
)

if /i "%1"=="debug" (
    echo.
    echo [debug] Also building a console-attached debug build...
    pyinstaller --noconfirm --console --onefile ^
        --name NetHunterADBManagerDebug ^
        --paths . ^
        %ICON_ARG% ^
        --add-data "assets;assets" ^
        run.py
    if errorlevel 1 (
        echo [ERROR] Debug build failed too. See the output above.
        echo.
        pause
        exit /b 1
    )
)

echo.
echo === Build complete ===
echo Executable: dist\NetHunterADBManager.exe
if /i "%1"=="debug" echo Debug build ^(shows a console with errors^): dist\NetHunterADBManagerDebug.exe
echo.
echo NOTE: adb.exe is NOT bundled. On first run, use Settings to point
echo the app at your Android SDK Platform-Tools adb.exe, or download it
echo from https://developer.android.com/tools/releases/platform-tools
echo.
echo If the app ever closes immediately with no visible error, check:
echo   1. crash.log next to the .exe ^(written by our own error handler^)
echo   2. %%LOCALAPPDATA%%\NetHunterADBManager\logs\app.log
echo   3. Re-run this script as: build_windows.bat debug
echo      then launch dist\NetHunterADBManagerDebug.exe from a cmd.exe
echo      window ^(not by double-clicking^) to see the error printed live.
echo.
echo This window will stay open - press any key to close it.
pause >nul

endlocal
