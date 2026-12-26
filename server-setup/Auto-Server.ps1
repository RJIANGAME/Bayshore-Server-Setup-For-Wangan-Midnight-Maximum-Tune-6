$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location -LiteralPath $root
$lock = [Threading.Mutex]::new($false, 'Local\Bayshore-Automatic-Setup')
try { $owned = $lock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
if (!$owned) { throw 'Server setup is already running.' }
try {
    Start-Transcript -LiteralPath (Join-Path $root 'server-start.log') -Force | Out-Null
    & (Join-Path $PSScriptRoot 'Configure-Server.ps1') -Automatic
    & (Join-Path $root 'server-terminal-setup\scripts\Start-Bayshore-And-Terminal.ps1') -Automatic
} catch {
    Write-Host "Startup failed: $($_.Exception.Message)" -ForegroundColor Red
    throw
} finally {
    $lock.ReleaseMutex()
    $lock.Dispose()
    Stop-Transcript | Out-Null
}
