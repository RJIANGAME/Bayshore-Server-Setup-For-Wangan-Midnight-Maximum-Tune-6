. (Join-Path $PSScriptRoot '..\launcher\WMMT6-Client.Common.ps1')

# Conservative editor limits. Unsupported stored values are displayed read-only.
$gameFields = [ordered]@{
    mFreePlay       = @('Free play',0,1)
    mForceFeedback  = @('Steering force feedback',0,1)
    mGameVol        = @('Game volume',0,6)
    mAttractVol     = @('Demo volume',0,6)
    mGameCost       = @('Start game',1,9)
    mContinueCost   = @('Continue',1,9)
    mFullCourseCost = @('Full course',1,9)
    mBuyCardCost    = @('Buy a card',1,9)
}

function Get-SettingMatch([string]$Text, [string]$Key) {
    $prefix = '(?m)^[ \t]*' + [regex]::Escape($Key) + '[ \t]*='
    if ([regex]::Matches($Text, $prefix).Count -ne 1) { return }
    $line = [regex]::Match($Text, $prefix + '[ \t]*(?<value>[0-9]+)[ \t]*(?:--[^\r\n]*)?\r?$')
    if ($line.Success) { return $line.Groups['value'] }
}

function Edit-GameText([string]$Text, [hashtable]$Changes) {
    foreach ($key in $Changes.Keys) {
        $spec = $gameFields[$key]
        $match = Get-SettingMatch $Text $key
        if (-not $spec -or -not $match) { throw "Missing, unsupported or duplicate setting: $key" }
        $value = [string]$Changes[$key]
        if ($value -cnotmatch '^[0-9]$' -or [int]$value -lt $spec[1] -or [int]$value -gt $spec[2]) {
            throw "Invalid value for $($spec[0])."
        }
        $Text = $Text.Remove($match.Index,$match.Length).Insert($match.Index,$value)
    }
    return $Text
}

function Assert-GameClosed {
    if (Get-Process -Name wmn6r,TeknoParrotUi -ErrorAction SilentlyContinue) {
        throw 'Close WMMT6 and TeknoParrot before editing settings.'
    }
}

function Save-GameText([string]$Path, [byte[]]$Original, [string]$Text) {
    Assert-GameClosed
    $bytes = Compress-WmmtSettings $Text
    $temp = "$Path.$([guid]::NewGuid()).tmp"
    $backup = "$Path.bayshore.bak"
    try {
        [IO.File]::WriteAllBytes($temp,$bytes)
        if ((Read-WmmtSettings ([IO.File]::ReadAllBytes($temp))) -cne $Text) { throw 'Failed to verify compressed settings.' }
        if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) -cne [Convert]::ToBase64String($Original)) {
            throw 'Settings changed since opening. Close the editor and reopen it.'
        }
        # Replace and back up in the same directory, without truncating the game file.
        [IO.File]::Replace($temp,$Path,$backup)
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Get-GameFolder {
    $player = Join-Path $PSScriptRoot '..\player-local.json'
    if (Test-Path -LiteralPath $player -PathType Leaf) {
        $localConfig = Get-Content -LiteralPath $player -Raw -Encoding UTF8 | ConvertFrom-Json
        $launcher = Join-Path (Split-Path $localConfig.Launcher -Parent) 'WMMT6-Launch.json'
        if (Test-Path -LiteralPath $launcher -PathType Leaf) {
            $game = (Get-Content -LiteralPath $launcher -Raw -Encoding UTF8 | ConvertFrom-Json).GameExecutable
            if ($game -and (Test-Path -LiteralPath $game -PathType Leaf)) { return Split-Path $game -Parent }
        }
    }
    $picker = [Windows.Forms.OpenFileDialog]::new()
    $picker.Title = 'Select the installed game (wmn6r.exe)'
    $picker.Filter = 'WMMT6|wmn6r.exe'
    try {
        if ($picker.ShowDialog() -eq 'OK') { return Split-Path $picker.FileName -Parent }
    } finally { $picker.Dispose() }
}

function Get-CabinetSummary([string]$Text, [string]$Folder) {
    $pcb = Get-SettingMatch $Text 'mPcbId'
    $ini = Join-Path $Folder 'AMCUS\WritableConfig.ini'
    if (-not $pcb -or $pcb.Value -notmatch '^[0-3]$') { return 'Unknown cabinet. Run player option 1.' }
    $number = [int]$pcb.Value + 1
    if (Test-Path -LiteralPath $ini -PathType Leaf) {
        $net = Get-SettingMatch ([IO.File]::ReadAllText($ini)) 'netID'
        if ($net -and $net.Value -eq "$number") { return "Cabinet $number   /   AMAuth matches. Change both with player option 1." }
    }
    return "Cabinet $number   /   AMAuth missing or different. Run player option 1."
}
