[CmdletBinding()]
param([string]$BayshoreRoot, [string]$ServerIp, [string]$MaxiTerminalPath, [switch]$Automatic)
$ErrorActionPreference = 'Stop'
$packageRoot = Split-Path $PSScriptRoot -Parent
if (-not $BayshoreRoot) {
    $bundledRoot = Join-Path $packageRoot 'server'
    if (Test-Path -LiteralPath (Join-Path $bundledRoot 'package.json') -PathType Leaf) { $BayshoreRoot = $bundledRoot }
    elseif (Test-Path -LiteralPath (Join-Path $packageRoot 'package.json') -PathType Leaf) { $BayshoreRoot = $packageRoot }
    else { throw 'Use the complete server setup ZIP from releases; its server folder is missing.' }
}
$BayshoreRoot = [IO.Path]::GetFullPath($BayshoreRoot)
foreach ($required in 'package.json', 'scripts\Setup.ps1', 'src\index.ts') {
    if (-not (Test-Path -LiteralPath (Join-Path $BayshoreRoot $required) -PathType Leaf)) { throw "Missing server file: $required" }
}
. (Join-Path $PSScriptRoot 'Runtime.ps1')
Use-BayshoreNode $BayshoreRoot
$previous = ''
$configFile = Join-Path $BayshoreRoot 'config.json'
if (Test-Path -LiteralPath $configFile) { $previous = (Get-Content -LiteralPath $configFile -Raw | ConvertFrom-Json).serverIp }
if ($Automatic) {
    $ServerIp = Get-BayshoreAddress $previous
    Write-Host "Server LAN IPv4: $ServerIp"
}
if (-not (Get-Command node.exe -ErrorAction SilentlyContinue)) {
    throw 'Install Node.js 22 or newer LTS from https://nodejs.org, reopen setup, and try again.'
}
$nodeVersion = & node.exe --version
if ($LASTEXITCODE -ne 0 -or $nodeVersion -notmatch '^v([0-9]+)\.' -or [int]$Matches[1] -lt 22) {
    throw "Found Node.js $nodeVersion. Install Node.js 22 or newer LTS and reopen setup."
}
if (-not $ServerIp) {
    $existingConfig = Join-Path $BayshoreRoot 'config.json'
    $defaultIp = if (Test-Path -LiteralPath $existingConfig -PathType Leaf) {
        [string](Get-Content -LiteralPath $existingConfig -Raw | ConvertFrom-Json).serverIp
    } else {
        [string](Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4DefaultGateway -and $_.IPv4Address } |
            Sort-Object { $_.NetIPv4Interface.InterfaceMetric } | Select-Object -First 1).IPv4Address.IPAddress
    }
    $typedIp = (Read-Host "Server LAN IPv4 address [Enter uses $defaultIp]").Trim()
    $ServerIp = if ($typedIp) { $typedIp } else { $defaultIp }
}
$parsed = $null
if (-not [Net.IPAddress]::TryParse($ServerIp, [ref]$parsed) -or $parsed.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or
    -not (Get-NetIPAddress -AddressFamily IPv4 -IPAddress $ServerIp -ErrorAction SilentlyContinue)) {
    throw "Server address $ServerIp is not an active IPv4 address on this PC."
}
$terminalSetup = Join-Path $packageRoot 'server-terminal-setup\scripts\Configure-Server-Terminal.ps1'
if (-not (Test-Path -LiteralPath $terminalSetup -PathType Leaf)) { throw 'The server-terminal-setup folder is missing.' }
$ready = $Automatic -and $previous -eq $ServerIp
foreach ($item in '.env','.data\postgres\PG_VERSION','.runtime\pgsql\bin\pg_ctl.exe','dist\index.js','node_modules\.prisma\client\index.js') {
    if (!(Test-Path -LiteralPath (Join-Path $BayshoreRoot $item) -PathType Leaf)) { $ready = $false }
}
$marker = Join-Path $BayshoreRoot '.runtime\setup-1.8.7.txt'
$terminalFile = Join-Path $packageRoot 'server-terminal-setup\server-terminal.json'
if ($ready -and (Test-Path -LiteralPath $marker) -and ([IO.File]::ReadAllText($marker) -eq $ServerIp) -and (Test-Path -LiteralPath $terminalFile)) {
    $saved = Get-Content -LiteralPath $terminalFile -Raw | ConvertFrom-Json
    if ($saved.ServerIp -eq $ServerIp -and $saved.ApplicationRoot -eq $BayshoreRoot -and
        (Test-Path -LiteralPath $saved.MaxiTerminalPath) -and (Test-Path -LiteralPath (Join-Path $BayshoreRoot 'bin\MaxiTerminal\config.json'))) {
        Write-Host 'Reusing configured server.'
        return
    }
}
if ((Test-Path -LiteralPath (Join-Path $BayshoreRoot '.data\postgres\PG_VERSION')) -and
    !(Test-Path -LiteralPath (Join-Path $BayshoreRoot '.env'))) {
    throw 'Existing database found without .env. Restore the matching .env before starting.'
}
if (!$ready) {
    Write-Host 'Setting up PostgreSQL and Bayshore...'
    & (Join-Path $BayshoreRoot 'scripts\Setup.ps1') -ServerIp $ServerIp
}
& $terminalSetup -BayshoreRoot $BayshoreRoot -MaxiTerminalPath $MaxiTerminalPath -NonInteractive:$Automatic
& (Join-Path $BayshoreRoot 'scripts\Configure-Firewall.ps1')
[IO.File]::WriteAllText($marker, $ServerIp)
Write-Host ''
Write-Host 'Server setup completed.' -ForegroundColor Green
Write-Host "Give the player PCs this server IP: $ServerIp"
Write-Host 'Start: START-SERVER.bat'
Write-Host 'Stop: server-terminal-setup\Stop-Bayshore-And-Terminal.bat'
Write-Host 'Keep this entire folder for future use: it contains your player saves and configuration.'
