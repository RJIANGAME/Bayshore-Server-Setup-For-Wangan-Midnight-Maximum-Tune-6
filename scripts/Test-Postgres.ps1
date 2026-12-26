$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'server\Postgres.ps1')
$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('N'))
$listener = [Net.Sockets.TcpListener]::new([ipaddress]::Loopback,0)
try {
    $listener.Start()
    $current = $listener.LocalEndpoint.Port
    $fallback = Find-BayshorePgPort $current
    if ($fallback -eq $current -or $fallback -notin (15432..15463)) { throw 'Port collision' }
    [IO.Directory]::CreateDirectory($root) | Out-Null
    $file = Join-Path $root '.env'
    [IO.File]::WriteAllText($file,"POSTGRES_URL=postgresql://bayshore:sample@127.0.0.1:$fallback/bayshore")
    if ((Get-BayshorePgPort $root) -ne $fallback) { throw 'Port read failed' }
    [IO.File]::WriteAllText($file,'POSTGRES_URL=postgresql://bayshore:sample@remote:5432/bayshore')
    $blocked = $false
    try { Get-BayshorePgPort $root } catch { $blocked = $true }
    if (!$blocked) { throw 'Accepted a remote URL' }
    Write-Host 'Passed local port collision, URL parsing and remote rejection.'
} finally {
    $listener.Stop()
    if ($file) { [IO.File]::Delete($file) }
    if ([IO.Directory]::Exists($root)) { [IO.Directory]::Delete($root) }
}
