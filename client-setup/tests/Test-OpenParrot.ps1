param([string]$Archive)
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'scripts\OpenParrot.Common.ps1')
function Assert-OpenParrot([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message } }
function Assert-Rejected([scriptblock]$Action,[string]$Pattern) {
    try { $null = & $Action } catch { if ($_.Exception.Message -match $Pattern) { return }; throw }
    throw "Expected error: $Pattern"
}
$root=Join-Path ([IO.Path]::GetTempPath()) ("Tap test [2.0] "+[guid]::NewGuid().ToString('N'))
try {
    foreach ($part in 'GameProfiles','OpenParrotWin32','backups','OpenParrotx64') { $null=[IO.Directory]::CreateDirectory((Join-Path $root $part)) }
    foreach ($part in 'TeknoParrotUi.exe','OpenParrotWin32\OpenParrot.dll','backups\OpenParrot64.dll','OpenParrotx64\bngrw.dll','bad.zip') {
        [IO.File]::WriteAllText((Join-Path $root $part),'preserve')
    }
    Assert-OpenParrot ($null -eq (Find-WmmtOpenParrot $root)) 'Unexpected backup or 32-bit match'
    Assert-Rejected { Get-WmmtOpenParrotRepair $root (Join-Path $root 'bad.zip') } 'pinned'
    $repair=Get-WmmtOpenParrotRepair $root $Archive
    Assert-OpenParrot (![IO.File]::Exists($repair.Path)) 'Preflight wrote the DLL'
    Install-WmmtOpenParrotRepair $repair
    Assert-OpenParrot ([IO.File]::ReadAllText((Join-Path $root 'OpenParrotx64\bngrw.dll')) -eq 'preserve') 'Overwrote an existing component'
    Assert-OpenParrot ((Find-WmmtOpenParrot $root).Hash -eq $repair.Hash) 'Standard path failed'
    $dir=Join-Path $root 'Components\OpenParrot\x64'
    $null=[IO.Directory]::CreateDirectory($dir)
    $renamed=Join-Path $dir 'OpenParrot.dll'
    [IO.File]::Move($repair.Path,$renamed)
    Assert-OpenParrot ((Find-WmmtOpenParrot $root).Path -eq $renamed) 'Nested path failed'
    [IO.File]::Copy($renamed,(Join-Path $root 'OpenParrot64.dll'))
    Assert-Rejected {Find-WmmtOpenParrot $root} 'Multiple compatible'
    Assert-OpenParrot ((Find-WmmtOpenParrot $root 'Components\OpenParrot\x64\OpenParrot.dll').Path -eq $renamed) 'Override failed'
    $bad=[IO.File]::ReadAllBytes($renamed)
    $pe=[BitConverter]::ToInt32($bad,60)
    $bad[$pe+4]=0x4c; $bad[$pe+5]=1
    [IO.File]::WriteAllBytes($repair.Path,$bad)
    Assert-Rejected {Find-WmmtOpenParrot $root} 'Not an x64'
    $folder = Join-Path $root 'cores\OpenParrotx64'
    $null = [IO.Directory]::CreateDirectory($folder)
    $modern = Join-Path $folder 'OpenParrot64.dll'
    [IO.File]::Copy($renamed,$modern)
    Assert-OpenParrot ((Find-WmmtOpenParrot $root).Path -eq $modern) 'UI 2 should prefer cores over obsolete root files'
    $plan=Resolve-WmmtRuntime $root (Find-WmmtOpenParrot $root) $Archive
    Assert-OpenParrot ($plan.Repair.Count -eq 3) 'Must repair missing companions in cores'
    Install-WmmtOpenParrotRepair $plan
    Assert-OpenParrot ((Resolve-WmmtRuntime $root (Find-WmmtOpenParrot $root) $Archive).Repair.Count -eq 0) 'Repair not idempotent'
    Write-Host 'PASS verified repair, preservation, standard and nested locations, ambiguous selection, override, invalid ZIP and x86 rejection.'
} finally {
    if ([IO.Directory]::Exists($root)) { Remove-Item -LiteralPath $root -Recurse -Force }
}
