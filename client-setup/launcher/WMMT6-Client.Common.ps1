function Read-WmmtSettings([byte[]]$Bytes) {
    $inputStream = [IO.MemoryStream]::new($Bytes, $false)
    $gzip = [IO.Compression.GZipStream]::new($inputStream, [IO.Compression.CompressionMode]::Decompress)
    $outputStream = [IO.MemoryStream]::new()
    try {
        $gzip.CopyTo($outputStream)
        return [Text.UTF8Encoding]::new($false, $true).GetString($outputStream.ToArray())
    } finally {
        $gzip.Dispose()
        $inputStream.Dispose()
        $outputStream.Dispose()
    }
}

function Set-WmmtCabinetSettings([byte[]]$Bytes, [ValidateRange(1, 4)][int]$CabinetId) {
    $text = Read-WmmtSettings $Bytes
    $pattern = '(?m)^(\s*mPcbId\s*=\s*)\d+(\s*(?:--[^\r\n]*)?)$'
    if ([regex]::Matches($text, $pattern).Count -ne 1) {
        throw 'Game settings must contain exactly one mPcbId assignment. No settings were changed.'
    }
    # The game's Service menu displays 1-4; the saved PCB ID is zero-based (0-3).
    $pcbId = $CabinetId - 1
    $text = [regex]::Replace($text, $pattern, { param($match) $match.Groups[1].Value + $pcbId + $match.Groups[2].Value })
    return ,(Compress-WmmtSettings $text)
}

function Compress-WmmtSettings([string]$Text) {
    $outputStream = [IO.MemoryStream]::new()
    $gzip = [IO.Compression.GZipStream]::new($outputStream, [IO.Compression.CompressionMode]::Compress, $true)
    try {
        $encoded = [Text.UTF8Encoding]::new($false).GetBytes($text)
        $gzip.Write($encoded, 0, $encoded.Length)
        $gzip.Dispose()
        return ,$outputStream.ToArray()
    } finally {
        $gzip.Dispose()
        $outputStream.Dispose()
    }
}

function Get-WmmtExitOutcome([int]$ExitCode, [bool]$EscapeRequested, [bool]$HasCrashReport) {
    # NTSTATUS failures (including access violations) remain errors, even near Esc.
    $nativeFailure = $ExitCode -lt 0 -and $ExitCode -ne -1
    if ($HasCrashReport -or $nativeFailure) { return 'Crash' }
    if ($EscapeRequested) { return 'UserExit' }
    if ($ExitCode -eq 0) { return 'NormalExit' }
    return 'UnexpectedExit'
}

# Connecting a UDP socket selects a local address without sending a datagram.
function Get-WmmtLocalIp([string]$Destination) {
    $socket = [Net.Sockets.UdpClient]::new()
    try {
        $socket.Connect([Net.IPAddress]::Parse($Destination), 50765)
        return $socket.Client.LocalEndPoint.Address.ToString()
    } finally { $socket.Dispose() }
}

function Get-WmmtHostsLines([string[]]$Lines, [string]$ServerIp) {
    $names = 'tenporouter.loc','bbrouter.loc','naominet.jp'
    foreach ($line in $Lines) {
        if ($line.Trim() -eq '# Bayshore portable client') { continue }
        $parts = $line -split '#',2
        $fields = $parts[0].Trim() -split '\s+'
        if ($fields.Count -lt 2) { $line; continue }
        $aliases = @($fields | Select-Object -Skip 1 | Where-Object { $_ -notin $names })
        if ($aliases.Count -eq $fields.Count - 1) { $line; continue }
        $entry = if ($aliases.Count) { "$($fields[0]) $($aliases -join ' ')" } else { '' }
        if ($parts.Count -gt 1) { $entry = "$entry #$($parts[1])".TrimStart() }
        if ($entry) { $entry }
    }
    '# Bayshore portable client'
    foreach ($name in $names) { "$ServerIp $name" }
}

# Requests apply to this WLAN client handle only. Never alter driver defaults,
# roaming policies, system power plans, or another adapter.
function Start-WmmtWifiSession([string]$AdapterIp) {
    $handle = [IntPtr]::Zero
    try {
        $nic = [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
            Where-Object { $_.NetworkInterfaceType -eq 'Wireless80211' -and $_.OperationalStatus -eq 'Up' -and
                $AdapterIp -in @($_.GetIPProperties().UnicastAddresses | ForEach-Object { $_.Address.ToString() }) } |
            Select-Object -First 1
        if (-not $nic) { return }
        if (-not ('WmmtWireless' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WmmtWireless {
    [DllImport("wlanapi.dll")]
    public static extern uint WlanOpenHandle(uint version, IntPtr reserved, out uint negotiated, out IntPtr handle);
    [DllImport("wlanapi.dll")]
    private static extern uint WlanSetInterface(IntPtr handle, ref Guid adapter, int opcode, uint size, ref int value, IntPtr reserved);
    [DllImport("wlanapi.dll")]
    public static extern uint WlanCloseHandle(IntPtr handle, IntPtr reserved);
    public static uint Set(IntPtr handle, Guid adapter, int opcode, int value) {
        return WlanSetInterface(handle, ref adapter, opcode, 4, ref value, IntPtr.Zero);
    }
}
'@
        }
        $version = [uint32]0
        $errorCode = [WmmtWireless]::WlanOpenHandle(2,[IntPtr]::Zero,[ref]$version,[ref]$handle)
        if ($errorCode) { throw "WlanOpenHandle returned $errorCode" }
        $id = [guid]$nic.Id
        $stream = [WmmtWireless]::Set($handle,$id,3,1)
        $scan = [WmmtWireless]::Set($handle,$id,2,0)
        return [pscustomobject]@{ Handle=$handle; Adapter=$id; Streaming=$stream; Scan=$scan }
    } catch {
        if ($handle -ne [IntPtr]::Zero) { [void][WmmtWireless]::WlanCloseHandle($handle,[IntPtr]::Zero) }
        Write-Warning "Wi-Fi session options unavailable. Continuing normally. $($_.Exception.Message)"
    }
}

function Stop-WmmtWifiSession($Session) {
    if (-not $Session) { return }
    try {
        if ($Session.Scan -eq 0) { [void][WmmtWireless]::Set($Session.Handle,$Session.Adapter,2,1) }
        if ($Session.Streaming -eq 0) { [void][WmmtWireless]::Set($Session.Handle,$Session.Adapter,3,0) }
    } finally { [void][WmmtWireless]::WlanCloseHandle($Session.Handle,[IntPtr]::Zero) }
}

function Register-WmmtRelay([ipaddress]$Address) {
    $peer = [Net.Sockets.TcpClient]::new()
    try {
        $task = $peer.ConnectAsync($Address,50767)
        if (!$task.Wait(800)) { return $false }
        $peer.ReceiveTimeout = 1500
        $stream = $peer.GetStream()
        $stream.Write([Text.Encoding]::ASCII.GetBytes('WMMT6LAN'),0,8)
        return $stream.ReadByte() -eq 1
    } catch { return $false }
    finally { $peer.Dispose() }
}

function Test-WmmtTerminalTcp([ipaddress]$Address, [int]$TimeoutMs = 2500) {
    $peer = [Net.Sockets.TcpClient]::new()
    try {
        $task = $peer.ConnectAsync($Address,50765)
        return ($task.Wait($TimeoutMs) -and $peer.Connected)
    } catch { return $false }
    finally { $peer.Dispose() }
}
