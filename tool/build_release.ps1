# =============================================================================
#  Complete Release Build: Format -> Analyze -> Test -> Build Release -> Installer
# =============================================================================
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  $flutterCandidate = "C:\Users\abdal\Downloads\flutter_windows_3.47.7-stable\flutter\bin"
  if (Test-Path $flutterCandidate) {
    $env:PATH = "$flutterCandidate;$flutterCandidate\cache\dart-sdk\bin;$env:PATH"
  }
}

function Step($title) {
  Write-Host ""
  Write-Host "=== $title ===" -ForegroundColor Cyan
}

Step "1/4 Code Formatting"
dart format --output=none --set-exit-if-changed lib test tool
if ($LASTEXITCODE -ne 0) { throw "Code formatting check failed. Run: dart format lib test tool" }

Step "2/4 Static Analysis"
flutter analyze
if ($LASTEXITCODE -ne 0) { throw "flutter analyze failed" }

Step "3/4 Tests"
flutter test
if ($LASTEXITCODE -ne 0) { throw "flutter test failed" }

Step "4/4 Build Windows (Release)"
flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw "flutter build windows failed" }

$release = Join-Path $root "build\windows\x64\runner\Release"
Write-Host "Release built successfully at: $release" -ForegroundColor Green
Get-ChildItem $release | Select-Object Name, Length | Format-Table -AutoSize

$isccPath = $null
$isccCmd = Get-Command iscc.exe -ErrorAction SilentlyContinue
if ($isccCmd) {
  $isccPath = $isccCmd.Source
} else {
  $candidate = Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"
  if (Test-Path $candidate) { $isccPath = $candidate }
}

if ($isccPath) {
  Step "5/5 Packaging Installer with Inno Setup"
  & $isccPath (Join-Path $root "installer\pharmacy_pos.iss")
  if ($LASTEXITCODE -ne 0) { throw "Inno Setup compiler failed" }
  Write-Host "Installer created successfully in: installer\output" -ForegroundColor Green

  # Generate online auto-update manifest (version.json)
  dart run (Join-Path $root "tool\generate_manifest.dart")

  Get-ChildItem (Join-Path $root "installer\output") | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
} else {
  Write-Host "Inno Setup not found. Skipped installer creation." -ForegroundColor Yellow
}
