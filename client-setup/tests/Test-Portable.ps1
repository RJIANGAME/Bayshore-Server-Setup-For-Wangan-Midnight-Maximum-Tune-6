$ErrorActionPreference='Stop'
$source=Split-Path $PSScriptRoot
. "$source\scripts\Install.Common.ps1"
. "$source\scripts\BayshoreProfile.ps1"
. "$source\scripts\OpenParrot.Common.ps1"
$root=Join-Path ([IO.Path]::GetTempPath()) ('Cabinet fixtures '+[guid]::NewGuid())
try {
    foreach($revision in 26,31){
        $tp=Join-Path $root "Account $revision\UI [new]"
        $game=Join-Path $root "Games $revision\Japan\wmn6r.exe"
        $backupRoot=Join-Path $tp 'journal'
        $journal=[ordered]@{}
        foreach($dir in "$tp\GameProfiles",$backupRoot){$null=[IO.Directory]::CreateDirectory($dir)}
        $stock="$tp\GameProfiles\WMMT6.xml"
        [IO.File]::WriteAllText($stock,"<GameProfile><GameProfileRevision>$revision</GameProfileRevision><ExecutableName>wmn6r.exe</ExecutableName></GameProfile>")
        [IO.File]::WriteAllText("$tp\TeknoParrotUi.exe",'fixture')
        $before=(Get-FileHash -LiteralPath $stock).Hash
        if($revision -eq 31){
            $null=[IO.Directory]::CreateDirectory("$tp\cores")
            $null=[IO.Directory]::CreateDirectory("$tp\Metadata")
            [IO.File]::WriteAllText("$tp\Metadata\WMMT6.json",'{"game_name":"WMMT6"}')
        }
        $runtime=Resolve-WmmtRuntime $tp $null "$source\assets\OpenParrotx64.zip"
        Install-WmmtOpenParrotRepair $runtime
        if([IO.File]::Exists("$tp\OpenParrot64.dll")){throw 'Duplicate root runtime'}
        $plan=Get-BayshoreProfilePlan $tp $source $game
        foreach($file in $plan.Files){Save-SetupFile $file.Path}
        Save-SetupFile $stock
        Install-BayshoreProfilePlan $plan
        [IO.File]::WriteAllText($stock,'simulated interruption')
        Undo-SetupFiles
        if([IO.File]::Exists($plan.User) -or (Get-FileHash -LiteralPath $stock).Hash -ne $before){throw 'Rollback failed'}
        Install-BayshoreProfilePlan $plan
        if($revision -eq 31){
            $bindings=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText("$tp\InputBindings\WMMT6-BayshoreLAN.json"))
            if($bindings.Count -ne 20 -or ($bindings|Where-Object ButtonName -eq Gas).RawInputButton.KeyboardKey -ne 87){throw 'TP2 keyboard binding mismatch'}
        }
        Set-WmmtFullHD $plan.Xml
        if($plan.Xml.SelectNodes('//DirectInputButton').Count -ne 20 -or $plan.Xml.SelectNodes('//RawInputButton').Count -ne 20){throw 'Incomplete controls'}
        if($plan.Xml.SelectSingleNode("//JoystickButtons[ButtonName='Test Menu Up']/DirectInputButton/Button").InnerText -ne '168'){throw 'Wrong Up mapping'}
        if($plan.Xml.SelectSingleNode("//JoystickButtons[ButtonName='Test Menu Down']/RawInputButton/KeyboardKey").InnerText -ne 'Down'){throw 'Wrong Down mapping'}
        $plan.Xml.SelectSingleNode('//DirectInputButton/JoystickGuid').InnerText='local-controller'
        $up=$plan.Xml.SelectSingleNode("//JoystickButtons[ButtonName='Test Menu Up']")
        $up.DirectInputButton.Button=$(if($revision -eq 26){'152'}else{'247'})
        $plan.Xml.SelectSingleNode("//JoystickButtons[ButtonName='Test Menu Down']/DirectInputButton/Button").InnerText='255'
        $up.RawInputButton.KeyboardKey='None'
        $up.RawInputButton.LegacyScanCode='105'
        Save-WmmtProfile $plan.Xml $plan.User
        [IO.File]::Delete($plan.Base)
        $newGame=Join-Path $root "Moved $revision\wmn6r.exe"
        $repair=Get-BayshoreProfilePlan $tp $source $newGame
        Install-BayshoreProfilePlan $repair
        Save-WmmtProfile $repair.Xml $repair.User
        if(!$repair.Xml.OuterXml.Contains('local-controller') -or $repair.Xml.GameProfile.GamePath -ne $newGame -or (Get-FileHash -LiteralPath $stock).Hash -ne $before){throw 'Reinstall changed controls, path or stock'}
        if((Get-BayshoreProfilePlan $tp $source $newGame).Files.Count){throw 'Unexpected reinstall writes'}
        . "$source\launcher\WMMT6-Client.Common.ps1"
        if($revision -eq 31){
            $side=Join-Path $tp 'Bayshore-LAN-Runtime'
            $sideFile="$side\InputBindings\WMMT6-BayshoreLAN.json"
            $null=[IO.Directory]::CreateDirectory("$side\InputBindings")
            [IO.File]::WriteAllText($sideFile,'[]')
            $summary=Sync-WmmtLanBindings $tp $side
            if($summary -notmatch 'Gas=87, Test=112' -or ![IO.File]::Exists("$sideFile.before-sync.bak")){throw "Sync failed $summary"}
            $changed=([IO.File]::ReadAllText($sideFile) -replace '"KeyboardKey":\s*87\b','"KeyboardKey": 88')
            [IO.File]::WriteAllText($sideFile,$changed)
            [IO.File]::SetLastWriteTimeUtc($sideFile,[datetime]::UtcNow.AddMinutes(2))
            if((Sync-WmmtLanBindings $tp $side) -notmatch 'Gas=88'){throw 'Newer local controls overwritten'}
        }
        $tpRoot=$tp
        $clientRoot="$tp\Client files"
        $gameExe=$newGame
        $gameRoot=Split-Path $gameExe
        $amcus="$gameRoot\AMCUS"
        $gameSettingsPath="$gameRoot\TP\setting.lua.gz"
        $preflightProfilesRoot="$tpRoot\GameProfiles"
        $launcherSourceRoot="$source\launcher"
        $maxiExe=$null
        $manualPair=$null
        $serverIp='192.0.2.5'
        $adapterIp='192.0.2.9'
        $config=[pscustomobject]@{AdapterIp=$adapterIp;ServerIp=$serverIp;RouterIp='192.0.2.1'}
        $null=[IO.Directory]::CreateDirectory($amcus)
        [IO.File]::WriteAllLines("$amcus\AMConfig.ini",@('cacfg-auth_server_url=','cacfg-auth_server_sslverify=','amdcfg-writableConfig=','dtcfg-dl_image_path='))
        $resolvedClientAssets=@{}
        foreach($name in 'bngrw.dll','setting.lua.gz','server_wangan.crt','server_wangan.key'){$resolvedClientAssets[$name]="$source\assets\$name"}
        foreach($cabinetId in 1,2,3,4){
            $journal=[ordered]@{}
            $openParrotInfo=Resolve-WmmtRuntime $tpRoot (Find-WmmtOpenParrot $tpRoot) "$source\assets\OpenParrotx64.zip"
            $installedOpenParrotPath=$openParrotInfo.Path
            $installedOpenParrotHash=$openParrotInfo.Hash
            $driveSerial=$openParrotInfo.Serial
            $lanPlan=Get-BayshoreProfilePlan $tpRoot $source $gameExe
            $configuredGameSettings=Set-WmmtCabinetSettings ([IO.File]::ReadAllBytes($resolvedClientAssets['setting.lua.gz'])) $cabinetId
            . "$source\scripts\Install-Files.ps1"
            Test-InstalledCabinet
            $saved=[xml][IO.File]::ReadAllText($lanPlan.User)
            $up=$saved.SelectSingleNode("//JoystickButtons[ButtonName='Test Menu Up']")
            if($saved.SelectSingleNode("//JoystickButtons[ButtonName='Test Menu Down']/DirectInputButton/Button").InnerText -ne '173'){throw 'Down index migration failed'}
            if($up.DirectInputButton.Button -ne '168' -or $up.RawInputButton.KeyboardKey -ne 'Up' -or !$saved.OuterXml.Contains('local-controller')){throw 'Setup arrow migration failed'}
            if($cabinetId -eq 1){
                Undo-SetupFiles
                foreach($path in $cardPath,$safeLauncherConfig,$readerPath){
                    if([IO.File]::Exists($path)){throw "Rollback left $path"}
                }
            }elseif($cabinetId -eq 2){$cardHash=(Get-FileHash -LiteralPath $cardPath).Hash}
            elseif((Get-FileHash -LiteralPath $cardPath).Hash -ne $cardHash){throw 'Card changed on reinstall'}
        }
        $migrate=Join-Path $tp 'Migration'
        $null=[IO.Directory]::CreateDirectory("$migrate\UserProfiles")
        $local=$plan.Xml.CloneNode($true)
        $local.GameProfile.ProfileName='WMMT6'
        $local.GameProfile.GameProfileRevision=[string]$revision
        $local.Save("$migrate\UserProfiles\WMMT6.xml")
        $migrated=Get-BayshoreProfilePlan $migrate $source $gameExe
        if(!$migrated.Xml.OuterXml.Contains('local-controller') -or $migrated.Public.OuterXml.Contains('local-controller')){throw 'Local migration failed'}
        Write-Host "PASS fixture $revision, deployment, rollback, partial pair recovery, controller, card and path preservation"
    }
}finally{if([IO.Directory]::Exists($root)){Remove-Item -LiteralPath $root -Recurse -Force}}
