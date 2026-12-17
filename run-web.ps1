Write-Host "========================================================" -ForegroundColor Cyan
Write-Host "  Starting Ispilo Lite Web (Chrome) via PowerShell      " -ForegroundColor Cyan
Write-Host "========================================================" -ForegroundColor Cyan

# 1. Clean orphaned processes
Write-Host "[1/4] Cleaning previous debug and tools processes..." -ForegroundColor Gray
Get-CimInstance Win32_Process -Filter "name = 'dart.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like "*flutter*" -or $_.CommandLine -like "*frontend_server*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Set-Location $PSScriptRoot

# 2. Setup build junction outside OneDrive
Write-Host "[2/4] Protecting build folder against OneDrive file locks..." -ForegroundColor Gray
$localBuild = "$env:LOCALAPPDATA\ispilolite_build"
if (-not (Test-Path $localBuild)) {
    New-Item -ItemType Directory -Path $localBuild -Force | Out-Null
}

if (Test-Path "build") {
    $item = Get-Item "build" -Force -ErrorAction SilentlyContinue
    if ($item -and -not $item.LinkType) {
        cmd /c "attrib -r -s -h build /s /d >nul 2>&1 & rmdir /s /q build >nul 2>&1"
    }
}

if (-not (Test-Path "build")) {
    cmd /c "mklink /J build `"$localBuild`" >nul 2>&1"
}

if (Test-Path "$localBuild\flutter_assets") {
    Remove-Item -Recurse -Force "$localBuild\flutter_assets" -ErrorAction SilentlyContinue
}

# 3. Dependencies
Write-Host "[3/4] Checking Flutter dependencies..." -ForegroundColor Gray
flutter pub get
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] flutter pub get failed." -ForegroundColor Red
    exit 1
}

# 4. Run Chrome
Write-Host "[4/4] Launching on Chrome (port 5173, web-security disabled for APIs)..." -ForegroundColor Green
Write-Host "Application will open in Chrome at http://localhost:5173" -ForegroundColor Yellow
flutter run -d chrome --web-port=5173 --web-browser-flag "--disable-web-security" --web-browser-flag "--disable-site-isolation-trials"
