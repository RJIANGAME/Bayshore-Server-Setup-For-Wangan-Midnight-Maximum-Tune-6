# Manage only the bundled cluster. A responding TCP port is not proof of ownership.
function Get-BayshorePgPort([string]$Root) {
    $envText = [IO.File]::ReadAllText((Join-Path $Root '.env'))
    if ($envText -notmatch '(?m)^POSTGRES_URL=postgresql://bayshore:[^@\r\n]+@127\.0\.0\.1:(\d+)/bayshore(?:\?[^\r\n]*)?\r?$') {
        throw 'Expected the bundled local Bayshore POSTGRES_URL in server\.env. No database changes made.'
    }
    $port = [int]$Matches[1]
    if ($port -lt 1 -or $port -gt 65535) { throw 'Invalid PostgreSQL port.' }
    return $port
}

function Test-BayshorePgRunning([string]$Root) {
    & (Join-Path $Root '.runtime\pgsql\bin\pg_ctl.exe') -D (Join-Path $Root '.data\postgres') status *> $null
    return $LASTEXITCODE -eq 0
}

function Find-BayshorePgPort([int]$Preferred) {
    foreach ($candidate in @($Preferred) + (15432..15463)) {
        $test = [Net.Sockets.TcpListener]::new([ipaddress]::Loopback,$candidate)
        try {
            $test.ExclusiveAddressUse = $true
            $test.Start()
            return $candidate
        } catch [Net.Sockets.SocketException] { continue }
        finally { $test.Stop() }
    }
    throw 'No available loopback port for the bundled database.'
}

function Start-BayshorePostgres([string]$Root) {
    $data = Join-Path $Root '.data\postgres'
    $bin = Join-Path $Root '.runtime\pgsql\bin'
    $envPath = Join-Path $Root '.env'
    $preferred = Get-BayshorePgPort $Root
    if (!(Test-BayshorePgRunning $Root)) {
        $port = Find-BayshorePgPort $preferred
        $log = Join-Path $Root '.data\postgres.log'
        $argsPg = 'start -D "{0}" -l "{1}" -w -o "-h 127.0.0.1 -p {2}"' -f $data,$log,$port
        $ctl = Start-Process -FilePath (Join-Path $bin 'pg_ctl.exe') -ArgumentList $argsPg -WindowStyle Hidden -PassThru
        if (!$ctl.WaitForExit(65000)) { throw "PostgreSQL startup timed out. See $log." }
        $ctl.Refresh()
        if ($ctl.ExitCode -ne 0) { throw "Bundled PostgreSQL failed to start. See $log." }
    }
    $record = [IO.File]::ReadAllLines((Join-Path $data 'postmaster.pid'))
    if ($record.Length -lt 4 -or [IO.Path]::GetFullPath($record[1]) -ine [IO.Path]::GetFullPath($data)) {
        throw 'PostgreSQL data directory does not match this installation.'
    }
    $port = [int]$record[3]
    $oldPassword = $env:PGPASSWORD
    try {
        $text = [IO.File]::ReadAllText($envPath)
        if ($text -notmatch '(?m)^POSTGRES_PASSWORD=([^\r\n]+)\r?$') { throw 'Missing POSTGRES_PASSWORD in server\.env.' }
        $env:PGPASSWORD = $Matches[1]
        $actual = & (Join-Path $bin 'psql.exe') -X -w -h 127.0.0.1 -p $port -U postgres -d postgres -Atqc 'SHOW data_directory'
        if ($LASTEXITCODE -ne 0 -or !$actual) {
            throw 'Cannot access the bundled database. Restore the .env matching this server\.data folder. No passwords were reset.'
        }
        if ([IO.Path]::GetFullPath($actual) -ine [IO.Path]::GetFullPath($data)) { throw 'PostgreSQL answered from another data directory.' }
    } finally { $env:PGPASSWORD = $oldPassword }
    if ($port -ne $preferred -or $text -notmatch "(?m)^POSTGRES_PORT=$port\r?$") {
        Write-Host "Using local PostgreSQL port $port instead of $preferred. Other installations are unchanged."
        $text = $text -replace '(?m)^(POSTGRES_URL=[^\r\n]+@127\.0\.0\.1:)\d+(?=/bayshore)',('${1}' + $port)
        if ($text -match '(?m)^POSTGRES_PORT=') {
            $text = $text -replace '(?m)^POSTGRES_PORT=[^\r\n]*',("POSTGRES_PORT=$port")
        } else { $text += "`r`nPOSTGRES_PORT=$port`r`n" }
        $temp = "$envPath.$([guid]::NewGuid()).tmp"
        [IO.File]::WriteAllText($temp,$text,[Text.UTF8Encoding]::new($false))
        [IO.File]::Replace($temp,$envPath,"$envPath.$([guid]::NewGuid()).bak")
    }
    $env:POSTGRES_URL = ([regex]::Match($text,'(?m)^POSTGRES_URL=([^\r\n]+)')).Groups[1].Value
    $env:POSTGRES_PORT = "$port"
    Write-Host "Verified bundled PostgreSQL on 127.0.0.1:$port."
    return $port
}

function Assert-BayshoreLogin([string]$Root) {
    $oldPassword = $env:PGPASSWORD
    try {
        $url = [uri]$env:POSTGRES_URL
        $env:PGPASSWORD = [uri]::UnescapeDataString($url.UserInfo.Split(':',2)[1])
        $psql = Join-Path $Root '.runtime\pgsql\bin\psql.exe'
        & $psql -X -w -h 127.0.0.1 -p $url.Port -U bayshore -d bayshore -Atqc 'SELECT 1' | Out-Null
        if ($LASTEXITCODE) { throw 'Bayshore login failed. Restore the .env matching this database.' }
    } finally { $env:PGPASSWORD = $oldPassword }
}
