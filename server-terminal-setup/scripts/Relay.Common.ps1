function Get-RelayTargets([string[]]$Addresses, [string]$ServerIp) {
    foreach ($ip in ($Addresses -split '[,;\s]+' | Where-Object { $_ } | Sort-Object -Unique)) {
        $addr = $null
        if (-not [Net.IPAddress]::TryParse($ip, [ref]$addr) -or
            $addr.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or
            $addr.ToString() -cne $ip -or $ip -eq $ServerIp -or
            $addr.GetAddressBytes()[0] -in 0,127 -or $addr.GetAddressBytes()[0] -ge 224) {
            throw "Invalid cabinet IP '$ip'. Use a player PC's full LAN IPv4 address, different from $ServerIp."
        }
        $ip
    }
}

function Get-RelayProcess([string]$Root) {
    $relayId = 0
    $file = Join-Path $Root 'terminal-relay.pid'
    if (-not [int]::TryParse((Get-Content -LiteralPath $file -Raw -ErrorAction SilentlyContinue), [ref]$relayId) -or $relayId -le 0) { return }
    $info = Get-CimInstance Win32_Process -Filter "ProcessId=$relayId" -ErrorAction SilentlyContinue
    $path = Join-Path $Root 'scripts\Relay-MaxiTerminal.ps1'
    if ($info.Name -eq 'powershell.exe' -and $info.CommandLine -like '* -File *' -and
        $info.CommandLine.IndexOf('"' + $path + '"', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
        Get-Process -Id $relayId -ErrorAction SilentlyContinue
    }
}

function Test-RelayHeartbeat($Root, $Process, $Config, [int]$MaxAge = 15) {
    if (-not $Process -or $Process.HasExited) { return $false }
    try {
        $file = Get-Item -LiteralPath (Join-Path $Root 'terminal-relay.status') -ErrorAction Stop
        $age = ([datetime]::UtcNow - $file.LastWriteTimeUtc).TotalSeconds
        if ($age -lt 0 -or $age -gt $MaxAge -or $file.LastWriteTimeUtc -lt $Process.StartTime.ToUniversalTime()) { return $false }
        $expected = "$($Process.Id)|$($Config.ServerIp)|$(@($Config.TerminalRelayClientIps | Sort-Object -Unique) -join ',')"
        return [IO.File]::ReadAllText($file.FullName) -eq $expected
    } catch { return $false }
}

function Start-RelayWorker([string]$Root) {
    $path = Join-Path $Root 'scripts\Relay-MaxiTerminal.ps1'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing relay script: $path" }
    Start-Process -FilePath 'powershell.exe' -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$path`"" -WorkingDirectory $Root -WindowStyle Hidden -PassThru
}

function Test-TerminalTcp([int]$ProcessId, [string]$ServerIp) {
    $listener = Get-NetTCPConnection -State Listen -LocalPort 50765 -ErrorAction SilentlyContinue |
        Where-Object { $_.OwningProcess -eq $ProcessId -and $_.LocalAddress -in @($ServerIp,'0.0.0.0','::') } |
        Select-Object -First 1
    return [bool]$listener
}
