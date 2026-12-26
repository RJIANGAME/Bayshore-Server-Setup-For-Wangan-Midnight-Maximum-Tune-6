[CmdletBinding()]
param(
    [string]$BayshoreRoot,
    [string]$MaxiTerminalPath,
    [string[]]$TerminalRelayClientIp,
    [switch]$SkipFirewall,
    [switch]$ConfigureLan,
    [switch]$NonInteractive
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Relay.Common.ps1')
$setupRoot = Split-Path $PSScriptRoot -Parent
$expectedMaxiHash = 'DF792DE6500F1A9836439535846B12E2391024E98097DE4E7145F29027F262AF'

function Select-Folder([string]$Title) {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = [System.Windows.Forms.FolderBrowserDialog]::new()
    $picker.Description = $Title
    $picker.ShowNewFolderButton = $false
    try {
        if ($picker.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { throw 'No Bayshore server folder was selected.' }
        return [IO.Path]::GetFullPath($picker.SelectedPath)
    }
    finally { $picker.Dispose() }
}

function Select-MaxiTerminal {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = [System.Windows.Forms.OpenFileDialog]::new()
    $picker.Title = 'Select your legally obtained WMMT6 MaxiTerminal.exe'
    $picker.Filter = 'MaxiTerminal.exe|MaxiTerminal.exe'
    $picker.FileName = 'MaxiTerminal.exe'
    $picker.CheckFileExists = $true
    try {
        if ($picker.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { throw 'MaxiTerminal.exe was not selected.' }
        return [IO.Path]::GetFullPath($picker.FileName)
    }
    finally { $picker.Dispose() }
}

if (-not $BayshoreRoot) {
    $adjacentRoot = Split-Path $setupRoot -Parent
    if ((Test-Path -LiteralPath (Join-Path $adjacentRoot 'config.json') -PathType Leaf) -or
        (Test-Path -LiteralPath (Join-Path $adjacentRoot 'server\config.json') -PathType Leaf)) {
        $BayshoreRoot = $adjacentRoot
        Write-Host "Using the adjacent configured Bayshore server: $BayshoreRoot"
    } else { $BayshoreRoot = Select-Folder 'Select the Bayshore server root folder' }
}
$BayshoreRoot = [IO.Path]::GetFullPath($BayshoreRoot)

$applicationRoot = $null
if (Test-Path -LiteralPath (Join-Path $BayshoreRoot 'config.json') -PathType Leaf) {
    $applicationRoot = $BayshoreRoot
} elseif (Test-Path -LiteralPath (Join-Path $BayshoreRoot 'server\config.json') -PathType Leaf) {
    $applicationRoot = Join-Path $BayshoreRoot 'server'
} else {
    throw "The selected folder is not a configured Bayshore server: $BayshoreRoot"
}

$bayshoreConfigPath = Join-Path $applicationRoot 'config.json'
$bayshoreConfig = Get-Content -LiteralPath $bayshoreConfigPath -Raw | ConvertFrom-Json
$serverIp = [string]$bayshoreConfig.serverIp
$parsedIp = $null
if (-not [Net.IPAddress]::TryParse($serverIp, [ref]$parsedIp) -or
    $parsedIp.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or
    -not (Get-NetIPAddress -AddressFamily IPv4 -IPAddress $serverIp -ErrorAction SilentlyContinue)) {
    throw "Bayshore config.json serverIp is not assigned to this computer: $serverIp"
}

$installed = Join-Path $applicationRoot 'bin\MaxiTerminal\MaxiTerminal.exe'
if (-not $MaxiTerminalPath) {
    if (Test-Path -LiteralPath $installed -PathType Leaf) {
        $MaxiTerminalPath = $installed
        Write-Host 'Checking the existing MaxiTerminal installation.'
    } else {
        . (Join-Path $PSScriptRoot 'Install-MaxiTerminal.ps1')
        try {
            Install-MaxiTerminalDownload $installed
            $MaxiTerminalPath = $installed
        } catch {
            if ($NonInteractive) { throw }
            Write-Warning $_.Exception.Message
            Write-Host 'Check internet access and retry with server option 4. Bayshore does not need rebuilding.'
            if ((Read-Host 'Type FILE to browse for an existing MaxiTerminal.exe, or Enter to stop') -ne 'FILE') {
                throw 'Terminal setup incomplete. Run server option 4 to resume.'
            }
            $MaxiTerminalPath = Select-MaxiTerminal
        }
    }
}
$MaxiTerminalPath = [IO.Path]::GetFullPath($MaxiTerminalPath)
if ([IO.Path]::GetFileName($MaxiTerminalPath) -ine 'MaxiTerminal.exe') { throw 'The selected file must be named MaxiTerminal.exe.' }
$actualHash = (Get-FileHash -LiteralPath $MaxiTerminalPath -Algorithm SHA256).Hash
if ($actualHash -ne $expectedMaxiHash) {
    throw "Unsupported MaxiTerminal.exe SHA-256: $actualHash. Move the unsupported file aside and retry option 4. Expected the approved WMMT6 build $expectedMaxiHash."
}

$servicePort = 9002
$envPath = Join-Path $applicationRoot '.env'
if (Test-Path -LiteralPath $envPath -PathType Leaf) {
    $envText = [IO.File]::ReadAllText($envPath)
    $portMatch = [regex]::Match($envText, '(?m)^SERVICE_PORT=(\d+)\r?$')
    if ($portMatch.Success) { $servicePort = [int]$portMatch.Groups[1].Value }
}

$installedConfigPath = Join-Path $setupRoot 'server-terminal.json'
$existingInstalledConfig = if (Test-Path -LiteralPath $installedConfigPath -PathType Leaf) {
    Get-Content -LiteralPath $installedConfigPath -Raw | ConvertFrom-Json
} else { $null }
if ($PSBoundParameters.ContainsKey('TerminalRelayClientIp')) {
    $relayClientIps = @(Get-RelayTargets $TerminalRelayClientIp $serverIp)
} else {
    $previousIps = @()
    if ($existingInstalledConfig.TerminalRelayEnabled) { $previousIps = @($existingInstalledConfig.TerminalRelayClientIps) }
    $default = if ($previousIps.Count) { $previousIps -join ', ' } else { if (!$existingInstalledConfig -or $existingInstalledConfig.AutoRelay) { 'AUTO' } else { 'OFF' } }
    if (!$NonInteractive) { Write-Host "Server: $serverIp. Choose AUTO or enter player IPv4 addresses." }
    while ($true) {
        $answer = if ($NonInteractive) { '' } else { (Read-Host "Player IPs [Enter keeps $default, AUTO discovers, NONE disables relay]").Trim() }
        try {
            $relayClientIps = @()
            if ($answer -notin 'NONE','AUTO') {
                if ($answer) { $relayClientIps = @(Get-RelayTargets $answer $serverIp) }
                else { $relayClientIps = @(Get-RelayTargets $previousIps $serverIp) }
                if ($answer -and -not $relayClientIps.Count) { throw 'Enter player addresses or NONE.' }
            }
            break
        } catch { if ($NonInteractive) { throw }; Write-Warning $_.Exception.Message }
    }
}

$autoRelay = !$existingInstalledConfig -or [bool]$existingInstalledConfig.AutoRelay
if ($PSBoundParameters.ContainsKey('TerminalRelayClientIp')) { $autoRelay = $false }
elseif (!$NonInteractive -and $answer) { $autoRelay = $answer -eq 'AUTO' }

$terminalRoot = Join-Path $applicationRoot 'bin\MaxiTerminal'
$terminalExe = Join-Path $terminalRoot 'MaxiTerminal.exe'
New-Item -ItemType Directory -Force -Path $terminalRoot | Out-Null
if ([IO.Path]::GetFullPath($MaxiTerminalPath) -ine [IO.Path]::GetFullPath($terminalExe)) {
    Copy-Item -LiteralPath $MaxiTerminalPath -Destination $terminalExe -Force
}

$terminalConfig = [ordered]@{
    adapter = $serverIp
    online_mode = '1'
    server_uri = "https://${serverIp}:$servicePort"
    software_revision = '10304'
    event_mode = '0'
    event_mode_count = '4'
    event_double = '0'
    event_2on2 = '0'
    event_serial = '0000000000'
    freeplay = '0'
    version = '100'
    feature_year = '2018'
    feature_month = '12'
    feature_pluses = '0'
    feature_release_at = '0'
    packet_interval = '120'
    adapter_ip = $serverIp
    coin_chute = 1
    buycard_cost = 8
    game_cost = 1
    continue_cost = 1
    fullcourse_cost = 4
}
$terminalConfigPath = Join-Path $terminalRoot 'config.json'
if ($NonInteractive -and (Test-Path -LiteralPath $terminalConfigPath -PathType Leaf)) {
    $previousSettings = Get-Content -LiteralPath $terminalConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($property in $previousSettings.PSObject.Properties) {
        if ($property.Name -notin 'adapter','adapter_ip','server_uri') {
            $terminalConfig[$property.Name] = $property.Value
        }
    }
}
foreach ($existingPath in $terminalConfigPath, $installedConfigPath) {
    if (Test-Path -LiteralPath $existingPath -PathType Leaf) {
        Copy-Item -LiteralPath $existingPath -Destination "$existingPath.$(Get-Date -Format 'yyyyMMdd-HHmmss-fff').bak"
    }
}
[IO.File]::WriteAllText($terminalConfigPath, ($terminalConfig | ConvertTo-Json), [Text.UTF8Encoding]::new($false))

$installedConfig = [ordered]@{
    BayshoreRoot = $BayshoreRoot
    ApplicationRoot = $applicationRoot
    ServerIp = $serverIp
    ServicePort = $servicePort
    MaxiTerminalPath = $terminalExe
    MaxiTerminalSha256 = $expectedMaxiHash
    WatchdogEnabled = $true
    IdleRestartEnabled = $false
    IdleRestartMinutes = 60
    HealthCheckSeconds = 10
    HealthFailureThreshold = 3
    AutoRelay = $autoRelay
    TerminalRelayEnabled = $autoRelay -or $relayClientIps.Count -gt 0
    TerminalRelayClientIps = $relayClientIps
}
foreach ($key in 'WatchdogEnabled','IdleRestartEnabled','IdleRestartMinutes','HealthCheckSeconds','HealthFailureThreshold') {
    if ($null -ne $existingInstalledConfig.$key) { $installedConfig[$key] = $existingInstalledConfig.$key }
}
[IO.File]::WriteAllText($installedConfigPath, ($installedConfig | ConvertTo-Json), [Text.UTF8Encoding]::new($false))

if (-not $SkipFirewall) {
    $ruleName = 'Bayshore WMMT6 MaxiTerminal UDP 50765'
    Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow -Protocol UDP -LocalPort 50765 -Program $terminalExe -RemoteAddress LocalSubnet -Profile Any | Out-Null
    # The drive connects to the terminal over TCP after UDP discovery.
    $tcpName = 'Bayshore WMMT6 MaxiTerminal TCP 50765'
    Get-NetFirewallRule -DisplayName $tcpName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName $tcpName -Direction Inbound -Action Allow -Protocol TCP -LocalAddress $serverIp -LocalPort 50765 -Program $terminalExe -RemoteAddress LocalSubnet -Profile Any | Out-Null
    Write-Host "MaxiTerminal LAN firewall configured for TCP and UDP 50765 on $serverIp."
    # The PowerShell relay shares UDP 50765 but has a different process path.
    $relayRuleName = 'Bayshore WMMT6 Terminal Relay UDP 50765'
    Get-NetFirewallRule -DisplayName $relayRuleName -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    $joinRule = 'Bayshore WMMT6 Player Registration TCP 50767'
    Get-NetFirewallRule -DisplayName $joinRule -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    if ($autoRelay) {
        New-NetFirewallRule -DisplayName $joinRule -Direction Inbound -Action Allow -Protocol TCP -LocalAddress $serverIp -LocalPort 50767 -Program (Join-Path $PSHOME 'powershell.exe') -RemoteAddress LocalSubnet -Profile Any | Out-Null
    }
    if ($installedConfig.TerminalRelayEnabled) {
        New-NetFirewallRule -DisplayName $relayRuleName -Direction Inbound -Action Allow -Protocol UDP -LocalPort 50765 `
            -Program (Join-Path $PSHOME 'powershell.exe') -RemoteAddress LocalSubnet -Profile Any | Out-Null
    }
}

if ($ConfigureLan -and -not $SkipFirewall) {
    & (Join-Path $applicationRoot 'scripts\Configure-Firewall.ps1')
}
Write-Host 'MaxiTerminal installed and verified.' -ForegroundColor Green
Write-Host "Server IP: $serverIp"
Write-Host "Game service: https://${serverIp}:$servicePort"
Write-Host "Terminal: $terminalExe"
if ($autoRelay) { Write-Host 'Automatic player registration enabled.' }
elseif ($relayClientIps.Count -gt 0) { Write-Host "Terminal unicast relay clients: $($relayClientIps -join ', ')" }
else { Write-Host 'Relay OFF. Players must receive native multicast.' }
Write-Host 'Use START-SERVER.bat for daily startup.'
