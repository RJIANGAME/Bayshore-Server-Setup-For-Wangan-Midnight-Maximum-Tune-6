function Set-WmmtKeyboard([xml]$Document) {
    $revision = [int]$Document.GameProfile.GameProfileRevision
    $controls = [xml][IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Keyboard.xml'))
    $preset = $controls.SelectSingleNode("/Controls/Profile[@revision='$revision']")
    if (!$preset) {
        Write-Warning "Keeping existing controls for unsupported profile revision $revision."
        return
    }
    $settings = @{
        'Input API' = 'DirectInput'
        'Use Keyboard/Button For Axis' = '1'
        'Keyboard/Button Axis Wheel Sensitivity' = '20'
        'Keyboard/Button Axis Pedal Sensitivity' = '20'
    }
    foreach ($name in $settings.Keys) {
        $value = $Document.SelectSingleNode("/GameProfile/ConfigValues/FieldInformation[FieldName='$name']/FieldValue")
        if (!$value) { throw "Missing keyboard setting $name. Save the WMMT6 profile first." }
        $value.InnerText = $settings[$name]
    }
    foreach ($key in $preset.Key) {
        $button = $Document.SelectSingleNode("/GameProfile/JoystickButtons/JoystickButtons[ButtonName='$($key.action)']")
        if (!$button) { throw "Missing WMMT6 control $($key.action). Save the profile first." }
        foreach ($old in $button.SelectNodes('DirectInputButton|RawInputButton|XInputButton|BindName|BindNameDi|BindNameRi|BindNameXi')) {
            [void]$button.RemoveChild($old)
        }
        $fields=@($key.ChildNodes)
        if($revision -eq 26){
            $fields+=@($controls.SelectNodes("/Controls/Profile[@revision='31']/Key[@action='$($key.action)']/*[self::RawInputButton or self::BindNameRi]"))
        }
        foreach ($field in $fields) {
            $anchor = if ($field.LocalName -like 'BindName*') { $button.SelectSingleNode('*[starts-with(name(),"Hide")]') } else { $button.SelectSingleNode('InputMapping') }
            [void]$button.InsertBefore($Document.ImportNode($field,$true),$anchor)
        }
    }
    Write-Host "Applied WMMT6 keyboard controls for revision $revision."
}

function New-WmmtKeyboardBindings {
    # TP2 JSON uses Windows virtual key numbers and numeric mapping IDs.
    Add-Type -AssemblyName System.Windows.Forms
    $map=@{Test=0;Service=1;Coin=3;'Wheel Axis Left'=27;'Wheel Axis Right'=27;Gas=29;Brake=31;
        'Test Menu Up'=11;'Test Menu Down'=12;'Enter Switch'=5;'Gear Shift Up'=103;'Gear Shift Down'=104;
        'Perspective Switch Button'=54;'Interuption Switch Button'=53}
    foreach($i in 1..6){$map["Gear Shift $i"]=96+$i}
    $controls=[xml][IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Keyboard.xml'))
    $buttons=foreach($key in $controls.SelectNodes("/Controls/Profile[@revision='31']/Key")){
        $raw=$key.RawInputButton
        if(!$map.ContainsKey($key.action)){throw "Unknown control $($key.action) in Keyboard.xml"}
        [ordered]@{ButtonName=$key.action;InputMapping=$map[$key.action];XInputButton=$null;
            RawInputButton=[ordered]@{DevicePath='';DeviceType=2;MouseButton=0;
                KeyboardKey=[int][Enum]::Parse([Windows.Forms.Keys],$raw.KeyboardKey);
                LegacyScanCode=[int]$raw.LegacyScanCode;LegacyExtended=[bool]::Parse($raw.LegacyExtended)};
            BindName=$key.BindName;BindNameXi=$null;BindNameRi=$key.BindNameRi}
    }
    ConvertTo-Json -InputObject $buttons -Depth 6
}

function Set-WmmtFullHD([xml]$Document) {
    $values=$Document.SelectSingleNode('/GameProfile/ConfigValues')
    if(!$values){throw 'Missing game profile settings.'}
    $fields=[ordered]@{'Use Custom Resolution'='1';'Resolution Width'='1920';'Resolution Height'='1080'}
    foreach($name in $fields.Keys){
        $nodes=$values.SelectNodes("FieldInformation[CategoryName='Graphics' and FieldName='$name']")
        if($nodes.Count -gt 1){throw "Duplicate Graphics field $name"}
        if(!$nodes.Count){
            $node=$Document.CreateElement('FieldInformation')
            $node.InnerXml='<CategoryName>Graphics</CategoryName><FieldName/><FieldValue/><FieldType/><FieldMin>0</FieldMin><FieldMax>0</FieldMax><FieldStep>0</FieldStep><FieldOptions/>'
            $node.SelectSingleNode('FieldName').InnerText=$name
            $node.SelectSingleNode('FieldType').InnerText=$(if($name -eq 'Use Custom Resolution'){'Bool'}else{'Text'})
            [void]$values.AppendChild($node)
        }else{$node=$nodes[0]}
        $node.SelectSingleNode('FieldValue').InnerText=$fields[$name]
    }
}

function Save-WmmtProfile([xml]$Document,[string]$Path){
    $temp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try{
        $Document.Save($temp)
        [IO.File]::Replace($temp,$Path,$Path+'.before-1080p.bak')
    }finally{if([IO.File]::Exists($temp)){[IO.File]::Delete($temp)}}
}

# Use only the packaged schema or the selected installation's LAN profile.
function Get-BayshoreProfilePlan([string]$Root,[string]$Client,[string]$Game) {
    $stem='WMMT6-BayshoreLAN'
    $base=Join-Path $Root "GameProfiles\$stem.xml"
    $user=Join-Path $Root "UserProfiles\$stem.xml"
    $original=Join-Path $Root 'UserProfiles\WMMT6.xml'
    $template=Join-Path $Client 'scripts\WMMT6-LAN-Template.xml'
    if((Get-FileHash -LiteralPath $template).Hash -ne '98E820E653CD3827CF929F6D94AC96EC1A815C30D1522B58C1BDFACAEC8C9023'){
        throw "Unexpected LAN template at $template. Extract the complete client ZIP again."
    }
    $public=[xml][IO.File]::ReadAllText($template)
    $public.GameProfile.ProfileName=$stem
    $public.GameProfile.GameNameInternal='Wangan Midnight Maximum Tune 6 (Bayshore LAN)'
    $public.GameProfile.HasTwoExecutables='false'
    $public.GameProfile.LaunchSecondExecutableFirst='false'
    $seed=$public.CloneNode($true)
    foreach($path in $base,$user){
        if(![IO.File]::Exists($path)){continue}
        $doc=[xml][IO.File]::ReadAllText($path)
        $p=$doc.GameProfile
        if($p.ProfileName -ne $stem -or $p.EmulatorType -ne 'OpenParrot' -or $p.GameProfileRevision -ne '26' -or
           $p.EmulationProfile -ne 'NamcoWmmt5' -or $p.ExecutableName -ne 'wmn6r.exe' -or $p.Is64Bit -ne 'true'){
            throw "Expected revision 26 OpenParrot WMMT6 at $path, found $($p.EmulatorType) revision $($p.GameProfileRevision). Move the conflicting LAN entry aside and retry."
        }
        if($path -eq $user){$seed=$doc}
    }
    if(![IO.File]::Exists($user) -and [IO.File]::Exists($original)){
        $local=[xml][IO.File]::ReadAllText($original)
        if($local.GameProfile.ProfileName -eq 'WMMT6' -and $local.GameProfile.GameProfileRevision -in '26','31'){
            foreach($button in $seed.SelectNodes('//JoystickButtons[ButtonName]')){
                $mate=$local.SelectSingleNode("//JoystickButtons[ButtonName='$($button.ButtonName)']")
                if(!$mate){continue}
                foreach($field in $mate.SelectNodes('DirectInputButton|RawInputButton|XInputButton|BindName|BindNameDi|BindNameRi|BindNameXi')){
                    [void]$button.AppendChild($seed.ImportNode($field,$true))
                }
            }
            foreach($field in $seed.SelectNodes('//FieldInformation')){
                if($field.FieldName -notmatch '^(Input API|Use Keyboard/Button For Axis|Keyboard/Button Axis .+ Sensitivity)$'){continue}
                $v=$local.SelectSingleNode("//FieldInformation[FieldName='$($field.FieldName)']/FieldValue")
                if($v){$field.FieldValue=$v.InnerText}
            }
        }
    }
    foreach($key in 'GamePath','HasTwoExecutables','LaunchSecondExecutableFirst','ConfigValues','JoystickButtons'){
        if(!$seed.SelectSingleNode("/GameProfile/$key")){throw "Missing $key in $user. Restore a compatible LAN profile."}
    }
    $seed.GameProfile.SelectSingleNode('GamePath').InnerText=$Game
    $seed.GameProfile.HasTwoExecutables='false'
    $seed.GameProfile.LaunchSecondExecutableFirst='false'
    $copies=@()
    $bound=$seed.SelectSingleNode('//JoystickButtons[ButtonName]/*[self::DirectInputButton or self::XInputButton or self::RawInputButton]')
    if(!$bound){Set-WmmtKeyboard $seed; Set-WmmtKeyboard $public}
    elseif($seed.SelectSingleNode("//FieldInformation[FieldName='Input API']/FieldValue").InnerText -eq 'DirectInput' -and
           !$seed.SelectSingleNode("//DirectInputButton[JoystickGuid!='6f1d2b61-d5a0-11cf-bfc7-444553540000']|//XInputButton")){
        # A partially saved profile used to suppress the entire keyboard preset.
        $defaults=$public.CloneNode($true)
        Set-WmmtKeyboard $defaults
        foreach($action in 'Test','Gas','Brake','Wheel Axis Left','Wheel Axis Right','Enter Switch','Coin','Service'){
            $node=$seed.SelectSingleNode("//JoystickButtons[ButtonName='$action']")
            if(!$node -or $node.SelectSingleNode('DirectInputButton|RawInputButton|XInputButton')){continue}
            $replacement=$defaults.SelectSingleNode("//JoystickButtons[ButtonName='$action']")
            [void]$node.ParentNode.ReplaceChild($seed.ImportNode($replacement,$true),$node)
        }
    }
    foreach($part in 'InputBindings','Metadata','GameSetup'){
        $ext=if($part -eq 'GameSetup'){'xml'}else{'json'}
        $src=Join-Path $Root "$part\WMMT6.$ext"
        $dst=Join-Path $Root "$part\$stem.$ext"
        if($part -eq 'InputBindings' -and ![IO.File]::Exists($dst) -and (!$bound -or $seed.SelectSingleNode('//DirectInputButton[JoystickGuid="6f1d2b61-d5a0-11cf-bfc7-444553540000"]')) -and
           ([IO.Directory]::Exists((Join-Path $Root 'cores')) -or [IO.Directory]::Exists((Join-Path $Root $part)))){
            $data=New-WmmtKeyboardBindings
            if([IO.File]::Exists($src)){
                $bindings=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($src))
                if($bindings | Where-Object {$_.XInputButton -or $_.RawInputButton -or $_.DirectInputButton}){$data=[IO.File]::ReadAllText($src)}
            }
            $copies+=[pscustomobject]@{Path=$dst;Text=$data}
            continue
        }
        if([IO.File]::Exists($src) -and ![IO.File]::Exists($dst)){
            $data=[IO.File]::ReadAllText($src)
            if($part -eq 'Metadata'){
                $meta=ConvertFrom-Json -InputObject $data
                $meta.game_name='Wangan Midnight Maximum Tune 6 (Bayshore LAN)'
                $data=$meta|ConvertTo-Json -Depth 12
            }
            $copies+=[pscustomobject]@{Path=$dst;Text=$data}
        }
    }
    if(![IO.File]::Exists($base)){
        $copies+=[pscustomobject]@{Path=$base;Text=$public.OuterXml}
    }
    if(![IO.File]::Exists($user)){
        $copies+=[pscustomobject]@{Path=$user;Text=$seed.OuterXml}
    }
    [pscustomobject]@{Base=$base;User=$user;Xml=$seed;Public=$public;Files=$copies;Original=$original}
}

function Install-BayshoreProfilePlan($Plan){
    $created=@()
    try{
        foreach($file in $Plan.Files){
            $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file.Path))
            $stream=[IO.File]::Open($file.Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            try{
                $created+=$file.Path
                $bytes=[Text.UTF8Encoding]::new($false).GetBytes($file.Text)
                $stream.Write($bytes,0,$bytes.Length)
            }finally{$stream.Dispose()}
        }
    }catch{
        foreach($path in $created){[IO.File]::Delete($path)}
        throw
    }
}
