[CmdletBinding()]
param([ValidateSet('Play','Relay','Peers','Info')][string]$Mode = 'Info')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'launcher\WMMT6-Client.Common.ps1')
$path = Join-Path $root 'player-local.json'
if (-not (Test-Path -LiteralPath $path)) {
    if ($Mode -ne 'Info') { throw 'Run player setup first.' }
    Write-Host 'Player LAN IPv4 address:'
    Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4DefaultGateway } |
        ForEach-Object { Write-Host "$($_.InterfaceAlias)  $($_.IPv4Address.IPAddress)" }
    return
}
$config = Get-Content -LiteralPath $path -Encoding UTF8 -Raw | ConvertFrom-Json
$local = [ipaddress]$config.AdapterIp
$server = [ipaddress]$config.ServerIp
$cab = [int]$config.CabinetId
Write-Host "Cabinet $cab   Player $local   Server $server"
$current = Get-WmmtLocalIp "$server"
if ($current -ne "$local") { throw "Route now uses $current. Rerun player setup and update the server relay list." }
if ($Mode -eq 'Info') { return }
if ($Mode -eq 'Play') {
    if (-not (Test-Path -LiteralPath $config.Launcher -PathType Leaf)) { throw 'Launcher missing. Rerun setup.' }
    & $config.Launcher
    exit $LASTEXITCODE
}
if (Get-Process -Name wmn6r -ErrorAction SilentlyContinue) { throw 'Close WMMT6 before testing.' }
$admin = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $child = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode $Mode"
    exit $child.ExitCode
}

$port = if ($Mode -eq 'Relay') { 50765 } else { 50766 }
$source = if ($Mode -eq 'Relay') { "$server" } else { 'LocalSubnet' }
$rule = 'Bayshore-Diagnostic-' + [guid]::NewGuid()
$socket = [Net.Sockets.UdpClient]::new()
$wifiSession = $null
$failed = $false
$ruleCreated = $false
try {
    New-NetFirewallRule -Name $rule -DisplayName $rule -Direction Inbound -Action Allow -Protocol UDP -LocalPort $port -RemoteAddress $source -Program (Get-Process -Id $PID).Path | Out-Null
    $ruleCreated = $true
    $socket.ExclusiveAddressUse = $true
    $remote = [Net.IPEndPoint]::new([ipaddress]::Any,0)
    $clock = [Diagnostics.Stopwatch]::StartNew()
    if ($Mode -eq 'Relay') {
        # Bind only this address and do not join multicast. Test relay delivery.
        $socket.Client.Bind([Net.IPEndPoint]::new($local,$port))
        if (Test-WmmtTerminalTcp $server) {
            Write-Host "MaxiTerminal TCP 50765 reachable on $server."
        } else {
            $failed = $true
            Write-Warning "E0525: TCP 50765 unreachable on $server. Run the updated START-SERVER.bat and check the server firewall. UDP may still pass."
        }
        $null = Register-WmmtRelay $server
        Write-Host "Waiting up to 12 seconds for unicast from $server..."
        $received = 0
        while ($clock.Elapsed.TotalSeconds -lt 12 -and $received -lt 3) {
            if (-not $socket.Client.Poll(250000,[Net.Sockets.SelectMode]::SelectRead)) { continue }
            $data = $socket.Receive([ref]$remote)
            if ($remote.Address.Equals($server) -and $remote.Port -eq $port -and [Text.Encoding]::ASCII.GetString($data) -match '280811990003') { $received++ }
        }
        Write-Host "Received $received matching terminal heartbeats."
        if ($received -lt 3) {
            $failed = $true
            Write-Warning "For relay use, add $local in the server terminal menu and restart the stack. Check firewall and AP isolation. Native multicast alone does not pass this test."
        }
    } else {
        $wifiSession = Start-WmmtWifiSession "$local"
        $group = [ipaddress]'225.0.0.1'
        $socket.Client.Bind([Net.IPEndPoint]::new([ipaddress]::Any,$port))
        $socket.JoinMulticastGroup($group,$local)
        $socket.Client.SetSocketOption([Net.Sockets.SocketOptionLevel]::IP,[Net.Sockets.SocketOptionName]::MulticastInterface,$local.GetAddressBytes())
        $socket.Ttl = 1
        $target = [Net.IPEndPoint]::new($group,$port)
        $peers = @{}
        $sequence = 0
        $next = 0
        Write-Host 'Run this on ALL players together. Measuring multicast for 30 seconds...'
        while ($clock.Elapsed.TotalSeconds -lt 30) {
            if ($clock.ElapsedMilliseconds -ge $next) {
                $sequence++
                $packet = [Text.Encoding]::ASCII.GetBytes("BAYTEST1 $server $cab $sequence")
                [void]$socket.Send($packet,$packet.Length,$target)
                $next = $clock.ElapsedMilliseconds + 100
            }
            if (-not $socket.Client.Poll(20000,[Net.Sockets.SelectMode]::SelectRead)) { continue }
            $packet = $socket.Receive([ref]$remote)
            if ($remote.Address.Equals($local) -or $remote.Port -ne $port) { continue }
            if ([Text.Encoding]::ASCII.GetString($packet) -notmatch '^BAYTEST1 ([0-9.]+) ([1-4]) ([0-9]{1,3})$' -or $Matches[1] -ne "$server") { continue }
            $key = $remote.Address.ToString()
            $n = [int]$Matches[3]
            if (-not $peers.ContainsKey($key)) {
                $peers[$key] = @{ Cabinet=[int]$Matches[2]; Numbers=@{}; Last=$clock.ElapsedMilliseconds; Gap=0 }
                Write-Host "Found cabinet $($Matches[2]) at $key"
            }
            $peer = $peers[$key]
            $peer.Numbers[$n] = 1
            $peer.Gap = [Math]::Max([long]$peer.Gap, ($clock.ElapsedMilliseconds - $peer.Last))
            $peer.Last = $clock.ElapsedMilliseconds
        }
        $used = @($cab)
        foreach ($key in $peers.Keys) {
            $peer = $peers[$key]
            $stats = $peer.Numbers.Keys | Measure-Object -Minimum -Maximum
            $lost = $stats.Maximum - $stats.Minimum + 1 - $stats.Count
            Write-Host "$key cabinet $($peer.Cabinet): $($stats.Count) received, $lost missing between first and last, longest gap $($peer.Gap) ms."
            if ($peer.Cabinet -in $used) { Write-Warning 'Duplicate cabinet number. Rerun player setup.'; $failed = $true }
            $used += $peer.Cabinet
            if ($lost -gt 0 -or $peer.Gap -gt 300 -or $stats.Count -lt 50) { $failed = $true }
        }
        if (-not $peers.Count) { Write-Warning 'No other player detected.'; $failed = $true }
        if ($failed) { Write-Warning 'Repeat together. Verify different cabinet IDs, same LAN and no Wi-Fi isolation. Compare with Ethernet.' }
        Write-Host 'Compare all screens. Each must show every other player. This samples multicast, not the game itself.'
    }
} catch { Write-Warning $_.Exception.Message; $failed = $true }
finally {
    $socket.Dispose()
    if ($ruleCreated) { Remove-NetFirewallRule -Name $rule -ErrorAction Continue }
    Stop-WmmtWifiSession $wifiSession
}
[void](Read-Host 'Press Enter to close')
if ($failed) { exit 1 }
