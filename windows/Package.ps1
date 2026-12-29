# Build a per-user installer and verify that it installs the exact portable binary.
$ErrorActionPreference = "Stop"
$exe = "Cat Cursor 亲密版.exe"
$base = "Cat-Cursor-亲密版-1.5.1-Windows"
$nsis = "${env:ProgramFiles(x86)}\NSIS\makensis.exe"
& $nsis /INPUTCHARSET UTF8 /V3 setup.nsi
if ($LASTEXITCODE) { throw "NSIS build failed" }
Compress-Archive -LiteralPath "out\$exe" -DestinationPath "out\$base-免安装版.zip" -Force
if (!$env:GITHUB_ACTIONS) { return }
$installDir = "$env:LOCALAPPDATA\Programs\Cat Cursor Affinity"
$lnk = Join-Path ([Environment]::GetFolderPath("Programs")) "Cat Cursor 亲密版.lnk"
if ((Test-Path $installDir) -or (Test-Path $lnk)) { throw "Existing installation in test profile" }
$setup = (Resolve-Path "out\$base-安装版.exe").Path
# Inspect the actual graphical welcome screen on the disposable Windows runner.
Add-Type -AssemblyName System.Windows.Forms
$wizard = Start-Process $setup -PassThru
try {
    if (!$wizard.WaitForInputIdle(15000)) { throw "Setup did not display its window" }
    Start-Sleep -Milliseconds 1250
    $wizard.Refresh()
    if (!$wizard.MainWindowHandle) { throw "Missing installer window" }
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class SetupBounds {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int L,T,R,B; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, out Rect rect);
}
"@
    $box = New-Object 'SetupBounds+Rect'
    if (![SetupBounds]::GetWindowRect($wizard.MainWindowHandle,[ref]$box)) { throw "Installer bounds missing" }
    $area = [System.Drawing.Rectangle]::FromLTRB($box.L+7,$box.T,$box.R-7,$box.B-7)
    $frame = [System.Drawing.Bitmap]::new($area.Width, $area.Height)
    $graphics = [System.Drawing.Graphics]::FromImage($frame)
    try {
        $graphics.CopyFromScreen($area.Location,[System.Drawing.Point]::Empty,$area.Size)
        $frame.Save("$pwd\..\shots\setup.png",[System.Drawing.Imaging.ImageFormat]::Png)
    } finally { $graphics.Dispose(); $frame.Dispose() }
} finally {
    if (!$wizard.HasExited) { $wizard.Kill(); $wizard.WaitForExit() }
}
$portable = Join-Path $env:RUNNER_TEMP "portable"
Expand-Archive "out\$base-免安装版.zip" -DestinationPath $portable
$expected = (Get-FileHash "out\$exe").Hash
if ((Get-FileHash "$portable\$exe").Hash -ne $expected) { throw "ZIP mismatch" }
$p = Start-Process $setup -ArgumentList "/S" -Wait -PassThru
if ($p.ExitCode -or !(Test-Path $lnk)) { throw "Installation failed: $($p.ExitCode)" }
if ((Get-FileHash "$installDir\$exe").Hash -ne $expected) { throw "Installed file mismatch" }
# WScript.Shell can substitute '?' for Chinese names on non-Chinese Windows.
# Resolve the actual shell link with Explorer and exercise it via ShellExecute.
$explorer = New-Object -ComObject Shell.Application
$folder = $explorer.NameSpace([string](Split-Path -Parent $lnk))
$link = $folder.ParseName([string](Split-Path -Leaf $lnk))
$target = $link.GetLink.Path
if ($target -ne "$installDir\$exe") { throw "Broken shortcut: got '$target', expected '$installDir\$exe'" }
"Start menu target: $target"
$env:CATCURSOR_DIR = "$env:RUNNER_TEMP\installed-profile"
$report = Join-Path (Resolve-Path ../shots).Path "installed.txt"
$test = Start-Process $lnk -Verb Open -ArgumentList '--logictest',("`"" + $report + "`"") -Wait -PassThru
if ($test.ExitCode -or !(Test-Path $report) -or (Select-String -SimpleMatch "FAIL " -Path $report)) { throw "Start menu launch or installed logic checks failed" }
"Start menu launch and installed program tests passed"
$p = Start-Process "$installDir\Uninstall.exe" -ArgumentList "/S" -Wait -PassThru
if ($p.ExitCode -or (Test-Path "$installDir\$exe") -or (Test-Path $lnk)) { throw "Removal failed" }
if (!(Test-Path "$env:CATCURSOR_DIR\settings.json")) { throw "Settings lost" }
"PASS Setup, shortcut, portable ZIP, installed binary and removal"
