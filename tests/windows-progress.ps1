param([Parameter(Mandatory=$true)][string]$Desktop)
$ErrorActionPreference = 'Stop'
$Desktop = (Resolve-Path $Desktop).Path
Add-Type @'
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class ProgressProbe {
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowExW(IntPtr parent, IntPtr after, string cls, IntPtr title);
    [DllImport("user32.dll")] public static extern IntPtr SendMessageW(IntPtr window, uint message, UIntPtr wp, IntPtr lp);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr window, StringBuilder text, int capacity);
    [DllImport("user32.dll", EntryPoint="SendMessageW", CharSet=CharSet.Unicode)] public static extern IntPtr GetControlText(IntPtr window, uint message, UIntPtr capacity, StringBuilder text);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr window, IntPtr dc, uint flags);
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
}
'@
Add-Type -AssemblyName System.Drawing
$root = Join-Path $env:RUNNER_TEMP ('zcp-progress-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $root,artifacts -Force | Out-Null
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback,0)
$listener.Start(); $port = $listener.LocalEndpoint.Port; $listener.Stop()
$app = Start-Process $Desktop -ArgumentList ('--port {0} --bind 127.0.0.1 --output "{1}"' -f $port,$root) -RedirectStandardError (Join-Path $root 'native.log') -PassThru
$script:window = [IntPtr]::Zero
function Capture([string]$Name) {
    $rect = [ProgressProbe+Rect]::new()
    if (-not [ProgressProbe]::GetWindowRect($script:window,[ref]$rect)) { return }
    $bitmap = [System.Drawing.Bitmap]::new(($rect.Right-$rect.Left),($rect.Bottom-$rect.Top))
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $dc = $graphics.GetHdc()
    try { [void][ProgressProbe]::PrintWindow($script:window,$dc,2) }
    finally { $graphics.ReleaseHdc($dc); $graphics.Dispose() }
    try { $bitmap.Save((Join-Path (Get-Location) "artifacts/$Name.png"),[System.Drawing.Imaging.ImageFormat]::Png) }
    finally { $bitmap.Dispose() }
}
function Status-Text {
    $result = @()
    $child = [IntPtr]::Zero
    while ($true) {
        $child = [ProgressProbe]::FindWindowExW($script:window,$child,'Static',[IntPtr]::Zero)
        if ($child -eq [IntPtr]::Zero) { break }
        $text = [System.Text.StringBuilder]::new(2048)
        [void][ProgressProbe]::GetControlText($child,0x0d,[UIntPtr]::new([uint64]$text.Capacity),$text)
        $result += $text.ToString()
    }
    return ($result -join ' | ')
}
function Put-Number([byte[]]$Buffer,[int]$Offset,[ulong]$Value,[int]$Length) {
    for ($i=$Length-1; $i -ge 0; $i--) { $Buffer[$Offset+$i] = [byte]($Value -band 255); $Value = $Value -shr 8 }
}
function Send-Frame($Stream,[int]$Kind,[byte[]]$Body) {
    $header = [byte[]]::new(16)
    [System.Text.Encoding]::ASCII.GetBytes('ZCP1').CopyTo($header,0)
    Put-Number $header 4 1 2
    Put-Number $header 6 $Kind 2
    Put-Number $header 12 $Body.Length 4
    $Stream.Write($header,0,$header.Length)
    if ($Body.Length -gt 0) { $Stream.Write($Body,0,$Body.Length) }
}
function Read-Exact($Stream,[int]$Length) {
    $buffer = [byte[]]::new($Length)
    $done = 0
    while ($done -lt $Length) { $n = $Stream.Read($buffer,$done,$Length-$done); if ($n -eq 0) { throw 'Peer closed stream' }; $done += $n }
    return ,$buffer
}
function Expect-Frame($Stream,[int]$Kind) {
    $header = Read-Exact $Stream 16
    $actual = [int]$header[6]*256 + $header[7]
    $length = [int]$header[12]*16777216 + [int]$header[13]*65536 + [int]$header[14]*256 + $header[15]
    if ($length -gt 1024) { throw 'Unexpected response length' }
    $body = Read-Exact $Stream $length
    if ($actual -eq 7) { throw ([System.Text.Encoding]::UTF8.GetString($body)) }
    if ($actual -ne $Kind) { throw "Expected frame $Kind, got $actual" }
    return ,$body
}
function Connect-Peer {
    $client = [System.Net.Sockets.TcpClient]::new()
    $client.NoDelay = $true
    $client.Connect('127.0.0.1',$port)
    $client.GetStream().ReadTimeout = 10000
    return $client
}
function Check-Position([IntPtr]$Bar,[int]$Expected,[int]$Connections) {
    $position = -1
    for ($i=0; $i -lt 40; $i++) {
        $position = [ProgressProbe]::SendMessageW($Bar,0x408,[UIntPtr]::Zero,[IntPtr]::Zero).ToInt32()
        if ($position -eq $Expected) { break }
        Start-Sleep -Milliseconds 100
    }
    $text = Status-Text
    Write-Output "connections=$Connections expected=$Expected actual=$position text=$text"
    Capture "receive-$Connections-$Expected"
    if ($position -ne $Expected) { throw "Receive bar did not update: expected $Expected, actual $position" }
}
function Transfer([int]$Connections,[IntPtr]$Bar) {
    $total = 8 * 1024 * 1024
    $chunkSize = 64 * 1024
    $identity = [byte[]]::new(32)
    [Array]::Fill($identity,[byte]($Connections+32))
    $name = "native-progress-$Connections.bin"
    $nameBytes = [System.Text.Encoding]::UTF8.GetBytes($name)
    $control = Connect-Peer
    $clients = [System.Collections.Generic.List[System.Net.Sockets.TcpClient]]::new()
    $workers = @()
    try {
        $hello = [byte[]]::new(34); Put-Number $hello 32 65535 2
        Send-Frame $control.GetStream() 1 $hello
        $metadata = [byte[]]::new(48+$nameBytes.Length)
        $identity.CopyTo($metadata,0)
        Put-Number $metadata 32 $total 8
        Put-Number $metadata 40 $chunkSize 4
        Put-Number $metadata 44 $Connections 2
        $nameBytes.CopyTo($metadata,48)
        Send-Frame $control.GetStream() 2 $metadata
        $null = Expect-Frame $control.GetStream() 2
        for ($i=0; $i -lt $Connections; $i++) {
            $client = $control
            if ($Connections -gt 1) {
                $client = Connect-Peer; $clients.Add($client)
                $hello = [byte[]]::new(34); $identity.CopyTo($hello,0); Put-Number $hello 32 $i 2
                Send-Frame $client.GetStream() 1 $hello
            }
            $start = [long]($i * ($total / $Connections))
            $end = [long](($i+1) * ($total / $Connections))
            $range = [byte[]]::new(16); Put-Number $range 0 $start 8; Put-Number $range 8 $end 8
            Send-Frame $client.GetStream() 4 $range
            $null = Expect-Frame $client.GetStream() 3
            $workers += @{ Stream=$client.GetStream(); Start=$start; Offset=$start; End=$end }
        }
        foreach ($percent in @(25,75,100)) {
            foreach ($worker in $workers) {
                $target = $worker.Start + [long](($worker.End-$worker.Start)*$percent/100)
                while ($worker.Offset -lt $target) {
                    $body = [byte[]]::new(16+$chunkSize)
                    Put-Number $body 0 $worker.Offset 8
                    Send-Frame $worker.Stream 5 $body
                    $worker.Offset += $chunkSize
                }
            }
            if ($percent -lt 100) { Check-Position $Bar ($percent*10) $Connections }
        }
        foreach ($worker in $workers) { Send-Frame $worker.Stream 6 @(); $null = Expect-Frame $worker.Stream 6 }
        Send-Frame $control.GetStream() 6 @()
        $null = Expect-Frame $control.GetStream() 6
        Check-Position $Bar 1000 $Connections
        if ((Get-Item (Join-Path $root $name)).Length -ne $total) { throw 'Received size mismatch' }
    } finally {
        foreach ($client in $clients) { $client.Dispose() }
        $control.Dispose()
    }
}
try {
    if (-not $app.WaitForInputIdle(10000)) { throw 'Desktop did not start its message loop' }
    Start-Sleep -Seconds 2
    $app.Refresh(); $script:window = $app.MainWindowHandle
    if ($app.HasExited -or $script:window -eq [IntPtr]::Zero) { throw 'Desktop window missing' }
    $sendBar = [ProgressProbe]::FindWindowExW($script:window,[IntPtr]::Zero,'msctls_progress32',[IntPtr]::Zero)
    $receiveBar = [ProgressProbe]::FindWindowExW($script:window,$sendBar,'msctls_progress32',[IntPtr]::Zero)
    if ($receiveBar -eq [IntPtr]::Zero) { throw 'Receive progress control missing' }
    Transfer 1 $receiveBar
    Transfer 4 $receiveBar
    # A second UI must not silently share a receiver port and leave the visible
    # window at zero while another process accepts the incoming transfer.
    $secondOutput = Join-Path $root 'second-instance'
    New-Item -ItemType Directory -Path $secondOutput -Force | Out-Null
    $second = Start-Process $Desktop -ArgumentList ('--port {0} --bind 127.0.0.1 --output "{1}"' -f $port,$secondOutput) -PassThru
    $firstWindow = $script:window
    try {
        if (-not $second.WaitForInputIdle(10000)) { throw 'Second UI did not start' }
        Start-Sleep -Seconds 2
        $second.Refresh(); $script:window = $second.MainWindowHandle
        $text = Status-Text
        Write-Output "Second instance receiver state: $text"
        Capture 'second-instance'
        if ($text -notmatch '受信を開始できません|受信ポート.*使用') { throw 'Second GUI silently accepted the same receive port' }
        if (-not $second.CloseMainWindow() -or -not $second.WaitForExit(10000)) { throw 'Second UI did not stop' }
    } finally {
        $script:window = $firstWindow
        if (-not $second.HasExited) { Stop-Process -Id $second.Id -Force }
    }
    if (-not $app.CloseMainWindow() -or -not $app.WaitForExit(10000) -or $app.ExitCode -ne 0) { throw 'Desktop did not exit cleanly' }
    # Disabling port sharing must not prevent restarting after completed sends.
    $restartOutput = Join-Path $root 'restart'
    New-Item -ItemType Directory -Path $restartOutput -Force | Out-Null
    $app = Start-Process $Desktop -ArgumentList ('--port {0} --bind 127.0.0.1 --output "{1}"' -f $port,$restartOutput) -PassThru
    if (-not $app.WaitForInputIdle(10000)) { throw 'Restarted UI did not start' }
    Start-Sleep -Seconds 2
    $app.Refresh(); $script:window = $app.MainWindowHandle
    $text = Status-Text
    Write-Output "Restarted receiver state: $text"
    Capture 'restart'
    if ($text -notmatch '受信待ち' -or $text -match '受信を開始できません') { throw 'Receiver port could not be reused after shutdown' }
    if (-not $app.CloseMainWindow() -or -not $app.WaitForExit(10000) -or $app.ExitCode -ne 0) { throw 'Restarted UI did not exit cleanly' }
} finally {
    if (-not $app.HasExited) { Capture 'failure'; Stop-Process -Id $app.Id -Force }
}
