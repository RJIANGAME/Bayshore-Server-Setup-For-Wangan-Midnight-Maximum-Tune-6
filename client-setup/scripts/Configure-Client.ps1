[CmdletBinding()]
param([switch]$CheckOnly,[string]$FromLauncher)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Install.Common.ps1')
$journal=[ordered]@{}
$report=Join-Path ([IO.Path]::GetTempPath()) ("Bayshore-Setup-"+[guid]::NewGuid().ToString('N')+'.log')
Start-Transcript -LiteralPath $report | Out-Null
try {
Enter-SetupStage 'Environment' 'Use 64-bit Windows PowerShell 5.1 as administrator.'
if(![Environment]::Is64BitProcess -or $PSVersionTable.PSVersion -lt [version]'5.1'){throw "Unsupported PowerShell $($PSVersionTable.PSVersion), process bits $([IntPtr]::Size*8)"}
$currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
$currentPrincipal = [Security.Principal.WindowsPrincipal]::new($currentIdentity)
if (!$CheckOnly -and -not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Client setup must run as administrator. Right-click Configure-Client.bat and select Run as administrator.'
}
$clientRoot = Split-Path $PSScriptRoot -Parent
Enter-SetupStage 'Prerequisites' 'Extract the complete package and enable Windows networking tools.'
foreach($cmd in 'Get-NetIPAddress','Get-NetRoute','New-NetFirewallRule','Get-FileHash'){Get-Command $cmd -ErrorAction Stop | Out-Null}
$configPath = Join-Path $clientRoot 'client-config.json'
$assetRoot = Join-Path $clientRoot 'assets'

if (-not (Test-Path -LiteralPath $configPath)) { throw "Missing $configPath" }
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($FromLauncher) {
    if (!$CheckOnly) { throw 'FromLauncher is only supported with CheckOnly.' }
    $launch = Get-Content -LiteralPath $FromLauncher -Raw -Encoding UTF8 | ConvertFrom-Json
    $config.GamePath = $launch.GameExecutable
    $config.TeknoParrotPath = Join-Path (Split-Path $FromLauncher -Parent) 'TeknoParrotUi.exe'
    $config.ServerIp = ([uri]$launch.ServerUri).Host
    $config | Add-Member -Force -NotePropertyName CabinetId -NotePropertyValue $launch.CabinetId
}

function Require-IPv4([string]$Name, [string]$Value) {
    $parsed = $null
    if (-not [Net.IPAddress]::TryParse($Value, [ref]$parsed) -or
        $parsed.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork -or $parsed.ToString() -ne $Value) {
        throw "$Name must be a valid IPv4 address in client-config.json."
    }
}

. (Join-Path $clientRoot 'launcher\WMMT6-Client.Common.ps1')
Enter-SetupStage 'Server and cabinet' 'Use the server LAN IPv4 and a different number for each player.'
$configuredServerIp = [string]$config.ServerIp
if ([string]::IsNullOrWhiteSpace($configuredServerIp) -or $configuredServerIp -in @('PROMPT', 'SELECT', 'AUTO')) {
    do {
        $serverIp = (Read-Host 'Enter the Bayshore server IPv4 address (example: 192.168.0.25)').Trim()
        $parsedServerIp = $null
        $validServerIp = [Net.IPAddress]::TryParse($serverIp, [ref]$parsedServerIp) -and
            $parsedServerIp.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork -and $parsedServerIp.ToString() -eq $serverIp
        if (-not $validServerIp) {
            Write-Warning 'Enter a valid IPv4 address, such as 192.168.0.25.'
        }
    } while (-not $validServerIp)
} else {
    $serverIp = $configuredServerIp
}

Require-IPv4 'ServerIp' $serverIp
$adapterIp = if ($config.AdapterIp -eq 'AUTO') { Get-WmmtLocalIp $serverIp } else { [string]$config.AdapterIp }
$adapter = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $adapterIp -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $adapter -or $adapterIp -eq $serverIp) { throw "Use the separate server PC's LAN IPv4. Check the route to $serverIp and AdapterIp." }
$routerIp = if ($config.RouterIp -eq 'AUTO') {
    $gateway = Get-NetRoute -InterfaceIndex $adapter.InterfaceIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
        Sort-Object RouteMetric | Select-Object -First 1
    if (-not $gateway) { throw "No default gateway on $adapterIp. Check your LAN or set RouterIp in client-config.json." }
    [string]$gateway.NextHop
} else { [string]$config.RouterIp }
Write-Host "Player IP: $adapterIp ($($adapter.InterfaceAlias)). Give this IP to the server operator."
Require-IPv4 'AdapterIp' $adapterIp
Require-IPv4 'RouterIp' $routerIp
$config.ServerIp = $serverIp
$config.AdapterIp = $adapterIp
$config.RouterIp = $routerIp

$configuredCabinetId = if ($config.PSObject.Properties.Name -contains 'CabinetId') { [string]$config.CabinetId } else { 'PROMPT' }
if ($configuredCabinetId -notmatch '^[1-4]$') {
    do {
        $configuredCabinetId = (Read-Host 'Enter this drive cabinet number (1-4; every active cabinet must be different)').Trim()
        if ($configuredCabinetId -notmatch '^[1-4]$') {
            Write-Warning 'Cabinet number must be 1, 2, 3, or 4.'
        }
    } while ($configuredCabinetId -notmatch '^[1-4]$')
}
$cabinetId = [int]$configuredCabinetId
if ($config.PSObject.Properties.Name -contains 'CabinetId') {
    $config.CabinetId = $cabinetId
} else {
    $config | Add-Member -NotePropertyName CabinetId -NotePropertyValue $cabinetId
}

function Resolve-ExecutablePath(
    [string]$ConfiguredPath,
    [string]$Label,
    [string]$FileName,
    [string[]]$RelativeCandidates
) {
    $forceSelection = $ConfiguredPath -eq 'SELECT'
    if ($ConfiguredPath -and $ConfiguredPath -ne 'AUTO' -and -not $forceSelection) {
        $expanded = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($ConfiguredPath))
        $explicitFile = if (Test-Path -LiteralPath $expanded -PathType Container) { Join-Path $expanded $FileName } else { $expanded }
        if ((Test-Path -LiteralPath $explicitFile -PathType Leaf) -and [IO.Path]::GetFileName($explicitFile) -eq $FileName) { return $explicitFile }
        Write-Warning "$Label was not found at the configured path: $explicitFile"
    }

    $detected = @()
    if (-not $forceSelection) {
        foreach ($drive in Get-PSDrive -PSProvider FileSystem) {
            foreach ($relative in $RelativeCandidates) {
                $candidate = Join-Path $drive.Root $relative
                if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                    $detected += [IO.Path]::GetFullPath($candidate)
                }
            }
        }
    }
    $detected = @($detected | Sort-Object -Unique)
    if ($detected.Count -eq 1 -and -not $forceSelection) {
        Write-Host "Auto-detected ${Label}: $($detected[0])"
        return $detected[0]
    }
    if ($detected.Count -gt 1) {
        Write-Warning "Multiple $Label installations were found. Select the correct one:"
        $detected | ForEach-Object { Write-Host "  $_" }
    } elseif ($forceSelection) {
        Write-Host "Manual $Label selection is enabled to prevent choosing an old or unintended installation."
    }

    Add-Type -AssemblyName System.Windows.Forms
    $picker = New-Object System.Windows.Forms.OpenFileDialog
    $picker.Title = "Select $Label ($FileName)"
    $picker.Filter = "$FileName|$FileName|Executable files (*.exe)|*.exe"
    $picker.FileName = $FileName
    $picker.CheckFileExists = $true
    if ($picker.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        throw "$Label was not selected. Set its path in client-config.json and run setup again."
    }
    if ([IO.Path]::GetFileName($picker.FileName) -ine $FileName) {
        throw "Expected $FileName for $Label, but $([IO.Path]::GetFileName($picker.FileName)) was selected."
    }
    return [IO.Path]::GetFullPath($picker.FileName)
}

Enter-SetupStage 'Game' 'Choose the supported Japanese 1.03.04 wmn6r.exe.'
$gameExe = Resolve-ExecutablePath ([string]$config.GamePath) 'WMMT6 game' 'wmn6r.exe' @(
    'WMMT6\wmn6r.exe',
    'Games\WMMT6\wmn6r.exe',
    'Arcade\Games\WMMT6\wmn6r.exe',
    'WMMT6\WMMT6\Wangan Midnight Maximum Tune 6 (Namco ES3)\wmn6r.exe',
    'Games\Wangan Midnight Maximum Tune 6 (Namco ES3)\wmn6r.exe'
)
Enter-SetupStage 'TeknoParrot' 'Choose TeknoParrotUi.exe from the installed UI.'
$tpExe = Resolve-ExecutablePath ([string]$config.TeknoParrotPath) 'TeknoParrot' 'TeknoParrotUi.exe' @(
    'TeknoParrot\TeknoParrotUi.exe',
    'Games\TeknoParrot\TeknoParrotUi.exe',
    'Arcade\TeknoParrot\TeknoParrotUi.exe'
)
$maxiExe = $null
if ([string]$config.MaxiTerminalPath -ne 'DISABLED') {
    $maxiExe = Resolve-ExecutablePath ([string]$config.MaxiTerminalPath) 'MaxiTerminal' 'MaxiTerminal.exe' @(
        'MaxiTerminal\MaxiTerminal.exe',
        'Tools\MaxiTerminal\MaxiTerminal.exe',
        'Games\MaxiTerminal\MaxiTerminal.exe',
        'Arcade\Bayshore\bin\MaxiTerminal\MaxiTerminal.exe',
        'Bayshore\bin\MaxiTerminal\MaxiTerminal.exe'
    )
}
$gameRoot = Split-Path $gameExe -Parent
$tpRoot = Split-Path $tpExe -Parent
$amcus = Join-Path $gameRoot 'AMCUS'
$launcherSourceRoot = Join-Path $clientRoot 'launcher'
if (!$CheckOnly -and (Get-Process -Name 'wmn6r', 'TeknoParrotUi' -ErrorAction SilentlyContinue)) {
    throw 'Close WMMT6 and TeknoParrot before setup, so they cannot overwrite the new cabinet settings. No client files were changed.'
}

Enter-SetupStage 'Game validation' 'Restore the original game and AMCUS files.'
foreach ($required in $gameExe, $tpExe, (Join-Path $amcus 'AMAuthd.exe'), (Join-Path $amcus 'AMConfig.ini'), (Join-Path $amcus 'iauthdll.dll'), (Join-Path $amcus 'MuchaBin\muchacd.exe')) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Required client file is missing: $required" }
}
$expectedGameHashes = @('92F02199A44FA65A35AF3ED162B5CE5477CFC8B2E3A13CCC95936356680F1479')
$gameHash = (Get-FileHash -LiteralPath $gameExe -Algorithm SHA256).Hash
if ($gameHash -notin $expectedGameHashes) {
    throw "Unsupported wmn6r.exe SHA-256: $gameHash. This package supports WMMT6 1.03.04 only."
}

. (Join-Path $PSScriptRoot 'OpenParrot.Common.ps1')
Enter-SetupStage 'Runtime discovery' 'Check OpenParrot64.dll in the active UI directory.'
$openParrotInfo = Find-WmmtOpenParrot $tpRoot ([string]$config.OpenParrotPath)
Enter-SetupStage 'Runtime resolution' 'Use the verified archive from this client ZIP.'
$openParrotInfo=Resolve-WmmtRuntime $tpRoot $openParrotInfo (Join-Path $assetRoot 'OpenParrotx64.zip')
$installedOpenParrotPath = $openParrotInfo.Path
$installedOpenParrotHash = $openParrotInfo.Hash
$embeddedAuthSerial = $openParrotInfo.Serial
Write-Host "OpenParrot x64: $installedOpenParrotPath (SHA-256 $installedOpenParrotHash)"
foreach ($required in 'WMMT6-Launch.bat', 'WMMT6-Launch.ps1', 'WMMT6-Client.Common.ps1') {
    $requiredPath = Join-Path $launcherSourceRoot $required
    if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) { throw "Required safe launcher file is missing: $requiredPath" }
}

$configuredDriveSerial = if ($config.PSObject.Properties.Name -contains 'DriveSerial') { [string]$config.DriveSerial } else { 'AUTO' }
$driveSerial = if ([string]::IsNullOrWhiteSpace($configuredDriveSerial) -or $configuredDriveSerial -eq 'AUTO') { $embeddedAuthSerial } else { $configuredDriveSerial }
if ($driveSerial -notmatch '^\d{12}$') { throw 'DriveSerial must be AUTO or exactly 12 decimal digits.' }
if ($driveSerial -ne $embeddedAuthSerial) {
    throw "DriveSerial $driveSerial does not match OpenParrot's embedded AMAuth serial $embeddedAuthSerial. Use AUTO or make both values identical."
}
Write-Host "Matched OpenParrot/AMAuth serial: $driveSerial"

Enter-SetupStage 'Assets' 'Extract all verified files from the client ZIP.'
$requiredClientAssets = @(
    @{ Name = 'bngrw.dll'; Hash = 'D5810791A14D3DA64EBCC186D81DE7574FDBF67E89EBBFE225F65D941507627B'; Candidates = @((Join-Path $gameRoot 'bngrw.dll')) },
    @{ Name = 'setting.lua.gz'; Hash = '298852A70485DBBAA889739A8A360923DFE7262231AE15CCE758F56ABF8093DD'; Candidates = @((Join-Path $gameRoot 'TP\setting.lua.gz')) },
    @{ Name = 'server_wangan.crt'; Hash = 'D3A67BD19DCE52D8062EA5D83A555311B25DD675010B6E7B49D60FA42AB6E377'; Candidates = @(
        (Join-Path $gameRoot 'data_jp\network\certs\terminal-cert_v388.pem'),
        (Join-Path $gameRoot 'data_jp\network\certs\v388-ca-cert.pem')
    ) },
    @{ Name = 'server_wangan.key'; Hash = '56ABEB63F00A04D54D709253E5F0F13B35ED72D4C41262A0A40F8D8BEF557C2B'; Candidates = @((Join-Path $gameRoot 'data_jp\network\private\terminal-key_v388.pem')) }
)
$resolvedClientAssets = @{}
foreach ($asset in $requiredClientAssets) {
    $assetPath = $null
    $candidatePaths = @((Join-Path $assetRoot $asset.Name)) + @($asset.Candidates)
    $seenCandidatePaths = @{}
    foreach ($candidatePath in $candidatePaths) {
        $candidatePath = [IO.Path]::GetFullPath($candidatePath)
        if ($seenCandidatePaths.ContainsKey($candidatePath)) { continue }
        $seenCandidatePaths[$candidatePath] = $true
        if (-not (Test-Path -LiteralPath $candidatePath -PathType Leaf)) { continue }
        $candidateHash = (Get-FileHash -LiteralPath $candidatePath -Algorithm SHA256).Hash
        if ($candidateHash -eq $asset.Hash) {
            $assetPath = [IO.Path]::GetFullPath($candidatePath)
            Write-Host "Using verified $($asset.Name): $assetPath"
            break
        }
        Write-Warning "Ignoring incompatible $($asset.Name) at $candidatePath (SHA-256 $candidateHash)."
    }

    if (-not $assetPath) {
        Add-Type -AssemblyName System.Windows.Forms
        $picker = New-Object System.Windows.Forms.OpenFileDialog
        $picker.Title = "Select compatible $($asset.Name)"
        $picker.Filter = 'Compatible client files (*.dll;*.gz;*.crt;*.key;*.pem)|*.dll;*.gz;*.crt;*.key;*.pem|All files (*.*)|*.*'
        $picker.FileName = $asset.Name
        $picker.CheckFileExists = $true
        if ($picker.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
            throw "Compatible $($asset.Name) was not selected. Required SHA-256: $($asset.Hash)"
        }
        $selectedHash = (Get-FileHash -LiteralPath $picker.FileName -Algorithm SHA256).Hash
        if ($selectedHash -ne $asset.Hash) {
            throw "Selected $($asset.Name) is incompatible. Expected SHA-256 $($asset.Hash), received $selectedHash."
        }
        $assetPath = [IO.Path]::GetFullPath($picker.FileName)
        Write-Host "Using selected verified $($asset.Name): $assetPath"
    }
    $resolvedClientAssets[$asset.Name] = $assetPath
}

# Complete read-only preflight. Nothing below this block has modified the game,
# TeknoParrot, hosts file, firewall, routes, or client identity.
$preflightEncoding = [Text.Encoding]::GetEncoding(932)
$preflightAmConfigPath = Join-Path $amcus 'AMConfig.ini'
$preflightAmConfig = [IO.File]::ReadAllText($preflightAmConfigPath, $preflightEncoding)
foreach ($key in @('cacfg-auth_server_url', 'cacfg-auth_server_sslverify', 'amdcfg-writableConfig', 'dtcfg-dl_image_path')) {
    if (-not [regex]::IsMatch($preflightAmConfig, ('(?m)^' + [regex]::Escape($key) + '=.*$'))) {
        throw "AMConfig.ini lacks $key. No client files were changed."
    }
}

$preflightProfilesRoot = Join-Path $tpRoot 'GameProfiles'
if($config.ProfileName -and $config.ProfileName -notin 'AUTO','WMMT6','WMMT6.xml','WMMT6-BayshoreLAN','WMMT6-BayshoreLAN.xml'){
    throw "Unsupported profile $($config.ProfileName). Set ProfileName to AUTO for WMMT6."
}
Enter-SetupStage 'Profile discovery' 'Install the WMMT6 XML game definition through TeknoParrot.'
$stockPath=Join-Path $preflightProfilesRoot 'WMMT6.xml'
$stock=([xml][IO.File]::ReadAllText($stockPath)).GameProfile
if(($stock.ProfileName -and $stock.ProfileName -ne 'WMMT6') -or $stock.GameProfileRevision -notin '26','31' -or $stock.ExecutableName -ne 'wmn6r.exe'){
    throw "Expected WMMT6 revision 26 or 31 for wmn6r.exe at $stockPath. Found $($stock.ProfileName) revision $($stock.GameProfileRevision) for $($stock.ExecutableName)."
}
. (Join-Path $PSScriptRoot 'BayshoreProfile.ps1')
Enter-SetupStage 'User profile' 'Check the LAN template and any existing LAN profile.'
$lanPlan=Get-BayshoreProfilePlan $tpRoot $clientRoot $gameExe
Set-WmmtFullHD $lanPlan.Xml
Enter-SetupStage 'Controls' 'Use the Bayshore LAN entry for local controller configuration.'
if(!$lanPlan.Xml.SelectSingleNode('//JoystickButtons[ButtonName]/*[self::DirectInputButton or self::XInputButton or self::RawInputButton]')){
    throw "No controller or keyboard bindings generated for $($lanPlan.User). Check Keyboard.xml."
}
Write-Host 'LAN input bindings present. Edit controls in the Bayshore LAN entry.'
foreach($file in $lanPlan.Files){
    if($file.Path -eq $lanPlan.Base){$file.Text=$lanPlan.Public.OuterXml}
    if($file.Path -eq $lanPlan.User){$file.Text=$lanPlan.Xml.OuterXml}
}
Enter-SetupStage 'Identity and prerequisites' 'Check card.ini and install VC++ 2010 SP1 x64 if missing.'
$manualPath = Join-Path $gameRoot 'card.ini'
$manualPair = $null
if (Test-Path -LiteralPath "$manualPath.tap-live.bak") {
    throw 'Unfinished NFC swap. Restore the manual card before configuring this cabinet.'
}
if (Test-Path -LiteralPath $manualPath -PathType Leaf) {
    $ini = [IO.File]::ReadAllText($manualPath)
    $codes = [regex]::Matches($ini,'(?im)^[ \t]*accessCode[ \t]*=[ \t]*([0-9]{20})[ \t]*\r?$')
    $chips = [regex]::Matches($ini,'(?im)^[ \t]*chipId[ \t]*=[ \t]*([0-9a-f]{32})[ \t]*\r?$')
    if ($codes.Count -ne 1 -or $chips.Count -ne 1 -or $ini -notmatch '(?im)^\[card\][ \t]*\r?$') {
        throw 'Invalid card.ini. Restore a valid manual card before setup. No card was replaced.'
    }
    $manualPair = @{ AccessCode=$codes[0].Groups[1].Value; CardId=$chips[0].Groups[1].Value.ToUpperInvariant() }
    if ($manualPair.AccessCode -in @('30764352518498791337',('0'*20)) -or
        $manualPair.CardId -in @('7F5C9744F111111143262C3300040610',('0'*32))) {
        throw 'Placeholder card.ini detected. Move it aside before setup to recover the saved cabinet identity.'
    }
}
$preflightIdentityPath = Join-Path $clientRoot 'generated-client-identity.json'
if (Test-Path -LiteralPath $preflightIdentityPath -PathType Leaf) {
    $preflightIdentity = Get-Content -LiteralPath $preflightIdentityPath -Raw | ConvertFrom-Json
    if ([string]$preflightIdentity.AccessCode -notmatch '^\d{20}$' -or
        [string]$preflightIdentity.CardId -notmatch '^[0-9A-Fa-f]{32}$' -or
        [string]$preflightIdentity.DriveSerial -notmatch '^\d{12}$') {
        throw "Existing client identity is invalid: $preflightIdentityPath. No client files were changed."
    }
}
$iauthDll = Join-Path $amcus 'iauthdll.dll'
$msvcr100Candidates = @(
    (Join-Path $env:WINDIR 'System32\msvcr100.dll'),
    (Join-Path $amcus 'msvcr100.dll')
)
if (-not ($msvcr100Candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1)) {
    throw 'iauthdll.dll requires the Microsoft Visual C++ 2010 SP1 x64 Redistributable (MSVCR100.dll). Install vcredist_x64.exe from https://www.microsoft.com/en-us/download/details.aspx?id=26999, restart Windows, and rerun setup. No client files were changed.'
}
if (-not (Get-NetIPAddress -AddressFamily IPv4 -IPAddress $config.AdapterIp -ErrorAction SilentlyContinue | Select-Object -First 1)) {
    throw "The selected client IPv4 address is not assigned to this computer: $($config.AdapterIp). No client files were changed."
}
$gameSettingsPath = Join-Path $gameRoot 'TP\setting.lua.gz'
$gameSettingsSource = if (Test-Path -LiteralPath $gameSettingsPath -PathType Leaf) { $gameSettingsPath } else { [string]$resolvedClientAssets['setting.lua.gz'] }
$configuredGameSettings = Set-WmmtCabinetSettings ([IO.File]::ReadAllBytes($gameSettingsSource)) $cabinetId
if ($CheckOnly) {
    Write-Host 'Option 1 preflight passed. No changes applied.' -ForegroundColor Green
    return
}
Write-Host 'Complete client preflight passed. Applying configuration...' -ForegroundColor Green
. (Join-Path $PSScriptRoot 'Install-Files.ps1')
Test-InstalledCabinet

Enter-SetupStage 'Windows networking' 'Check hosts, routes and firewall permissions, then rerun setup.'
$hostsPath = Join-Path $env:WINDIR 'System32\drivers\etc\hosts'
Backup-File $hostsPath
$hosts = @(Get-WmmtHostsLines ([IO.File]::ReadAllLines($hostsPath)) $config.ServerIp)
[IO.File]::WriteAllLines($hostsPath, $hosts, [Text.UTF8Encoding]::new($false))

$null = Repair-WmmtMulticastRoute $config.AdapterIp $config.ServerIp

$firewallEntries = @(@{ Name = 'WMMT6 Cabinet'; Program = $gameExe })
if ($maxiExe) { $firewallEntries += @{ Name = 'WMMT6 MaxiTerminal'; Program = $maxiExe } }
foreach ($entry in $firewallEntries) {
    # Refresh our own rule when a user selects a different game installation.
    Get-NetFirewallRule -DisplayName $entry.Name -ErrorAction SilentlyContinue | Remove-NetFirewallRule
    New-NetFirewallRule -DisplayName $entry.Name -Direction Inbound -Action Allow -Program $entry.Program -RemoteAddress LocalSubnet -Profile Any | Out-Null
}

Enter-SetupStage 'AMAuth registration' 'Install VC++ 2010 SP1 x64 and check registry permissions.'
$regsvr32 = Join-Path $env:WINDIR 'System32\regsvr32.exe'
$regArguments = '/s "' + $iauthDll.Replace('"', '""') + '"'
$regProcess = Start-Process -FilePath $regsvr32 -ArgumentList $regArguments -WorkingDirectory $amcus `
    -WindowStyle Hidden -Wait -PassThru
if ($regProcess.ExitCode -ne 0) {
    $registeredIauthPath = $null
    $iauthClsidPath = 'Registry::HKEY_CLASSES_ROOT\CLSID\{045A5150-D2B3-4590-A38B-C1158678E1AC}\InProcServer32'
    try { $registeredIauthPath = [string](Get-Item -LiteralPath $iauthClsidPath -ErrorAction Stop).GetValue('') }
    catch { Write-Warning $_.Exception.Message }
    $compatibleRegistration = $false
    if ($registeredIauthPath -and (Test-Path -LiteralPath $registeredIauthPath -PathType Leaf)) {
        $selectedIauthHash = (Get-FileHash -LiteralPath $iauthDll -Algorithm SHA256).Hash
        $registeredIauthHash = (Get-FileHash -LiteralPath $registeredIauthPath -Algorithm SHA256).Hash
        $compatibleRegistration = $selectedIauthHash -eq $registeredIauthHash
    }
    if ($compatibleRegistration) {
        Write-Warning "iauthdll.dll re-registration returned exit code $($regProcess.ExitCode), but an identical compatible DLL is already registered at $registeredIauthPath. Continuing."
    } else {
        throw "iauthdll.dll registration failed with exit code $($regProcess.ExitCode). Install the Microsoft Visual C++ 2010 SP1 x64 Redistributable and check Windows registry permissions."
    }
}

Write-Host ''
Enter-SetupStage 'Post-install validation' 'Review installed files and rerun setup after correcting any mismatch.'
Test-InstalledCabinet
Backup-File (Join-Path $clientRoot 'player-local.json')
$local = [ordered]@{ AdapterIp = $adapterIp; ServerIp = $serverIp; CabinetId = $cabinetId; Launcher = $safeLauncherBat }
[IO.File]::WriteAllText((Join-Path $clientRoot 'player-local.json'), ($local | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
Write-Host "Cabinet $cabinetId - add $adapterIp to the server relay for Wi-Fi."
try{
    . "$PSScriptRoot\PlatformTools.ps1"
    $adb=Get-BayshoreAdb
    Write-Host "Windows USB reader ready at $adb. Approve USB debugging on your phone."
    Write-Host 'WMMT6 client configuration completed successfully.' -ForegroundColor Green
}catch{
    Write-Warning "Game configured. Phone reader unavailable. $($_.Exception.Message) Check internet access and rerun option 1."
}
Write-Host "Backups: $backupRoot"
Write-Host "Server: https://$($config.ServerIp):9002"
Write-Host "Configure controls in Wangan Midnight Maximum Tune 6 (Bayshore LAN): $profilePath"
Write-Host "Aspect-preserving borderless launcher: $safeLauncherBat"
Write-Host 'White Screen Fix and Windowed mode enabled'
Write-Host 'Borderless mode: centered 16:9 with black bars; display resolution is unchanged'
Write-Host "Client identity: $identityPath"
Write-Host "Cabinet number: $cabinetId (game mPcbId=$($cabinetId - 1), AMAuth netID=$cabinetId)"
Write-Host "Matched AMAuth serial: $driveSerial"
if (-not $maxiExe) { Write-Host 'MaxiTerminal: server-side venue service; nothing is installed on this client' }

} catch {
    $reason=$_.Exception.Message
    if($journal.Count){
        Write-Warning "Restoring tracked files. Check firewall, routes and COM registration separately. Journal: $backupRoot"
        Undo-SetupFiles
    }
    Write-Warning "[$stage] $reason Next step: $action"
    $summary=$report+'.summary.txt'
    $clean=$reason.Replace($env:USERPROFILE,'<user>') -replace '(?i)\b([0-9a-f]{32}|\d{20})\b','<redacted>'
    [IO.File]::WriteAllLines($summary,@("Stage: $stage","Failure: $clean","Action: $action"))
    Write-Host "Failure summary: $summary"
    throw
} finally {
    Write-Host "[Diagnostics] Review before sharing: $report"
    Stop-Transcript | Out-Null
}
