[CmdletBinding()]
param(
    [switch]$IncludeDatabase,
    [switch]$KeepDatabaseRunning
)

$root = Split-Path -Parent $PSScriptRoot
$pidFile = Join-Path $root '.data\bayshore.pid'
. (Join-Path $PSScriptRoot 'Process.ps1')
if (Test-Path -LiteralPath $pidFile) {
    $serverPid = 0
    if ([int]::TryParse((Get-Content -LiteralPath $pidFile -Raw), [ref]$serverPid)) {
        $server = Get-LocalBayshoreProcess $root $serverPid
        if ($server) {
            $server.Kill()
            if (!$server.WaitForExit(10000)) { throw 'Timed out stopping this Bayshore instance.' }
        } elseif (Get-Process -Id $serverPid -ErrorAction SilentlyContinue) {
            throw "PID $serverPid does not identify this folder's Bayshore process. Left it running. Run SERVER-MENU.bat as administrator. If the PID still cannot be verified, check for an older launcher."
        }
    }
    Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue
}
if ($IncludeDatabase -and -not $KeepDatabaseRunning) {
    $pgCtl = Join-Path $root '.runtime\pgsql\bin\pg_ctl.exe'
    if (Test-Path -LiteralPath $pgCtl) {
        $pgData = Join-Path $root '.data\postgres'
        & $pgCtl -D $pgData status *> $null
        if ($LASTEXITCODE -eq 0) {
            & $pgCtl -D $pgData stop -m fast
            if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL failed to stop.' }
        }
    }
}
if ($IncludeDatabase -and -not $KeepDatabaseRunning) {
    Write-Host 'Bayshore, MaxiTerminal, and PostgreSQL stopped.'
} else {
    Write-Host 'Bayshore and MaxiTerminal stopped; PostgreSQL remains available.'
}
