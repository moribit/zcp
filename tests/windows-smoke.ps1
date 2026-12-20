param([Parameter(Mandatory=$true)][string]$BinaryDirectory,[string]$ExpectedVersion='1.0.1')
$ErrorActionPreference = 'Stop'
$cli = (Resolve-Path (Join-Path $BinaryDirectory 'cli/zcp.exe')).Path
$desktop = (Resolve-Path (Join-Path $BinaryDirectory 'desktop/zcp-desktop.exe')).Path
$version = & $cli --version
if ($LASTEXITCODE -ne 0 -or $version -ne "zcp $ExpectedVersion") { throw "Unexpected CLI version: $version" }
$root = Join-Path $env:RUNNER_TEMP ('zcp-smoke-' + [guid]::NewGuid())
$output = Join-Path $root '受信 folder'
$nativeOutput = Join-Path $root 'native-output'
New-Item -ItemType Directory -Path $output,$nativeOutput -Force | Out-Null
$source = Join-Path $root '日本語 test.bin'
$bytes = New-Object byte[] (16 * 1024 * 1024 + 73)
[System.Random]::new(2026).NextBytes($bytes)
[System.IO.File]::WriteAllBytes($source,$bytes)
function Free-Port {
    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,0)
    $listener.Start(); $port = $listener.LocalEndpoint.Port; $listener.Stop(); return $port
}
$port = Free-Port
$log = Join-Path $root 'receiver.log'
$receiver = Start-Process -FilePath $cli -ArgumentList ('receive --bind 127.0.0.1 --port {0} --output "{1}"' -f $port,$output) -RedirectStandardError $log -PassThru
$app = $null
try {
    for ($i=0; $i -lt 100; $i++) {
        if ($receiver.HasExited) { throw (Get-Content $log -Raw) }
        if ((Test-Path $log) -and (Get-Content $log -Raw) -match 'Listening:') { break }
        Start-Sleep -Milliseconds 100
    }
    $scan = (& $cli scan --port $port --json | Out-String) | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) { throw 'CLI scan failed' }
    if (-not ($scan | Where-Object { $_.os -eq 'Windows' -and $_.hostname.Length -gt 0 })) { throw 'Missing Windows hostname/OS in scan results' }
    & $cli send --connections 4 --resume "127.0.0.1:$port" $source
    if ($LASTEXITCODE -ne 0) { throw 'Parallel transfer failed' }
    $received = Join-Path $output (Split-Path $source -Leaf)
    if ((Get-FileHash $source).Hash -ne (Get-FileHash $received).Hash) { throw 'Transferred file differs' }
    $nativePort = Free-Port
    $app = Start-Process -FilePath $desktop -ArgumentList ('--port {0} --output "{1}"' -f $nativePort,$nativeOutput) -PassThru
    if (-not $app.WaitForInputIdle(10000)) { throw 'Desktop did not enter its message loop' }
    Start-Sleep -Seconds 2
    $app.Refresh()
    if ($app.HasExited -or $app.MainWindowHandle -eq 0) { throw 'Desktop window was not created' }
    if (-not $app.CloseMainWindow()) { throw 'Could not close desktop normally' }
    if (-not $app.WaitForExit(10000)) { throw 'Desktop did not stop its background tasks' }
    if ($app.ExitCode -ne 0) { throw "Desktop exited with code $($app.ExitCode)" }
    Write-Output 'Windows CLI transfer, hostname/OS scan, native icon/window startup and normal exit passed.'
} finally {
    if ($app -and -not $app.HasExited) { Stop-Process -Id $app.Id -Force }
    if (-not $receiver.HasExited) { Stop-Process -Id $receiver.Id -Force }
}
