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
$archive=Join-Path (Split-Path $PSScriptRoot -Parent) 'assets\OpenParrotx64.zip'
if([IO.File]::Exists($archive)){
    $info=Resolve-WmmtRuntime $root $info $archive
    if($info.Repair.Count){throw "Run setup to install missing components beside $($info.Path): $($info.Repair.Keys -join ', ')"}
}
if ($info) {
    Write-Host "Verified x64 OpenParrot DLL: $($info.Path)" -ForegroundColor Green
    Write-Host "SHA-256: $($info.Hash)"
    $profileFile = 'WMMT6.xml'
    $launcher = Join-Path $root 'WMMT6-Launch.json'
    if (Test-Path -LiteralPath $launcher -PathType Leaf) {
        $selected = (Get-Content -LiteralPath $launcher -Raw -Encoding UTF8 | ConvertFrom-Json).ProfileFile
        if ($selected -eq 'WMMT6-BayshoreLAN.xml') { $profileFile = $selected }
    }
    foreach ($folder in 'GameProfiles','UserProfiles') {
        $profile = Join-Path $root "$folder\$profileFile"
        if (Test-Path -LiteralPath $profile -PathType Leaf) {
            $game = ([xml][IO.File]::ReadAllText($profile)).GameProfile
            Write-Host "$folder $profileFile revision $($game.GameProfileRevision) uses $($game.EmulatorType)"
            if ($game.EmulatorType -eq 'TeknoParrot') {
                Write-Warning 'This profile selects the TeknoParrot engine. DLL detection alone does not enable Bayshore.'
            }
        }
    }
} else {
    Write-Warning 'No compatible OpenParrot x64 runtime found. Run Configure-Client.bat to repair a standard installation.'
    exit 1
}
