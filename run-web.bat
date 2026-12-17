@echo off
setlocal enabledelayedexpansion
title Ispilo Lite - Web Runner

echo ========================================================
echo   Starting Ispilo Lite Web (Chrome)
echo ========================================================

:: 1. Terminate orphaned dart/flutter tools processes
echo [1/4] Cleaning previous debug and tools processes...
powershell -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"name = 'dart.exe'\" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like '*flutter*' -or $_.CommandLine -like '*frontend_server*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"

:: 2. Set working directory to this script's directory
cd /d "%~dp0"

:: 3. Setup robust build junction outside OneDrive to prevent file locks
echo [2/4] Protecting build folder against OneDrive file locks...
set "LOCAL_BUILD_DIR=%LOCALAPPDATA%\ispilolite_build"
if not exist "%LOCAL_BUILD_DIR%" mkdir "%LOCAL_BUILD_DIR%"

:: If 'build' is a normal folder (locked by OneDrive), un-attribute and remove it
if exist "build" (
    powershell -NoProfile -Command "$item = Get-Item 'build' -Force -ErrorAction SilentlyContinue; if ($item -and -not $item.LinkType) { cmd /c 'attrib -r -s -h build /s /d >nul 2>&1 & rmdir /s /q build >nul 2>&1' }"
)

:: Ensure build is a directory junction to LocalAppData
if not exist "build" (
    mklink /J "build" "%LOCAL_BUILD_DIR%" >nul 2>&1
)

:: Clear stale assets cache if present
powershell -NoProfile -Command "if (Test-Path '%LOCAL_BUILD_DIR%\flutter_assets') { Remove-Item -Recurse -Force '%LOCAL_BUILD_DIR%\flutter_assets' -ErrorAction SilentlyContinue }"

:: 4. Get packages if needed
echo [3/4] Checking Flutter dependencies...
call flutter pub get
if errorlevel 1 (
    echo [ERROR] flutter pub get failed. Please check pubspec.yaml.
    pause
    exit /b 1
)

:: 5. Launch Chrome with CORS disabled for localhost API connectivity
echo [4/4] Launching on Chrome (web-security disabled for API calls)...
echo.
echo Application will open in Chrome at http://localhost:5173
echo.
call flutter run -d chrome --web-port=5173 --web-browser-flag "--disable-web-security" --web-browser-flag "--disable-site-isolation-trials"
if errorlevel 1 (
    echo.
    echo [INFO] Chrome session ended.
)
