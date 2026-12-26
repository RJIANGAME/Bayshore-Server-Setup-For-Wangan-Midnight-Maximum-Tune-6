[CmdletBinding()]
param([switch]$Background)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$pgBin = Join-Path $root '.runtime\pgsql\bin'
$pgData = Join-Path $root '.data\postgres'
$dataDir = Join-Path $root '.data'
$pidFile = Join-Path $dataDir 'bayshore.pid'

if (-not (Test-Path -LiteralPath (Join-Path $root '.env'))) { throw 'Run scripts\Setup.ps1 first.' }
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null

. (Join-Path $PSScriptRoot 'Postgres.ps1')
$null = Start-BayshorePostgres $root
Assert-BayshoreLogin $root

. (Join-Path $PSScriptRoot 'Process.ps1')
$servicePort = 9002
$servicePortLine = Get-Content -LiteralPath (Join-Path $root '.env') |
    Where-Object { $_ -match '^SERVICE_PORT=(\d+)$' } |
    Select-Object -First 1
if ($servicePortLine -match '^SERVICE_PORT=(\d+)$') {
    $servicePort = [int]$Matches[1]
}
$existingListener = Get-NetTCPConnection -LocalPort $servicePort -State Listen -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($existingListener) {
    $owner = $existingListener.OwningProcess
    $running = Get-LocalBayshoreProcess $root $owner
    if (!$running) {
        $name = (Get-Process -Id $owner -ErrorAction SilentlyContinue).ProcessName
        throw "TCP $servicePort is already occupied by $name (PID $owner). Cannot verify this installation. Close other Bayshore launchers and their watchdogs or restart Windows, then run only this folder's START-SERVER.bat. The listener was left untouched."
    }
    Set-Content -LiteralPath $pidFile -Value $running.Id -Encoding ascii
    Write-Host "Reusing this folder's Bayshore process (PID $owner)."
    return
}
$entry = [IO.Path]::GetFullPath((Join-Path $root 'dist\index.js'))
if (!(Test-Path -LiteralPath $entry)) { throw 'Bayshore build missing. Run START-SERVER.bat.' }

# WMMT6/Bayshore ships a legacy certificate that current Node/OpenSSL releases
# reject at their default security level. Scope the compatibility setting to
# this process only; never expose this legacy service directly to the internet.
$process = Start-Process -FilePath (Get-Command node).Source -ArgumentList '--tls-cipher-list=DEFAULT@SECLEVEL=0', ('"' + $entry + '"') -WorkingDirectory $root -RedirectStandardOutput (Join-Path $dataDir 'bayshore.out.log') -RedirectStandardError (Join-Path $dataDir 'bayshore.err.log') -WindowStyle Hidden -PassThru
Set-Content -LiteralPath $pidFile -Value $process.Id -Encoding ascii
Start-Sleep -Seconds 2
if ($process.HasExited) {
    throw "Bayshore exited during startup. See .data\bayshore.err.log."
}
Write-Host "Bayshore started (PID $($process.Id))."
