function Repair-LanControls([string]$Root){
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
        $changed=$false
        if(!$json){
            $card=$doc.SelectSingleNode("//FieldInformation[FieldName='Banapass Connection']/FieldValue")
            if($card -and $card.InnerText -ne '1'){$card.InnerText='1';$changed=$true}
        }
        foreach($button in $buttons){
            if($button.ButtonName -notin 'Test Menu Up','Test Menu Down'){continue}
            $key=$button.ButtonName.Split(' ')[2]
            $scan=if($key -eq 'Up'){72}else{80}
            $old=if($key -eq 'Up'){105}else{110}
            $di=$button.DirectInputButton
            $rawButton=$button.RawInputButton
            $oldDi=$di -and $di.JoystickGuid -eq '6f1d2b61-d5a0-11cf-bfc7-444553540000' -and ([int]$di.Button -in @(($old+47),(175+$scan)))
            $oldRaw=$rawButton -and $rawButton.LegacyScanCode -eq $old -and $rawButton.KeyboardKey -in 'None','0'
            if(!$oldDi -and !$oldRaw){continue}
            $changed=$true
            # DirectInput stores the key index + 47, not its extended scan code.
            if($oldDi){$button.DirectInputButton.Button=$(if($key -eq 'Up'){'168'}else{'173'})}
            if($oldRaw){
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
                if($button.$field -eq "Keyboard Button $old"){$button.$field="Keyboard Button $key"}
            }
        }
        if(!$changed){continue}
        Backup-File $path
        if($json){[IO.File]::WriteAllText("$path.$stamp.tmp",(ConvertTo-Json -InputObject $buttons -Depth 15))}
        else{$doc.Save("$path.$stamp.tmp")}
        [IO.File]::Replace("$path.$stamp.tmp",$path,"$path.$stamp.previous")
        [IO.File]::Delete("$path.$stamp.previous")
        Write-Host "Updated $path"
    }
}
}
