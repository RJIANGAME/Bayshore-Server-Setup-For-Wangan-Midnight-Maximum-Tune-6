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
        foreach ($field in $key.ChildNodes) {
            $anchor = if ($field.LocalName -like 'BindName*') { $button.SelectSingleNode('*[starts-with(name(),"Hide")]') } else { $button.SelectSingleNode('InputMapping') }
            [void]$button.InsertBefore($Document.ImportNode($field,$true),$anchor)
        }
    }
    Write-Host "Applied WMMT6 keyboard controls for revision $revision."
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

# Build a dedicated WMMT6 entry from this player's own saved OpenParrot profile.
# Only known revision 26 is supported. Never change the stock TeknoParrot profile.
function Get-BayshoreProfilePlan([string]$Root,[string]$Client,[string]$Game) {
    $stem='WMMT6-BayshoreLAN'
    $base=Join-Path $Root "GameProfiles\$stem.xml"
    $user=Join-Path $Root "UserProfiles\$stem.xml"
    $original=Join-Path $Root 'UserProfiles\WMMT6.xml'
    if ([IO.File]::Exists($base) -xor [IO.File]::Exists($user)) {
        throw "Incomplete $stem profile pair. Preserve and move the partial profile before retrying."
    }
    $existing=[IO.File]::Exists($user)
    $candidates=if($existing){ $user } else {
        "$original.tap.bak"
        Get-ChildItem -LiteralPath (Join-Path $Client 'backups') -Filter '*_UserProfiles_WMMT6.xml' -File -Recurse -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | ForEach-Object FullName
    }
    $seed=$null
    foreach($candidate in $candidates){
        if(![IO.File]::Exists($candidate)){continue}
        try{
            $xml=[xml][IO.File]::ReadAllText($candidate)
            $p=$xml.GameProfile
            if($p.EmulatorType -ne 'OpenParrot' -or $p.EmulationProfile -ne 'NamcoWmmt5' -or
                $p.GameProfileRevision -ne '26' -or $p.ExecutableName -ne 'wmn6r.exe' -or
                $p.Is64Bit -ne 'true' -or $p.GamePath -ne $Game -or
                $p.ProfileName -ne $(if($existing){$stem}else{'WMMT6'})){continue}
            foreach($key in 'TerminalMode','TerminalEmulator','Banapass Connection','WhiteScreenFix','Windowed','RouterIP','AccessCode','Card ID'){
                if($xml.SelectNodes("/GameProfile/ConfigValues/FieldInformation[FieldName='$key']/FieldValue").Count -ne 1){throw 'Incomplete profile'}
            }
            if(!$xml.SelectSingleNode('/GameProfile/HasTwoExecutables') -or !$xml.SelectSingleNode('/GameProfile/LaunchSecondExecutableFirst')){continue}
            $seed=$xml
            break
        }catch{continue}
    }
    if(!$seed){throw "No matching WMMT6 revision 26 OpenParrot user profile for this game. Restore your own pre-update client-setup\backups folder or WMMT6.xml.tap.bak. Stock profile unchanged."}
    $seed.GameProfile.ProfileName=$stem
    $seed.GameProfile.HasTwoExecutables='false'
    $seed.GameProfile.LaunchSecondExecutableFirst='false'
    $public=$seed.CloneNode($true)
    foreach($key in 'GamePath','GamePath2','ExtraParameters','TestMenuExtraParameters'){
        $n=$public.SelectSingleNode("/GameProfile/$key")
        if($n){$n.InnerText=''}
    }
    foreach($key in 'AccessCode','Card ID','NetworkAdapterIP','CustomName','RouterIP'){
        foreach($n in $public.SelectNodes("/GameProfile/ConfigValues/FieldInformation[FieldName='$key']/FieldValue")){$n.InnerText=''}
    }
    if($existing){
        $check=([xml][IO.File]::ReadAllText($base)).GameProfile
        if($check.ProfileName -ne $stem -or $check.EmulatorType -ne 'OpenParrot' -or $check.GameProfileRevision -ne '26'){
            throw "Unexpected profile already exists at $base. No files changed."
        }
    }
    $copies=@()
    foreach($part in 'InputBindings','Metadata','GameSetup'){
        $ext=if($part -eq 'GameSetup'){'xml'}else{'json'}
        $src=Join-Path $Root "$part\WMMT6.$ext"
        $dst=Join-Path $Root "$part\$stem.$ext"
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
    if(!$existing){
        $copies+=[pscustomobject]@{Path=$base;Text=$public.OuterXml}
        $copies+=[pscustomobject]@{Path=$user;Text=$seed.OuterXml}
    }
    [pscustomobject]@{Base=$base;User=$user;Xml=$seed;Files=$copies;Original=$original}
}

function Install-BayshoreProfilePlan($Plan){
    $created=@()
    try{
        foreach($file in $Plan.Files){
            $stream=[IO.File]::Open($file.Path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
            try{
                $created+=$file.Path
                $bytes=[Text.UTF8Encoding]::new($false).GetBytes($file.Text)
                $stream.Write($bytes,0,$bytes.Length)
            }finally{$stream.Dispose()}
        }
        $tap=Join-Path $env:LOCALAPPDATA 'BayshoreTap'
        if([IO.Directory]::Exists($tap)){
            $sha=[Security.Cryptography.SHA256]::Create()
            try{
                $stores=foreach($name in $Plan.Original,$Plan.User){
                    $hash=[BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($name.ToUpperInvariant()))).Replace('-','')
                    Join-Path $tap "$hash.dat"
                }
                if([IO.File]::Exists($stores[0]) -and ![IO.File]::Exists($stores[1])){
                    [IO.File]::Copy($stores[0],$stores[1],$false)
                    Write-Host 'Copied encrypted NFC links for this Windows user. Original retained.'
                }
            }finally{$sha.Dispose()}
        }
    }catch{
        foreach($path in $created){[IO.File]::Delete($path)}
        throw
    }
}
