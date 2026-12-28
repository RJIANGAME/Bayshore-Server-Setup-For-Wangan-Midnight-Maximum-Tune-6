param([string]$Root)
$ErrorActionPreference='Stop'
if(Get-Process wmn6r,TeknoParrotUi -ErrorAction SilentlyContinue){throw 'Close the game and UI first.'}
if(!$Root){
    Add-Type -AssemblyName System.Windows.Forms
    $picker=New-Object Windows.Forms.OpenFileDialog
    $picker.Filter='TeknoParrot|TeknoParrotUi.exe'
    if($picker.ShowDialog() -ne 'OK'){return}
    $Root=Split-Path $picker.FileName
}
$stem='WMMT6-BayshoreLAN'
if(![IO.File]::Exists("$Root\UserProfiles\WMMT6-BayshoreLAN.xml")){throw 'Run option 1 first or choose the correct UI.'}
$stamp=[guid]::NewGuid().ToString()
foreach($dir in $Root,"$Root\Bayshore-LAN-Runtime"){
    foreach($part in 'UserProfiles','GameProfiles','InputBindings'){
        $json=$part -eq 'InputBindings'
        $ext=if($json){'json'}else{'xml'}
        $path="$dir\$part\$stem.$ext"
        if(![IO.File]::Exists($path)){continue}
        $raw=[IO.File]::ReadAllText($path)
        if($json){$buttons=ConvertFrom-Json -InputObject $raw}
        else{$doc=[xml]$raw;$buttons=$doc.SelectNodes('//JoystickButtons[ButtonName]')}
        foreach($button in $buttons){
            if($button.ButtonName -notin 'Test Menu Up','Test Menu Down'){continue}
            $key=$button.ButtonName.Split(' ')[2]
            $scan=if($key -eq 'Up'){72}else{80}
            if($button.DirectInputButton){$button.DirectInputButton.Button=[string](175+$scan)}
            if($button.RawInputButton){
                if($json){
                    $button.RawInputButton.KeyboardKey=if($key -eq 'Up'){38}else{40}
                    $button.RawInputButton.LegacyScanCode=$scan
                    $button.RawInputButton.LegacyExtended=$true
                }else{
                    $button.RawInputButton.KeyboardKey=$key
                    $button.RawInputButton.LegacyScanCode=[string]$scan
                    $button.RawInputButton.LegacyExtended='true'
                }
            }
            foreach($field in 'BindName','BindNameRi','BindNameDi'){
                if($button.$field){$button.$field="Keyboard Button $key"}
            }
        }
        if($json){[IO.File]::WriteAllText("$path.tmp",(ConvertTo-Json -InputObject $buttons -Depth 15))}
        else{$doc.Save("$path.tmp")}
        [IO.File]::Replace("$path.tmp",$path,"$path.$stamp.bak")
        Write-Host "Updated $path"
    }
}
