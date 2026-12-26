$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\scripts\GameSettings.Common.ps1')
$sample = "mPcbId = 2`r`nmGameVol  = 6  -- test`r`nmFreePlay = 1`r`nmCalibHandleCenter = 1234`r`n"
$edited = Edit-GameText $sample @{mFreePlay=0;mGameVol=3}
if ($edited -cne $sample.Replace('6  --','3  --').Replace('Play = 1','Play = 0')) { throw 'Unexpected edits' }
foreach ($bad in @(@{mGameVol=7},@{mPcbId=0},@{mFreePlay=-1},@{mBuyCardCost=1})) {
    $caught = $false
    try { $null = Edit-GameText $sample $bad } catch { $caught = $true }
    if (-not $caught) { throw 'Invalid field or value accepted' }
}
if (Get-SettingMatch ($sample + 'mGameVol = 2') 'mGameVol') { throw 'Duplicate field accepted' }
$root = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$null = New-Item -Path $root -ItemType Directory
$path = Join-Path $root 'setting.lua.gz'
try {
    $original = Compress-WmmtSettings $sample
    [IO.File]::WriteAllBytes($path,$original)
    Save-GameText $path $original $edited
    if ((Read-WmmtSettings ([IO.File]::ReadAllBytes("$path.bayshore.bak"))) -cne $sample) { throw 'Backup mismatch' }
    $caught = $false
    try { Save-GameText $path $original $sample } catch { $caught = $_.Exception.Message -like '*changed since opening*' }
    if (-not $caught) { throw 'Stale save not rejected' }
    Save-GameText $path ([IO.File]::ReadAllBytes($path)) $sample
    if ((Read-WmmtSettings ([IO.File]::ReadAllBytes("$path.bayshore.bak"))) -cne $edited) { throw 'Second backup mismatch' }
    if ((Read-WmmtSettings ([IO.File]::ReadAllBytes($path))) -cne $sample) { throw 'Restore mismatch' }
} finally {
    [IO.File]::Delete($path)
    [IO.File]::Delete("$path.bayshore.bak")
    [IO.Directory]::Delete($root)
}
Write-Host 'Passed settings edits, validation, stale save, backup and restore.'
