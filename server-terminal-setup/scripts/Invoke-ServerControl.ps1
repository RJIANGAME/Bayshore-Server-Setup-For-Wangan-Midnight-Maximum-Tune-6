[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Restart','Stop','Status')][string]$Action,
    [switch]$Elevated
)
$ErrorActionPreference = 'Stop'
$principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($Elevated) { throw 'Administrator access is required. No service action was started.' }
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -Action {1} -Elevated' -f $PSCommandPath,$Action
    try {
        $child = Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -Verb RunAs -Wait -PassThru
        exit $child.ExitCode
    } catch {
        Write-Warning "Administrator approval was cancelled or unavailable. No service action was started. $($_.Exception.Message)"
        exit 1
    }
}
try {
    switch ($Action) {
        'Stop'    { & (Join-Path $PSScriptRoot 'Stop-Bayshore-And-Terminal.ps1') }
        'Restart' { & (Join-Path $PSScriptRoot 'Start-Bayshore-And-Terminal.ps1') -Restart }
        'Status'  {
            $LASTEXITCODE = 0
            & (Join-Path $PSScriptRoot 'Relay-Status.ps1')
            $result = $LASTEXITCODE
            if ($Elevated) { [void](Read-Host 'Press Enter to close') }
            exit $result
        }
    }
    exit 0
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    if ($Elevated) { [void](Read-Host 'Press Enter to close') }
    exit 1
}
