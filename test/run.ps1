# Runs the headless checks on Windows against a local test server
# (test/server.py).  Needs python on the PATH and the built extension in
# build\com.hyperxtalk.library.net (build it on a Mac with ./build.sh; the
# module is the same on every platform).
#   powershell -ExecutionPolicy Bypass -File test\run.ps1
#   powershell -ExecutionPolicy Bypass -File test\run.ps1 -Engine "C:\path\to\HyperXTalk.exe"
param(
  [string]$Engine = "$env:USERPROFILE\Developer\HyperXTalk\build-win-x86_64\hyperxtalk\Debug\HyperXTalk.exe",
  [string]$Python = "python",
  # "headless" for the library's checks, "tsnet" for the tsNet layer's,
  # "sftp" for SFTP and FTPS against a public test server,
  # "sshkeys" for key files and SCP against the server of test/sshd (set
  # HXTNET_SSH to its address)
  [string]$Script = "headless"
)
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "build\test"
New-Item -ItemType Directory -Force $out | Out-Null
$portFile = Join-Path $out "port"
$log = Join-Path $out "$Script.log"
Remove-Item -ErrorAction SilentlyContinue $portFile, $log

$ftpRoot = Join-Path $out "ftproot"
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $ftpRoot
New-Item -ItemType Directory -Force (Join-Path $ftpRoot "sub") | Out-Null
[IO.File]::WriteAllText((Join-Path $ftpRoot "sub\hello.txt"), "ftp file contents")
$env:HXTNET_FTPROOT = ($ftpRoot -replace '\\', '/')
$server = Start-Process $Python -ArgumentList "`"$root\test\server.py`"" -RedirectStandardOutput $portFile -PassThru -WindowStyle Hidden
try {
  for ($i = 0; $i -lt 100; $i++) {
    if ((Test-Path $portFile) -and @(Get-Content $portFile).Count -ge 3) { break }
    Start-Sleep -Milliseconds 100
  }
  $ports = @(Get-Content $portFile)
  $port = $ports[0].Trim()
  $env:HXTNET_FTP = "127.0.0.1:$($ports[1].Trim())"
  $env:HXTNET_MAIL = "127.0.0.1:$($ports[2].Trim())"
  $rootSlash = $root -replace '\\', '/'
  $env:HXTNET_BASE = "http://127.0.0.1:$port"
  $env:HXTNET_PKG = "$rootSlash/build/com.hyperxtalk.library.net"
  $env:HXTNET_OUT = "$rootSlash/build/test"
  $env:HXTNET_ROOT = $rootSlash

  # A script error leaves a -ui engine hanging, so give it a time limit.
  $p = Start-Process $Engine -ArgumentList "-ui", "`"$rootSlash/test/$Script.hyperxtalkscript`"" -PassThru
  if (-not $p.WaitForExit(120000)) {
    $p.Kill()
    "FAILED: the engine was stopped after 120 seconds"
  } else {
    "engine exit: $($p.ExitCode)"
  }
  if (Test-Path $log) { Get-Content $log } else { "FAILED: no log was written" }
} finally {
  Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
}
