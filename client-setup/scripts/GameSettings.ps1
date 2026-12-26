[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
. (Join-Path $PSScriptRoot 'GameSettings.Common.ps1')

function Add-Label($Parent, $Text, $X, $Y, $Width, $Height = 26) {
    $label = [Windows.Forms.Label]::new()
    $label.Text = $Text
    $label.SetBounds($X,$Y,$Width,$Height)
    $label.AutoEllipsis = $true
    $Parent.Controls.Add($label)
    return $label
}

function Add-Button($Parent, $Text, $X, $Width) {
    $button = [Windows.Forms.Button]::new()
    $button.Text = $Text
    $button.SetBounds($X,438,$Width,36)
    $Parent.Controls.Add($button)
    return $button
}

function Show-GameSettings([string]$Folder) {
    $path = Join-Path $Folder 'TP\setting.lua.gz'
    if (-not [IO.File]::Exists($path)) { throw "No settings found. Run player option 1 first.$([Environment]::NewLine)$path" }
    $original = [IO.File]::ReadAllBytes($path)
    $text = Read-WmmtSettings $original
    $form = [Windows.Forms.Form]::new()
    try {
        $form.Text = 'Bayshore  /  WMMT6 game settings'
        $form.Font = [Drawing.Font]::new('Segoe UI',10)
        $form.AutoScaleDimensions = [Drawing.SizeF]::new(96,96)
        $form.AutoScaleMode = 'Dpi'
        $form.ClientSize = [Drawing.Size]::new(632,496)
        $form.FormBorderStyle = 'FixedDialog'
        $form.MaximizeBox = $false
        $form.StartPosition = 'CenterScreen'
        $form.BackColor = [Drawing.Color]::White
        $title = Add-Label $form 'Game settings' 24 16 580 38
        $title.Font = [Drawing.Font]::new('Segoe UI',17,[Drawing.FontStyle]::Bold)
        $summary = Get-CabinetSummary $text $Folder
        $status = Add-Label $form $summary 26 60 580
        $status.ForeColor = if ($summary -match 'matches') { [Drawing.Color]::DarkGreen } else { [Drawing.Color]::DarkRed }
        $fileLabel = Add-Label $form $path 26 89 580
        $fileLabel.ForeColor = [Drawing.Color]::DimGray
        $tip = [Windows.Forms.ToolTip]::new()
        $tip.SetToolTip($fileLabel,$path)
        $editors = @{}
        $index = 0
        foreach ($section in 'Cabinet and audio','Credits per action') {
            $x = 26 + 300 * [int]($index / 4)
            $heading = Add-Label $form $section $x 133 276
            $heading.Font = [Drawing.Font]::new('Segoe UI',11,[Drawing.FontStyle]::Bold)
            foreach ($key in @($gameFields.Keys | Select-Object -Skip $index -First 4)) {
                $spec = $gameFields[$key]
                $y = 178 + 46 * ($index % 4)
                $index++
                $null = Add-Label $form $spec[0] $x $y 190
                $match = Get-SettingMatch $text $key
                if (-not $match -or $match.Value.Length -ne 1 -or [int]$match.Value -lt $spec[1] -or [int]$match.Value -gt $spec[2]) {
                    $display = if ($match) { $match.Value + ' (fixed)' } else { 'N/A' }
                    $null = Add-Label $form $display ($x+194) $y 84
                    continue
                }
                if ($spec[2] -eq 1) {
                    $box = [Windows.Forms.ComboBox]::new()
                    $box.DropDownStyle = 'DropDownList'
                    $box.Items.AddRange([object[]]@('Off','On'))
                    $box.SelectedIndex = [int]$match.Value
                } else {
                    $box = [Windows.Forms.NumericUpDown]::new()
                    $box.Minimum = $spec[1]
                    $box.Maximum = $spec[2]
                    $box.Value = [int]$match.Value
                    $tip.SetToolTip($box,"Editor range $($spec[1]) to $($spec[2])")
                }
                $box.SetBounds(($x+194),($y-3),80,30)
                $form.Controls.Add($box)
                $editors[$key] = $box
            }
        }
        $null = Add-Label $form "Changes apply next launch. Keep pricing consistent with MaxiTerminal.`r`nRestore loads the last backup's editable values. Save to apply them.`r`nCalibration, cabinet number and card identity stay unchanged." 26 358 586 74
        $restore = Add-Button $form 'Restore backup' 26 148
        $restore.Enabled = [IO.File]::Exists("$path.bayshore.bak")
        $restore.Add_Click({
            try {
                $old = Read-WmmtSettings ([IO.File]::ReadAllBytes("$path.bayshore.bak"))
                $values = @{}
                foreach ($key in $editors.Keys) {
                    $v = Get-SettingMatch $old $key
                    if (-not $v) { throw "Backup missing $key" }
                    $values[$key] = $v.Value
                }
                $null = Edit-GameText $text $values
                foreach ($key in $values.Keys) {
                    if ($editors[$key] -is [Windows.Forms.ComboBox]) { $editors[$key].SelectedIndex = [int]$values[$key] }
                    else { $editors[$key].Value = [int]$values[$key] }
                }
            } catch { [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Cannot restore') }
        })
        $cancel = Add-Button $form 'Cancel' 360 102
        $cancel.DialogResult = 'Cancel'
        $form.CancelButton = $cancel
        $save = Add-Button $form 'Save settings' 472 134
        $save.Enabled = $editors.Count -gt 0
        $save.BackColor = [Drawing.Color]::FromArgb(15,77,145)
        $save.ForeColor = [Drawing.Color]::White
        $save.FlatStyle = 'Flat'
        $save.Add_Click({
            try {
                $changes = @{}
                foreach ($key in $editors.Keys) {
                    $box = $editors[$key]
                    $changes[$key] = if ($box -is [Windows.Forms.ComboBox]) { $box.SelectedIndex } else { [int]$box.Value }
                }
                $updated = Edit-GameText $text $changes
                if ($updated -cne $text) {
                    Save-GameText $path $original $updated
                    [void][Windows.Forms.MessageBox]::Show('Saved. Start WMMT6 to use the new settings.','Bayshore')
                }
                $form.DialogResult = 'OK'
            } catch { [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'Cannot save') }
        })
        [void]$form.ShowDialog()
    } finally {
        if ($tip) { $tip.Dispose() }
        $form.Dispose()
    }
}

try {
    Assert-GameClosed
    $folder = Get-GameFolder
    if ($folder) { Show-GameSettings $folder }
} catch {
    [void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'WMMT6 game settings')
    exit 1
}
