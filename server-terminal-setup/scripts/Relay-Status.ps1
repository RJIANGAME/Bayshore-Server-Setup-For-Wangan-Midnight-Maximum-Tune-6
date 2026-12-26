$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Relay.Common.ps1')
$root = Split-Path $PSScriptRoot -Parent
$file = Join-Path $root 'server-terminal.json'
if (-not (Test-Path -LiteralPath $file)) { throw 'Run first installation or configure MaxiTerminal.' }
$config = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
Write-Host "Server $($config.ServerIp)   Players: $($config.TerminalRelayClientIps -join ', ')"
$terminal = Get-Process -Name MaxiTerminal -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $config.MaxiTerminalPath } | Select-Object -First 1
if (!$terminal -or !(Test-TerminalTcp $terminal.Id $config.ServerIp)) {
    Write-Warning 'E0525 risk: MaxiTerminal is not listening on TCP 50765. Check the terminal error log.'
    exit 1
}
Write-Host 'MaxiTerminal TCP 50765 is listening. Use player 3 to verify access from the LAN.'
if (-not $config.TerminalRelayEnabled) { Write-Host 'Relay is off. Use option 4 to add players.'; return }
$worker = Get-RelayProcess $root
if (Test-RelayHeartbeat $root $worker $config) {
    if ($config.AutoRelay) {
        $active = Get-Content -LiteralPath (Join-Path $root 'registered-players.status') -Raw -ErrorAction SilentlyContinue
        if (!$active) { Write-Host 'Terminal ready. Waiting for player launchers.'; return }
        Write-Host "Registered players: $active"
    }
    Write-Host 'Recent send to all configured players. Check reception on each player with option 3.' -ForegroundColor Green
} else {
    Write-Warning 'No recent confirmed send. Check IPs, MaxiTerminal and firewall before starting games.'
    Get-Content -LiteralPath (Join-Path $root 'terminal-relay.log') -Tail 5 -ErrorAction SilentlyContinue
    exit 1
}
