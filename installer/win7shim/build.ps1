# Builds the Windows 7 compatibility shims (app-local DLLs) for صيدليتي.
# Output: installer\win7shim\out\*.dll
param(
  [string]$OutDir = (Join-Path $PSScriptRoot "out")
)

$ErrorActionPreference = "Stop"

$vcvars = @(
  "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Auxiliary\Build\vcvars64.bat",
  "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat",
  "C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat",
  "C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $vcvars) { throw "vcvars64.bat not found (Visual Studio C++ tools required)." }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$genKrnl = Join-Path $PSScriptRoot "gen_krnl_def.py"
if (Test-Path $genKrnl) {
  python $genKrnl
}

$targets = @("KEXPATH", "KEXSYNC", "KEXWS2", "KEXNT", "KEXPSYS", "KEXKRNL")
$src = Join-Path $PSScriptRoot "src\shim.c"
$obj = Join-Path $OutDir "shim.obj"
$pdb = Join-Path $OutDir "shim.pdb"

$commands = @()
foreach ($t in $targets) {
  $def = Join-Path $PSScriptRoot "def\$t.def"
  $dll = Join-Path $OutDir "$t.dll"
  $commands += "cl /nologo /LD /MT /O2 /W3 /DUNICODE /D_UNICODE `"$src`" /Fo:`"$obj`" /Fd:`"$pdb`" /Fe:`"$dll`" /link /DEF:`"$def`" /MACHINE:X64 /SUBSYSTEM:WINDOWS,6.01 /NOLOGO ws2_32.lib propsys.lib ole32.lib"
}

$batch = Join-Path $OutDir "_build.cmd"
$lines = @("call `"$vcvars`" >nul", "cd /d `"$PSScriptRoot`"") + $commands + @("exit /b %ERRORLEVEL%")
Set-Content -Path $batch -Value $lines -Encoding ASCII

& cmd.exe /c "`"$batch`""
if ($LASTEXITCODE -ne 0) { throw "shim build failed (exit $LASTEXITCODE)" }
Remove-Item $batch -Force -ErrorAction SilentlyContinue

Get-ChildItem $OutDir -Filter *.dll | Select-Object Name, Length | Format-Table -AutoSize
