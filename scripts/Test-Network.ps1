$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'server-terminal-setup\scripts\Relay.Common.ps1')
. (Join-Path $root 'client-setup\launcher\WMMT6-Client.Common.ps1')
$ips = @(Get-RelayTargets '192.168.1.4, 192.168.1.3;192.168.1.4' '192.168.1.2')
if (($ips -join ',') -ne '192.168.1.3,192.168.1.4') { throw 'Address normalization failed' }
foreach ($bad in '127.0.0.1','192.168.1.2','1.2','::1','225.0.0.1','0.0.0.0','255.255.255.255','192.168.1.999') {
    $rejected = $false
    try { $null = Get-RelayTargets $bad '192.168.1.2' } catch { $rejected = $true }
    if (-not $rejected) { throw "Accepted $bad" }
}
if (@(Get-RelayTargets @() '192.168.1.2').Count) { throw 'Empty relay list' }
$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$null = New-Item -Path $temp -ItemType Directory
$file = Join-Path $temp 'terminal-relay.status'
try {
    $config = @{ServerIp='192.168.1.2';TerminalRelayClientIps=$ips}
    $proc = Get-Process -Id $PID
    if (Test-RelayHeartbeat $temp $proc $config) { throw 'Accepted missing status' }
    [IO.File]::WriteAllText($file,"$PID|192.168.1.2|192.168.1.3,192.168.1.4")
    if (-not (Test-RelayHeartbeat $temp $proc $config)) { throw 'Rejected current relay status' }
    $config.TerminalRelayClientIps = @($ips[0])
    if (Test-RelayHeartbeat $temp $proc $config) { throw 'Accepted changed targets' }
    $config.TerminalRelayClientIps = $ips
    [IO.File]::SetLastWriteTimeUtc($file,[datetime]::UtcNow.AddSeconds(-30))
    if (Test-RelayHeartbeat $temp $proc $config) { throw 'Accepted stale status' }
} finally {
    Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $temp
}
$lines = @(Get-WmmtHostsLines @('127.0.0.1 alias bbrouter.loc # keep','# naominet.jp','1.2.3.4 tenporouter.loc') '192.168.1.2')
if ($lines.Count -ne 6 -or $lines[0] -ne '127.0.0.1 alias # keep' -or $lines[1] -ne '# naominet.jp') { throw 'Lost unrelated hosts entries' }
if (((Get-WmmtHostsLines $lines '192.168.1.2') -join '|') -ne ($lines -join '|')) { throw 'Hosts rerun changed output' }
if ((Get-WmmtLocalIp '127.0.0.1') -ne '127.0.0.1') { throw 'Loopback route mismatch' }
Write-Host 'Passed relay addresses, freshness, targets, hosts preservation and route selection.'

. (Join-Path $PSScriptRoot '..\server-setup\Runtime.ps1')
function Get-NetIPConfiguration {
    foreach ($item in '192.168.10.1','192.168.20.1') {
        [pscustomobject]@{
            NetAdapter = @{Status='Up'}
            IPv4Address = @{IPAddress=$item}
            IPv4DefaultGateway = $item -eq '192.168.20.1'
        }
    }
}
if ((Get-BayshoreAddress '') -ne '192.168.20.1') { throw 'Expected LAN gateway preference' }
if ((Get-BayshoreAddress '192.168.10.1') -ne '192.168.10.1') { throw 'Lost previous server address' }
if ((Get-BayshoreAddress '192.168.99.1') -ne '192.168.20.1') { throw 'Kept stale server address' }
Write-Host 'Passed automatic server IPv4 selection.'
