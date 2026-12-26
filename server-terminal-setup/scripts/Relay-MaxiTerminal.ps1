[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Relay.Common.ps1')
$setupRoot = Split-Path $PSScriptRoot -Parent
$configPath = Join-Path $setupRoot 'server-terminal.json'
$pidPath = Join-Path $setupRoot 'terminal-relay.pid'
$logPath = Join-Path $setupRoot 'terminal-relay.log'
$mutex = [Threading.Mutex]::new($false, 'Local\Bayshore-MaxiTerminal-Unicast-Relay')
try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) { $mutex.Dispose(); exit 0 }
$statusPath = Join-Path $setupRoot 'terminal-relay.status'

function Write-RelayLog([string]$Message) {
    Add-Content -LiteralPath $logPath -Value ("{0:u} {1}" -f (Get-Date), $Message) -Encoding UTF8
}

$listener = $null
$udp = $null
try {
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) { throw 'Server terminal is not configured.' }
    $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
    $serverIp = [string]$config.ServerIp
    $enabled = $config.PSObject.Properties.Name -contains 'TerminalRelayEnabled' -and [bool]$config.TerminalRelayEnabled
    if (-not $enabled) { exit 0 }
    $clientIps = @(Get-RelayTargets $config.TerminalRelayClientIps $serverIp)
    if (!$config.AutoRelay -and -not $clientIps.Count) { throw 'Relay enabled without cabinet addresses.' }

    $serverAddress = $null
    if (-not [Net.IPAddress]::TryParse($serverIp, [ref]$serverAddress) -or
        $serverAddress.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) {
        throw "Invalid relay ServerIp: $serverIp"
    }
    $leases = @{}
    if ($config.AutoRelay) {
        $listener = [Net.Sockets.TcpListener]::new($serverAddress,50767)
        $listener.Start(8)
    }
    $targets = foreach ($clientIp in $clientIps) {
        [Net.IPEndPoint]::new([Net.IPAddress]::Parse($clientIp), 50765)
    }
    $signature = "$PID|$serverIp|$($clientIps -join ',')"
    Remove-Item -LiteralPath $statusPath -Force -ErrorAction SilentlyContinue
    [IO.File]::WriteAllText($pidPath, [string]$PID, [Text.Encoding]::ASCII)
    $udp = [Net.Sockets.UdpClient]::new()
    $udp.ExclusiveAddressUse = $false
    $udp.Client.SetSocketOption([Net.Sockets.SocketOptionLevel]::Socket, [Net.Sockets.SocketOptionName]::ReuseAddress, $true)
    $udp.Client.Bind([Net.IPEndPoint]::new([Net.IPAddress]::Any, 50765))
    $udp.JoinMulticastGroup([Net.IPAddress]::Parse('225.0.0.1'), $serverAddress)
    # Ignore Windows UDP port-unreachable reports when a cabinet is offline.
    if ($env:OS -eq 'Windows_NT') {
        [void]$udp.Client.IOControl(-1744830452, [byte[]](0,0,0,0), $null) # SIO_UDP_CONNRESET
    }
    Write-RelayLog "Started (PID $PID); source $serverIp, clients $($clientIps -join ', ')."

    $clock = [Diagnostics.Stopwatch]::StartNew()
    $lastWrite = -3
    $lastGood = 0
    $lastWarning = 0
    $lastStatus = 0
    $forwarded = 0
    $problem = 'No matching local heartbeat. Check MaxiTerminal, its adapter and UDP 50765 firewall rules.'
    while ($true) {
        $now = $clock.Elapsed.TotalSeconds
        if ($listener) {
            foreach ($ip in @($leases.Keys)) {
                if ($now -ge $leases[$ip]) { $leases.Remove($ip) }
            }
            if ($listener.Pending()) {
                $peer = $listener.AcceptTcpClient()
                try {
                    $ip = $peer.Client.RemoteEndPoint.Address.ToString()
                    $peer.ReceiveTimeout = 150
                    $reader = [IO.BinaryReader]::new($peer.GetStream())
                    if ($ip -ne $serverIp -and ($leases.ContainsKey($ip) -or $leases.Count -lt 4) -and
                        [Text.Encoding]::ASCII.GetString($reader.ReadBytes(8)) -ceq 'WMMT6LAN') {
                        if (!$leases.ContainsKey($ip)) { Write-RelayLog "Joined: $ip" }
                        $leases[$ip] = $now + 150
                        $peer.GetStream().WriteByte(1)
                    }
                } catch [IO.IOException] { } catch [Net.Sockets.SocketException] { }
                finally { $peer.Dispose() }
            }
            $targets = foreach ($ip in $leases.Keys) { [Net.IPEndPoint]::new([ipaddress]$ip,50765) }
        }
        if ($now - $lastGood -ge 10 -and $now - $lastWarning -ge 10) {
            Write-RelayLog "WARNING: $problem"
            $lastWarning = $now
        }
        if (-not $udp.Client.Poll(500000, [Net.Sockets.SelectMode]::SelectRead)) { continue }
        $remote = [Net.IPEndPoint]::new([Net.IPAddress]::Any, 0)
        $data = $udp.Receive([ref]$remote)
        if (-not $remote.Address.Equals($serverAddress) -or
            [Text.Encoding]::ASCII.GetString($data) -notmatch '280811990003') { continue }
        $complete = $true
        foreach ($target in $targets) {
            try {
                if ($udp.Send($data, $data.Length, $target) -ne $data.Length) { throw 'Incomplete datagram' }
                $forwarded++
            } catch {
                $problem = "Send failed for $target. $($_.Exception.Message)"
                $complete = $false
            }
        }
        if (-not $complete) { continue }
        $lastGood = $now
        $problem = 'Heartbeat stopped. Check MaxiTerminal, its adapter and UDP 50765 firewall rules.'
        if ($now - $lastWrite -ge 2) {
            if ($listener) {
                [IO.File]::WriteAllText((Join-Path $setupRoot 'registered-players.status'), ($leases.Keys -join ', '))
            }
            if ($lastWrite -lt 0) { [IO.File]::WriteAllText($statusPath, $signature) }
            else { [IO.File]::SetLastWriteTimeUtc($statusPath, [datetime]::UtcNow) }
            if ($lastWrite -lt 0 -or $now - $lastStatus -ge 60) {
                Write-RelayLog "Sent $forwarded packets since last report. Check receipt on each cabinet."
                $lastStatus = $now
                $forwarded = 0
            }
            $lastWrite = $now
        }
    }
}
catch {
    Write-RelayLog "ERROR: $($_.Exception.Message)"
    throw
}
finally {
    if ($listener) { $listener.Stop() }
    if ($udp) { $udp.Dispose() }
    if (Test-Path -LiteralPath $pidPath -PathType Leaf) {
        $recordedPid = (Get-Content -LiteralPath $pidPath -Raw).Trim()
        if ($recordedPid -eq [string]$PID) { Remove-Item -LiteralPath $pidPath -Force -ErrorAction SilentlyContinue }
    }
    $mutex.ReleaseMutex()
    $mutex.Dispose()
    Write-RelayLog "Stopped (PID $PID)."
}
