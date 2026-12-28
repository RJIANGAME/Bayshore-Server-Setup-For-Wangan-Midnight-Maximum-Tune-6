function Get-BayshoreAdb {
    $sdk=Join-Path $env:LOCALAPPDATA 'Android\Sdk'
    $folder=Join-Path $sdk 'platform-tools'
    $adb=Join-Path $folder 'adb.exe'
    if([IO.File]::Exists($adb)){return $adb}
    $installed=Get-Command adb.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if($installed){return $installed.Source}
    Write-Host 'Setting up Android Platform Tools for the USB reader...'
    $tmp=Join-Path $sdk ([guid]::NewGuid().ToString('N'))
    $null=[IO.Directory]::CreateDirectory($tmp)
    $zip=Join-Path $PSScriptRoot '..\assets\platform-tools-latest-windows.zip'
    if(![IO.File]::Exists($zip)){
        $zip=Join-Path $tmp 'platform-tools.zip'
        $url='https://dl.google.com/android/repository/platform-tools-latest-windows.zip'
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip -TimeoutSec 60
    }
    if((Get-FileHash -LiteralPath $zip).Hash -ne '89D108360A3BF2924D3BEA837239EDACCC22FD6FF5BEFD3787C4348A9FE4F09D'){
        throw 'Google archive differs from verified version 37.0.3. Install Platform Tools using Android SDK Manager.'
    }
    Expand-Archive -LiteralPath $zip -DestinationPath $tmp
    $stage=Join-Path $tmp 'platform-tools'
    foreach($file in 'adb.exe','AdbWinApi.dll','AdbWinUsbApi.dll'){
        if(![IO.File]::Exists("$stage\$file")){throw "Missing $file in Platform Tools."}
    }
    if([IO.Directory]::Exists($folder)){
        foreach($file in 'AdbWinApi.dll','AdbWinUsbApi.dll','adb.exe'){
            $target=Join-Path $folder $file
            if(![IO.File]::Exists($target)){[IO.File]::Copy("$stage\$file",$target)}
            elseif((Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath "$stage\$file").Hash){throw "Existing $target differs. Repair via Android SDK Manager."}
        }
    }else{[IO.Directory]::Move($stage,$folder)}
    return $adb
}
