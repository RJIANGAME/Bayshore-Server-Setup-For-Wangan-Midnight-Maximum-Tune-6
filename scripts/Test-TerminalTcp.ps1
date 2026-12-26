$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\client-setup\launcher\WMMT6-Client.Common.ps1')
. (Join-Path $PSScriptRoot '..\server-terminal-setup\scripts\Relay.Common.ps1')
$listener = [Net.Sockets.TcpListener]::new([ipaddress]::Loopback,50765)
try {
    $listener.Start()
    if (!(Test-WmmtTerminalTcp '127.0.0.1')) { throw 'Client failed local connection' }
    if (!(Test-TerminalTcp $PID '127.0.0.1')) { throw 'Local TCP owner missed' }
    if (Test-TerminalTcp ($PID + 1) '127.0.0.1') { throw 'Adopted unrelated listener' }
    if (Test-TerminalTcp $PID '192.0.2.1') { throw 'Accepted loopback for LAN' }
} finally { $listener.Stop() }
if (Test-WmmtTerminalTcp '127.0.0.1' 250) { throw 'Reported a closed port reachable' }
Write-Host 'Passed TCP 50765 reachability, ownership, interface and failure checks.'
