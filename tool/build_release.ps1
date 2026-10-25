# =============================================================================
#  سكربت إصدار كامل: تنسيق ← تحليل ← اختبارات ← بناء ← مُثبّت (إن وُجد Inno)
#  الاستخدام:  powershell -ExecutionPolicy Bypass -File tool\build_release.ps1
# =============================================================================
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Step($title) {
  Write-Host ""
  Write-Host "=== $title ===" -ForegroundColor Cyan
}

Step '1/4 تنسيق الكود'
dart format --output=none --set-exit-if-changed lib test
if ($LASTEXITCODE -ne 0) { throw 'الكود غير منسّق — شغّل: dart format lib test' }

Step '2/4 التحليل الساكن'
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze فشل' }

Step '3/4 الاختبارات'
flutter test
if ($LASTEXITCODE -ne 0) { throw 'الاختبارات فشلت' }

Step '4/4 بناء Windows (Release)'
flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw 'البناء فشل' }

$release = Join-Path $root 'build\windows\x64\runner\Release'
Write-Host "الحزمة جاهزة: $release" -ForegroundColor Green
Get-ChildItem $release | Select-Object Name, Length | Format-Table -AutoSize

$isccPath = $null
$isccCmd = Get-Command iscc.exe -ErrorAction SilentlyContinue
if ($isccCmd) {
  $isccPath = $isccCmd.Source
} else {
  # Inno Setup يُثبَّت افتراضيًا لمستخدم واحد خارج PATH
  $candidate = Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'
  if (Test-Path $candidate) { $isccPath = $candidate }
}

if ($isccPath) {
  Step 'إضافي: إنشاء المُثبّت (Inno Setup)'
  & $isccPath (Join-Path $root 'installer\pharmacy_pos.iss')
  if ($LASTEXITCODE -ne 0) { throw 'إنشاء المُثبّت فشل' }
  Write-Host 'المُثبّت في: installer\output' -ForegroundColor Green
} else {
  Write-Host ''
  Write-Host 'Inno Setup غير مثبّت — تخطّي إنشاء المُثبّت.' -ForegroundColor Yellow
  Write-Host 'حمّله من https://jrsoftware.org/isdl.php ثم شغّل: iscc installer\pharmacy_pos.iss'
}
