$ErrorActionPreference='Stop'
if(Get-Process BayshoreTap,wmn6r -ErrorAction SilentlyContinue){throw 'Close the game and Windows agent. Keep Bayshore Tap open on the phone.'}
$adb="$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
if(![IO.File]::Exists($adb)){
    $installed=Get-Command adb.exe -ErrorAction SilentlyContinue
    if(!$installed){throw "Missing Windows Android Platform Tools. Extract Google's platform-tools folder under $env:LOCALAPPDATA\Android\Sdk. Expected $adb"}
    $adb=$installed.Source
}
$state=& $adb -d get-state
if($LASTEXITCODE -ne 0 -or $state -ne 'device'){throw 'USB not ready. Connect one unlocked phone with a data cable, enable USB debugging and approve this PC.'}
$port=& $adb -d forward tcp:0 localabstract:rjiangame.bayshore.tap1
if($LASTEXITCODE -ne 0 -or $port -notmatch '^\d+$'){throw 'ADB forwarding failed.'}
try{
    $tcp=[Net.Sockets.TcpClient]::new('127.0.0.1',[int]$port)
    $tcp.ReceiveTimeout=4000
    $stream=$tcp.GetStream()
    $hello=[Text.Encoding]::ASCII.GetBytes("BAYSHORE/1"+[char]10)
    $stream.Write($hello,0,$hello.Length)
    $reader=[IO.StreamReader]::new($stream)
    if($reader.ReadLine() -ne 'READY'){throw 'No READY reply. Open Bayshore Tap on the phone and retry.'}
    Write-Host 'PASS. The phone app answered. Test disconnecting now. Start option 2 and keep Bayshore Tap open.' -ForegroundColor Green
}finally{
    if($tcp){$tcp.Dispose()}
    & $adb -d forward --remove "tcp:$port"
}
