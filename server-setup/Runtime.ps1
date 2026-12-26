function Use-BayshoreNode([string]$Root) {
    $node = Get-Command node.exe -ErrorAction SilentlyContinue
    if ($node -and $node.Version.Major -ge 22 -and (Get-Command npm.cmd -ErrorAction SilentlyContinue) -and (Get-Command npx.cmd -ErrorAction SilentlyContinue)) { return }
    $runtime = Join-Path $Root '.runtime'
    $name = 'node-v22.24.0-win-x64'
    $folder = Join-Path $runtime $name
    if (!(Test-Path -LiteralPath (Join-Path $folder 'node.exe'))) {
        $stage = Join-Path $runtime ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $stage -Force | Out-Null
        $zip = Join-Path $stage 'node.zip'
        Write-Host 'Downloading portable Node.js for this server...'
        & curl.exe -fsSL --retry 3 --max-time 300 -o $zip "https://nodejs.org/dist/v22.24.0/$name.zip"
        if ($LASTEXITCODE -or (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne '4263b6f719b291ceec663d4416100e745429f3981e76eb97d362409e635e3366') {
            throw 'Node.js download failed verification.'
        }
        $ProgressPreference = 'SilentlyContinue'
        Expand-Archive -LiteralPath $zip -DestinationPath $stage
        [IO.Directory]::Move((Join-Path $stage $name), $folder)
        [IO.File]::Delete($zip)
        [IO.Directory]::Delete($stage)
    }
    $env:Path = "$folder;$env:Path"
}

function Get-BayshoreAddress([string]$Previous) {
    $links = @(Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4Address } |
        Sort-Object @{Expression={if ($_.IPv4DefaultGateway) {0} else {1}}}, @{Expression={$_.NetIPv4Interface.InterfaceMetric}}, InterfaceIndex)
    $ips = @($links | ForEach-Object { $_.IPv4Address.IPAddress } | Where-Object { $_ -and $_ -notmatch '^(127\.|169\.254\.)' })
    if ($Previous -and $Previous -in $ips) { return $Previous }
    if (!$ips.Count) { throw 'No active LAN IPv4 address. Connect Ethernet or Wi-Fi and retry.' }
    return $ips[0]
}
