# cass-install-gate.ps1 - runs ON cass (Windows). The install-pillar half of
# `cyrius audit` for Windows (v6.0.85): run the REAL install.ps1 into a scratch
# CYRIUS_HOME, then `cyrius build` a return-42 program and assert exit 42 -
# catching a tarball missing cyrius.exe, a broken installer, or a non-runnable
# build output. The Windows analog of the ecb install gate. Exit 0 = pass.
# ASCII-only (Windows PowerShell 5.1 reads scripts as the system codepage).
# v6.6.6: -RunDir is the caller's per-run staging directory. install.ps1, the scratch
# CYRIUS_HOME and the build output all used FIXED names under %USERPROFILE% (_coiw,
# _co_tw.exe), so two runs of this gate clobbered each other's install sandbox. It
# defaults to %USERPROFILE% so an older caller still works. CHANGELOG [6.6.6]
param([string]$Tarball, [string]$Test, [string]$RunDir = "")
$ErrorActionPreference = "Stop"

if ([string]::IsNullOrEmpty($RunDir)) { $RunDir = $env:USERPROFILE }
$installer = Join-Path $RunDir "install.ps1"

$env:CYRIUS_HOME = Join-Path $RunDir "iw"
Remove-Item -Recurse -Force $env:CYRIUS_HOME -ErrorAction SilentlyContinue

# -AllowUnsigned: the tarball is this gate's own unsigned local build (build-windows-tarball.sh), which
# is exactly what the override is for. Without it the pillar is green only while cass has no
# cyrsign.exe on PATH - install.ps1 refuses an unsigned tarball whenever a trusted verifier exists.
# v6.8.4: %TEMP% is this run's own, so that what install.ps1 leaves there is seen: every install left the unpacked
# archive (129 of them, 1.9 GB, on cass). CHANGELOG [6.8.4]
$env:TEMP = Join-Path $RunDir "tmp"
New-Item -ItemType Directory -Force -Path $env:TEMP | Out-Null
function Assert-NothingLeft([string]$After) {
    $left = @(Get-ChildItem $env:TEMP -Filter "cyrius-install-*")
    if ($left.Count -ne 0) { Write-Host "TEMP: $After left $($left[0].FullName)"; exit 1 }
}
& powershell -ExecutionPolicy Bypass -File $installer -Tarball $Tarball -NoPath -AllowUnsigned
if ($LASTEXITCODE -ne 0) { Write-Host "INSTALL FAIL ($LASTEXITCODE)"; exit 1 }
Assert-NothingLeft "the install"

$out = Join-Path $RunDir "tw.exe"
Remove-Item $out -ErrorAction SilentlyContinue
& (Join-Path $env:CYRIUS_HOME "bin\cyrius.exe") build $Test $out
if ($LASTEXITCODE -ne 0) { Write-Host "BUILD FAIL ($LASTEXITCODE)"; exit 1 }
if (-not (Test-Path $out)) { Write-Host "NO OUTPUT"; exit 1 }

& $out
$rc = $LASTEXITCODE
if ($rc -ne 42) { Write-Host "RUN exit $rc != 42"; exit 1 }

# v6.8.5: the README's first program, run in a directory of its own: no project and no lib\ there, so its include is read
# from the install (versions\<v>\lib). Through 6.8.4 cycc.exe did not look there: "cannot open include file". CHANGELOG [6.8.5]
$alone = Join-Path $RunDir "alone"
New-Item -ItemType Directory -Force -Path $alone | Out-Null
Set-Content -Path (Join-Path $alone "hello.cyr") -Encoding ASCII -Value 'include "lib/string.cyr"', '', 'fn main() {', '    println("Hello from Cyrius");', '    return 0;', '}'
Push-Location $alone
$said = & (Join-Path $env:CYRIUS_HOME "bin\cyrius.exe") run hello.cyr
$rc = $LASTEXITCODE
Pop-Location
if (($rc -ne 0) -or ("$said" -ne "Hello from Cyrius")) { Write-Host "OUTSIDE A PROJECT: exit $rc, '$said', want 0 and 'Hello from Cyrius'"; exit 1 }

# v6.8.4: a stage that is no whole toolchain is refused by name before anything is made: no versions\9.9.9, and `current`
# and bin\cycc.exe are what the install above left. With an empty bin\ install.ps1 said "installed" and `current` was
# 9.9.9, over the old cycc.exe. CHANGELOG [6.8.4]
$cur = Join-Path $env:CYRIUS_HOME "current"
$cc = Join-Path $env:CYRIUS_HOME "bin\cycc.exe"
$was = (Get-Content $cur -Raw) + (Get-FileHash $cc).Hash
foreach ($row in @(@("no-bin", "no bin\cycc.exe in"), @("empty-bin", "no bin\cycc.exe in"), @("no-lib", "no lib\ in"), @("empty-lib", "no lib\ in"))) {
    $st = Join-Path $RunDir ("st-" + $row[0])
    New-Item -ItemType Directory -Force -Path "$st\bin", "$st\lib" | Out-Null
    Set-Content -Path "$st\VERSION" -Value "9.9.9"
    if ($row[0] -notlike "*-bin") { Copy-Item $cc "$st\bin\cycc.exe" }
    if ($row[0] -notlike "*-lib") { Set-Content -Path "$st\lib\x.cyr" -Value "fn x(): i64 { return 0; }" }
    if ($row[0] -eq "no-bin") { Remove-Item "$st\bin" }
    if ($row[0] -eq "no-lib") { Remove-Item "$st\lib" }
    $ErrorActionPreference = "Continue"   # PowerShell 5.1 throws on the first stderr line of a program otherwise
    $said = (& powershell -ExecutionPolicy Bypass -File $installer -Stage $st -NoPath 2>&1 | Out-String) -replace '\s+', ' '
    $rc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if (($rc -eq 0) -or (-not $said.Contains($row[1]))) { Write-Host "STAGE $($row[0]): exit $rc, want a refusal that says '$($row[1])': $said"; exit 1 }
    if (Test-Path (Join-Path $env:CYRIUS_HOME "versions\9.9.9")) { Write-Host "STAGE $($row[0]): versions\9.9.9 was made"; exit 1 }
    if (((Get-Content $cur -Raw) + (Get-FileHash $cc).Hash) -ne $was) { Write-Host "STAGE $($row[0]): current or bin\cycc.exe changed"; exit 1 }
}
# A refusal after the archive is unpacked: the real one, under a name that says another version.
$renamed = Join-Path $RunDir "cyrius-9.9.9-x86_64-windows.tar.gz"
Copy-Item $Tarball $renamed
$ErrorActionPreference = "Continue"
$said = (& powershell -ExecutionPolicy Bypass -File $installer -Tarball $renamed -Sha256 (Get-FileHash $renamed).Hash -NoPath -AllowUnsigned 2>&1 | Out-String) -replace '\s+', ' '
$rc = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if (($rc -eq 0) -or (-not $said.Contains("names release 9.9.9 but"))) { Write-Host "RENAMED: exit $rc, want a refusal: $said"; exit 1 }
Assert-NothingLeft "a refusal after the unpack"
Write-Host "OK"
exit 0
