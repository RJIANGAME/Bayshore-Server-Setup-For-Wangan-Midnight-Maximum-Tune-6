function Enter-SetupStage($Name,$Action){
    $script:stage=$Name
    $script:action=$Action
    Write-Host "[$Name] $Action"
}

function Save-SetupFile([string]$Path){
    $Path=[IO.Path]::GetFullPath($Path)
    if($script:journal.Contains($Path)){return}
    $copy=$null
    if([IO.File]::Exists($Path)){
        $copy=Join-Path $backupRoot ('{0:D3}_{1}' -f $script:journal.Count,[IO.Path]::GetFileName($Path))
        [IO.File]::Copy($Path,$copy)
    }
    $script:journal[$Path]=$copy
    $record=[ordered]@{Path=$Path;Backup=$copy}
    [IO.File]::AppendAllText((Join-Path $backupRoot 'files.jsonl'),(($record|ConvertTo-Json -Compress)+[Environment]::NewLine))
}

function Undo-SetupFiles {
    $paths=@($script:journal.Keys)
    [array]::Reverse($paths)
    foreach($path in $paths){
        try{
            $copy=$script:journal[$path]
            if($copy){[IO.File]::Copy($copy,$path,$true)}
            elseif([IO.File]::Exists($path)){[IO.File]::Delete($path)}
        }catch{Write-Warning "Restore $path from $backupRoot manually. $($_.Exception.Message)"}
    }
}

function Test-InstalledCabinet {
    $saved=Get-Content -LiteralPath $safeLauncherConfig -Raw -Encoding UTF8 | ConvertFrom-Json
    $doc=[xml][IO.File]::ReadAllText($profilePath)
    if($saved.ProfileFile -ne 'WMMT6-BayshoreLAN.xml' -or $doc.GameProfile.GamePath -ne $gameExe -or
       $saved.GameExecutable -ne $gameExe -or $saved.CabinetId -ne $cabinetId -or $saved.AdapterIp -ne $adapterIp){
        throw "Expected cabinet $cabinetId at $gameExe on $adapterIp. Read $($saved.CabinetId) at $($doc.GameProfile.GamePath) on $($saved.AdapterIp)."
    }
    if((Get-FileHash -LiteralPath $installedOpenParrotPath).Hash -ne $installedOpenParrotHash){throw "Runtime changed at $installedOpenParrotPath"}
    if((Get-FileHash -LiteralPath $readerPath).Hash -ne (Get-FileHash -LiteralPath $resolvedClientAssets['bngrw.dll']).Hash){throw "Reader verification failed at $readerPath"}
    if([IO.File]::ReadAllText($writablePath) -notmatch "(?m)^netID=$cabinetId\r?$" -or
       (Read-WmmtSettings ([IO.File]::ReadAllBytes($gameSettingsPath))) -notmatch "(?m)mPcbId\s*=\s*$($cabinetId-1)\b"){
        throw "Cabinet mismatch in $gameSettingsPath or $writablePath. Expected $cabinetId."
    }
    foreach($file in $safeLauncherBat,$safeLauncherScript,$safeLauncherCommon,$cardPath,$lanPlan.Base){
        if(![IO.File]::Exists($file)){throw "Missing installed file $file"}
    }
}
