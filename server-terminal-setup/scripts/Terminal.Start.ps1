function Get-TerminalPortOwners {
    foreach ($endpoint in Get-NetUDPEndpoint -LocalPort 50765 -ErrorAction SilentlyContinue) {
        $owner = Get-Process -Id $endpoint.OwningProcess -ErrorAction SilentlyContinue
        if ($owner) { "$($owner.ProcessName) PID $($owner.Id) $($owner.Path)" }
    }
}

function Start-CheckedTerminal([string]$Exe,[string]$ServerIp,[string]$Root) {
    $folder = Split-Path $Exe -Parent
    $errFile = Join-Path $Root 'maxiterminal.err.log'
    $outFile = Join-Path $Root 'maxiterminal.out.log'
    $settings = Get-Content -LiteralPath (Join-Path $folder 'config.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $nic = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $ServerIp -ErrorAction SilentlyContinue |
        Where-Object AddressState -eq 'Preferred' | Select-Object -First 1
    if (!$nic) { throw "MaxiTerminal adapter $ServerIp is unavailable. Check the LAN connection and run START-SERVER.bat." }
    if ($settings.adapter -ne $ServerIp -or $settings.adapter_ip -ne $ServerIp) {
        throw "MaxiTerminal adapter mismatch. Use SERVER-MENU.bat option 4 to configure $ServerIp."
    }
    $instances = @(Get-Process -Name MaxiTerminal -ErrorAction SilentlyContinue)
    $existing = $instances | Where-Object { $_.Path -ieq $Exe } | Select-Object -First 1
    $other = $instances | Where-Object { $_.Path -ine $Exe } | Select-Object -First 1
    if ($other) {
        throw "Another MaxiTerminal is running (PID $($other.Id), $($other.Path)). Stop the older server and watchdog or restart Windows once. No other terminal was stopped."
    }
    for ($attempt=1; $attempt -le 2; $attempt++) {
        if (!$existing) {
            $existing = Start-Process -FilePath $Exe -WorkingDirectory $folder -WindowStyle Hidden -PassThru -RedirectStandardError $errFile -RedirectStandardOutput $outFile
        }
        try { $null = $existing.Handle } catch { if (!$existing.HasExited) { throw } }
        $timer = [Diagnostics.Stopwatch]::StartNew()
        do {
            if ($existing.HasExited) {
                $existing.WaitForExit()
                $detail = (Get-Content -LiteralPath $errFile -Tail 18 -ErrorAction SilentlyContinue) -join ' '
                if (!$detail) { $detail = (Get-Content -LiteralPath $outFile -Tail 5 -ErrorAction SilentlyContinue) -join ' ' }
                $owners = @(Get-TerminalPortOwners) -join ', '
                $code = if ($null -eq $existing.ExitCode) { 'unavailable' } else { $existing.ExitCode }
                $failure = "MaxiTerminal exited with code $code. $detail UDP 50765 owners: [$owners]."
                Write-Warning $failure
                if ($attempt -eq 1 -and $detail -match 'ENETUNREACH|EHOSTUNREACH|EADDRNOTAVAIL') {
                    $route = Get-NetRoute -InterfaceIndex $nic.InterfaceIndex -DestinationPrefix '225.0.0.1/32' -ErrorAction SilentlyContinue
                    if (!$route) {
                        Write-Host "Restoring the missing multicast route on $ServerIp."
                        New-NetRoute -DestinationPrefix '225.0.0.1/32' -InterfaceIndex $nic.InterfaceIndex -NextHop '0.0.0.0' -RouteMetric 1 -PolicyStore ActiveStore -ErrorAction Stop | Out-Null
                    }
                    $existing = $null
                    Start-Sleep -Seconds 2
                    break
                }
                if ($detail -match 'EADDRINUSE|EACCES') { throw "$failure Check other terminal launchers and UDP 50765." }
                throw "$failure See $errFile."
            }
            $udp = Get-NetUDPEndpoint -LocalPort 50765 -ErrorAction SilentlyContinue |
                Where-Object OwningProcess -eq $existing.Id | Select-Object -First 1
            $tcp = $udp -and (Test-TerminalTcp $existing.Id $ServerIp)
            if ($tcp -and $timer.Elapsed.TotalSeconds -ge 2 -and !$existing.HasExited) { return $existing }
            Start-Sleep -Milliseconds 300
        } while ($timer.Elapsed.TotalSeconds -lt 15)
        if ($existing -and $udp) { throw "MaxiTerminal UDP is active but TCP 50765 is missing on $ServerIp. Check online_mode=1 and competing listeners. See $errFile." }
        if ($existing) { throw "MaxiTerminal did not bind UDP 50765. See $errFile." }
    }
}
