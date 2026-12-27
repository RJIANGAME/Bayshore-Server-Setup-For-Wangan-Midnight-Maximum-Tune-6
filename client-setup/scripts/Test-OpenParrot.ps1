param([string]$TeknoParrotPath)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'OpenParrot.Common.ps1')
$config = Get-Content -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) 'client-config.json') -Raw | ConvertFrom-Json
if (!$TeknoParrotPath) { $TeknoParrotPath = [string]$config.TeknoParrotPath }
if (!$TeknoParrotPath -or $TeknoParrotPath -in 'AUTO','SELECT') {
    Add-Type -AssemblyName System.Windows.Forms
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    $picker.Title = 'Select the installed TeknoParrot UI for a read-only check'
    $picker.Filter = 'TeknoParrot UI|TeknoParrotUi.exe|Applications|*.exe'
    if ($picker.ShowDialog() -ne 'OK') { return }
    $TeknoParrotPath = $picker.FileName
}
$location = Get-Item -LiteralPath ([Environment]::ExpandEnvironmentVariables($TeknoParrotPath))
$root = if ($location.PSIsContainer) { $location.FullName } else { $location.DirectoryName }
foreach ($part in 'TeknoParrotUi.exe','GameProfiles','UserProfiles') {
    $present = Test-Path -LiteralPath (Join-Path $root $part)
    Write-Host "$part present: $present"
}
$info = Find-WmmtOpenParrot $root ([string]$config.OpenParrotPath)
if ($info) {
    Write-Host "Compatible x64 OpenParrot: $($info.Path)" -ForegroundColor Green
    Write-Host "SHA-256: $($info.Hash)"
} else {
    Write-Warning 'No compatible OpenParrot x64 runtime found. Run Configure-Client.bat to repair a standard installation.'
    exit 1
}
