# Build a per-user installer and verify that it installs the exact portable binary.
$ErrorActionPreference = "Stop"
$exe = "Cat Cursor Affinity.exe"
$base = "Cat-Cursor-Affinity-1.5.1-Windows"
$nsis = "${env:ProgramFiles(x86)}\NSIS\makensis.exe"
& $nsis /INPUTCHARSET UTF8 /V3 setup.nsi
if ($LASTEXITCODE) { throw "NSIS build failed" }
Compress-Archive -LiteralPath "out\$exe" -DestinationPath "out\$base-Portable.zip" -Force
if (!$env:GITHUB_ACTIONS) { return }
$installDir = "$env:LOCALAPPDATA\Programs\Cat Cursor Affinity"
$lnk = Join-Path ([Environment]::GetFolderPath("Programs")) "Cat Cursor Affinity.lnk"
if ((Test-Path $installDir) -or (Test-Path $lnk)) { throw "Existing installation in test profile" }
$setup = (Resolve-Path "out\$base-Setup.exe").Path
$portable = Join-Path $env:RUNNER_TEMP "portable"
Expand-Archive "out\$base-Portable.zip" -DestinationPath $portable
$expected = (Get-FileHash "out\$exe").Hash
if ((Get-FileHash "$portable\$exe").Hash -ne $expected) { throw "ZIP mismatch" }
$p = Start-Process $setup -ArgumentList "/S" -Wait -PassThru
if ($p.ExitCode -or !(Test-Path $lnk)) { throw "Installation failed: $($p.ExitCode)" }
if ((Get-FileHash "$installDir\$exe").Hash -ne $expected) { throw "Installed file mismatch" }
$target = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).TargetPath
if ($target -ne "$installDir\$exe") { throw "Broken shortcut" }
$env:CATCURSOR_DIR = "$env:RUNNER_TEMP\installed-profile"
$test = Start-Process $target -ArgumentList '--logictest',"`"$pwd\..\shots\installed.txt`"" -Wait -PassThru
if ($test.ExitCode) { throw "Installed binary failed logic test" }
$p = Start-Process "$installDir\Uninstall.exe" -ArgumentList "/S" -Wait -PassThru
if ($p.ExitCode -or (Test-Path "$installDir\$exe") -or (Test-Path $lnk)) { throw "Removal failed" }
if (!(Test-Path "$env:CATCURSOR_DIR\settings.json")) { throw "Settings lost" }
"PASS Setup, shortcut, portable ZIP, installed binary and removal"
