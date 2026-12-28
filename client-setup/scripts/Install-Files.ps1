# Dot-sourced after Configure-Client validates deployment inputs.
if(!$lanPlan -or !$configuredGameSettings -or !$openParrotInfo){throw 'Run Configure-Client.bat first.'}
$backupRoot=Join-Path $clientRoot ("backups\"+(Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$null=[IO.Directory]::CreateDirectory($backupRoot)
function Backup-File([string]$Path){Save-SetupFile $Path}
Enter-SetupStage 'Runtime installation' 'Check write permissions in TeknoParrot.'
foreach($name in $openParrotInfo.Repair.Keys){Backup-File (Join-Path (Split-Path $openParrotInfo.Path) $name)}
Install-WmmtOpenParrotRepair $openParrotInfo
Enter-SetupStage 'Profile installation' 'Close TeknoParrot and check write permissions.'
foreach($file in $lanPlan.Files){Backup-File $file.Path}
Install-BayshoreProfilePlan $lanPlan
$preflightBaseProfile=Get-Item -LiteralPath $lanPlan.Base
$preflightUserProfile=$lanPlan.User

function New-RandomDigits([int]$Count) {
    $bytes = [byte[]]::new($Count)
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return -join ($bytes | ForEach-Object { ($_ % 10).ToString() })
}

function New-RandomHex([int]$ByteCount) {
    $bytes = [byte[]]::new($ByteCount)
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return -join ($bytes | ForEach-Object { $_.ToString('X2') })
}

function Install-VerifiedAsset([string]$Name, [string]$Destination, [string]$ExpectedHash) {
    $source = [string]$resolvedClientAssets[$Name]
    if (-not $source -or -not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Resolved client asset is missing: $Name" }
    $actual = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
    if ($actual -ne $ExpectedHash) { throw "Resolved client asset hash mismatch: $Name" }
    if ([IO.Path]::GetFullPath($source) -eq [IO.Path]::GetFullPath($Destination)) {
        Write-Host "Existing destination is already verified: $Destination"
        return
    }
    Backup-File $Destination
    $null=[IO.Directory]::CreateDirectory((Split-Path $Destination -Parent))
    Copy-Item -LiteralPath $source -Destination $Destination -Force
}

Enter-SetupStage 'Game configuration' 'Close the game and check write permissions.'
$readerPath = Join-Path $gameRoot 'bngrw.dll'
$readerBackup = "$readerPath.before-banatap"
if ((Test-Path -LiteralPath $readerPath -PathType Leaf) -and
    !(Test-Path -LiteralPath $readerBackup) -and
    (Get-FileHash -LiteralPath $readerPath).Hash -eq '1B4222AA81F55E020CEDFF1A254A32F5F6F7B0CE5D67D88E71134C52F3941E74') {
    Backup-File $readerBackup
    [IO.File]::Copy($readerPath, $readerBackup, $false)
}
Install-VerifiedAsset 'bngrw.dll' $readerPath 'D5810791A14D3DA64EBCC186D81DE7574FDBF67E89EBBFE225F65D941507627B'
Write-Host 'BanaTap for WMMT6 1.03.04 installed.'
Backup-File $gameSettingsPath
$null=[IO.Directory]::CreateDirectory((Split-Path $gameSettingsPath -Parent))
[IO.File]::WriteAllBytes($gameSettingsPath, $configuredGameSettings)
Write-Host "Game Service cabinet number: $cabinetId (mPcbId=$($cabinetId - 1)); existing calibration and service settings preserved."

foreach ($target in @(
    (Join-Path $gameRoot 'data_jp\network\certs\terminal-cert_v388.pem'),
    (Join-Path $gameRoot 'data_jp\network\certs\v388-ca-cert.pem')
)) {
    Install-VerifiedAsset 'server_wangan.crt' $target 'D3A67BD19DCE52D8062EA5D83A555311B25DD675010B6E7B49D60FA42AB6E377'
}
$keyTarget = Join-Path $gameRoot 'data_jp\network\private\terminal-key_v388.pem'
Install-VerifiedAsset 'server_wangan.key' $keyTarget '56ABEB63F00A04D54D709253E5F0F13B35ED72D4C41262A0A40F8D8BEF557C2B'

$encoding = [Text.Encoding]::GetEncoding(932)
$amConfigPath = Join-Path $amcus 'AMConfig.ini'
Backup-File $amConfigPath
$amConfig = [IO.File]::ReadAllText($amConfigPath, $encoding)
$replacements = @{
    'cacfg-auth_server_url' = "https://$($config.ServerIp):10082/"
    'cacfg-auth_server_sslverify' = '0'
    'amdcfg-writableConfig' = (Join-Path $amcus 'WritableConfig.ini')
    'dtcfg-dl_image_path' = (Join-Path $amcus 'dl_image')
}
foreach ($item in $replacements.GetEnumerator()) {
    $pattern = '(?m)^' + [regex]::Escape($item.Key) + '=.*$'
    if (-not [regex]::IsMatch($amConfig, $pattern)) { throw "AMConfig.ini lacks $($item.Key)." }
    $amConfig = [regex]::Replace($amConfig, $pattern, ($item.Key + '=' + $item.Value.Replace('$','$$')))
}
[IO.File]::WriteAllText($amConfigPath, $amConfig, $encoding)

# Apply exactly the profile validated before the first write.
$gameProfilesRoot = $preflightProfilesRoot
$baseProfile = $preflightBaseProfile
$profilePath = $preflightUserProfile
if (-not (Test-Path -LiteralPath $profilePath -PathType Leaf)) { throw "TeknoParrot user profile disappeared during setup: $profilePath" }

$identityPath = Join-Path $clientRoot 'generated-client-identity.json'
$cardPath = Join-Path $gameRoot 'card.ini'
Backup-File $identityPath
$identity = $null
if (Test-Path -LiteralPath $identityPath -PathType Leaf) {
    $identity = Get-Content -LiteralPath $identityPath -Raw | ConvertFrom-Json
    if ($manualPair -and ($identity.AccessCode -ne $manualPair.AccessCode -or $identity.CardId -ne $manualPair.CardId)) {
        Backup-File $identityPath
        $identity.AccessCode = $manualPair.AccessCode
        $identity.CardId = $manualPair.CardId
        Write-Host 'Kept the manual card from card.ini and updated the saved cabinet identity.'
    }
} else {
    $accessCode = $null
    $cardId = $null
    if (Test-Path -LiteralPath $cardPath -PathType Leaf) {
        $existingCard = Get-Content -LiteralPath $cardPath -Raw
        $accessMatch = [regex]::Match($existingCard, '(?im)^\s*accessCode\s*=\s*(\d{20})\s*$')
        $cardMatch = [regex]::Match($existingCard, '(?im)^\s*chipId\s*=\s*([0-9A-F]{32})\s*$')
        if ($accessMatch.Success -and $cardMatch.Success) {
            $accessCode = $accessMatch.Groups[1].Value
            $cardId = $cardMatch.Groups[1].Value.ToUpperInvariant()
        }
    }
    if (-not $accessCode -or -not $cardId) {
        $accessCode = New-RandomDigits 20
        $cardId = New-RandomHex 16
    }
    $identity = [pscustomobject][ordered]@{
        AccessCode = $accessCode
        CardId = $cardId
        DriveSerial = $driveSerial
        CabinetId = $cabinetId
        ProfileFile = $baseProfile.Name
    }
    [IO.File]::WriteAllText($identityPath, ($identity | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
}

if ([string]$identity.AccessCode -notmatch '^\d{20}$') { throw "Invalid AccessCode in $identityPath" }
if ([string]$identity.CardId -notmatch '^[0-9A-Fa-f]{32}$') { throw "Invalid CardId in $identityPath" }
if ($identity.PSObject.Properties.Name -contains 'DriveSerial') {
    $identity.DriveSerial = $driveSerial
} else {
    $identity | Add-Member -NotePropertyName DriveSerial -NotePropertyValue $driveSerial
}
if ($identity.PSObject.Properties.Name -contains 'CabinetId') {
    $identity.CabinetId = $cabinetId
} else {
    $identity | Add-Member -NotePropertyName CabinetId -NotePropertyValue $cabinetId
}

Backup-File $cardPath
[IO.File]::WriteAllText($cardPath, "[card]`r`naccessCode=$($identity.AccessCode)`r`nchipId=$($identity.CardId.ToUpperInvariant())`r`n", [Text.UTF8Encoding]::new($false))

$writablePath = Join-Path $amcus 'WritableConfig.ini'
Backup-File $writablePath
[IO.File]::WriteAllText($writablePath, "[RuntimeConfig]`r`nmode=`r`nnetID=$cabinetId`r`nserialID=$($identity.DriveSerial)`r`n", [Text.UTF8Encoding]::new($false))

# The launcher starts AMAuth externally. Configure only the chosen OpenParrot entry.
Backup-File $profilePath
[xml]$profileXml = $lanPlan.Xml

$gamePathNode = $profileXml.SelectSingleNode('/GameProfile/GamePath')
if (-not $gamePathNode) { throw "Profile lacks GamePath: $profilePath" }
$gamePathNode.InnerText = $gameExe

foreach ($fieldName in @('HasTwoExecutables', 'LaunchSecondExecutableFirst')) {
    $node = $profileXml.SelectSingleNode("/GameProfile/$fieldName")
    if (-not $node) { throw "Profile lacks required launch field '$fieldName': $profilePath" }
    $node.InnerText = 'false'
}

function Set-TeknoParrotField([string]$Name, [string]$Value, [string]$Category = 'General') {
    $node = @($profileXml.GameProfile.ConfigValues.FieldInformation) |
        Where-Object { [string]$_.FieldName -eq $Name } |
        Select-Object -First 1
    if ($node) {
        $node.FieldValue = $Value
        return
    }

    $node = $profileXml.CreateElement('FieldInformation')
    $properties = [ordered]@{
        CategoryName = $Category
        FieldName = $Name
        FieldValue = $Value
        FieldType = 'Text'
        FieldMin = '0'
        FieldMax = '0'
        FieldStep = '0'
    }
    foreach ($item in $properties.GetEnumerator()) {
        $element = $profileXml.CreateElement($item.Key)
        $element.InnerText = [string]$item.Value
        [void]$node.AppendChild($element)
    }
    [void]$profileXml.GameProfile.ConfigValues.AppendChild($node)
}

Set-TeknoParrotField 'TerminalMode' '0'
Set-TeknoParrotField 'TerminalEmulator' '1'
Set-TeknoParrotField 'Banapass Connection' '1'
Set-TeknoParrotField 'WhiteScreenFix' '1'
Set-TeknoParrotField 'Windowed' '1'
Set-TeknoParrotField 'NetworkAdapterIP' ([string]$config.AdapterIp)
Set-TeknoParrotField 'RouterIP' ([string]$config.RouterIp) 'Network'
Set-TeknoParrotField 'AccessCode' ([string]$identity.AccessCode) 'Banapass'
Set-TeknoParrotField 'Card ID' ([string]$identity.CardId.ToUpperInvariant()) 'Banapass'

Set-WmmtFullHD $profileXml
Backup-File "$profilePath.before-1080p.bak"
Save-WmmtProfile $profileXml $profilePath
. "$PSScriptRoot\Arrows.ps1"
Repair-LanControls $tpRoot
$bindingsPath=Join-Path $tpRoot 'InputBindings\WMMT6-BayshoreLAN.json'
if([IO.File]::Exists($bindingsPath)){
    $bindings=ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($bindingsPath))
    if(!($bindings|Where-Object {$_.XInputButton -or $_.DirectInputButton -or $_.RawInputButton})){
        Backup-File $bindingsPath
        [IO.File]::WriteAllText($bindingsPath,(New-WmmtKeyboardBindings))
        Write-Host 'Restored keyboard defaults for empty LAN input bindings.'
    }
}
Write-Host 'Custom resolution configured: 1920 x 1080. Windows display mode unchanged.'

$identity.ProfileFile = $baseProfile.Name
[IO.File]::WriteAllText($identityPath, ($identity | ConvertTo-Json), [Text.UTF8Encoding]::new($false))

# Install the coordinated launcher. It starts AMAuth directly, lets TeknoParrot
# launch/inject only wmn6r.exe, then applies a centered 16:9 borderless window
# with black bars when the monitor is not 16:9. It never changes display mode.
Enter-SetupStage 'Launcher' 'Close the launcher and verify write access to the UI folder.'
$safeLauncherBat = Join-Path $tpRoot 'WMMT6-Launch.bat'
$safeLauncherScript = Join-Path $tpRoot 'WMMT6-Launch.ps1'
$safeLauncherConfig = Join-Path $tpRoot 'WMMT6-Launch.json'
$safeLauncherCommon = Join-Path $tpRoot 'WMMT6-Client.Common.ps1'
foreach ($target in $safeLauncherBat, $safeLauncherScript, $safeLauncherConfig, $safeLauncherCommon) { Backup-File $target }
Copy-Item -LiteralPath (Join-Path $launcherSourceRoot 'WMMT6-Launch.bat') -Destination $safeLauncherBat -Force
Copy-Item -LiteralPath (Join-Path $launcherSourceRoot 'WMMT6-Launch.ps1') -Destination $safeLauncherScript -Force
Copy-Item -LiteralPath (Join-Path $launcherSourceRoot 'WMMT6-Client.Common.ps1') -Destination $safeLauncherCommon -Force
$tapSource = Join-Path $clientRoot 'BayshoreTap'
if (Test-Path -LiteralPath (Join-Path $tapSource 'BayshoreTap.exe') -PathType Leaf) {
    $tapFolder = Join-Path $tpRoot 'BayshoreTap'
    $null=[IO.Directory]::CreateDirectory($tapFolder)
    foreach ($file in 'BayshoreTap.exe','BayshoreTap.apk','README.md') {
        $from = Join-Path $tapSource $file
        $to = Join-Path $tapFolder $file
        if (!(Test-Path -LiteralPath $from -PathType Leaf)) { continue }
        if ((Test-Path -LiteralPath $to) -and (Get-FileHash -LiteralPath $from).Hash -eq (Get-FileHash -LiteralPath $to).Hash) { continue }
        try {
            Backup-File $to
            Copy-Item -LiteralPath $from -Destination $to -Force -ErrorAction Stop
        } catch { Write-Warning "Close Bayshore Tap and retry the optional reader update for $file. $($_.Exception.Message)" }
    }
}
$safeLauncherSettings = [ordered]@{
    GameExecutable = $gameExe
    AuthExecutable = (Join-Path $amcus 'AMAuthd.exe')
    MuchaExecutable = (Join-Path $amcus 'MuchaBin\muchacd.exe')
    ProfileFile = $baseProfile.Name
    AdapterIp = $config.AdapterIp
    CabinetId = $cabinetId
    ServerUri = "https://$($config.ServerIp):9002"
    OpenParrotPath = $installedOpenParrotPath
    OpenParrotSha256 = $installedOpenParrotHash
    WifiSession = $true
    AspectWidth = 16
    AspectHeight = 9
}
[IO.File]::WriteAllText($safeLauncherConfig, ($safeLauncherSettings | ConvertTo-Json), [Text.UTF8Encoding]::new($false))

# Retire the old independent window/resolution helper. Borderless mode is now
# integrated into WMMT6-Launch.bat so only one launcher owns AMAuth and the game.
foreach ($obsoleteLauncher in 'WMMT6-Borderless.bat', 'WMMT6-Borderless.ps1', 'WMMT6-Borderless.json') {
    $obsoletePath = Join-Path $tpRoot $obsoleteLauncher
    if (Test-Path -LiteralPath $obsoletePath -PathType Leaf) {
        Backup-File $obsoletePath
        Remove-Item -LiteralPath $obsoletePath -Force
    }
}

if ($maxiExe) {
    $maxiConfigPath = Join-Path (Split-Path $maxiExe -Parent) 'config.json'
    Backup-File $maxiConfigPath
    $maxiConfig = [ordered]@{
        adapter = $config.AdapterIp; online_mode = '1'; server_uri = "https://$($config.ServerIp):9002"
        software_revision = '10304'; event_mode = '0'; event_mode_count = '4'; event_double = '0'
        event_2on2 = '0'; event_serial = '0000000000'; freeplay = '0'; version = '100'
        feature_year = '2018'; feature_month = '12'; feature_pluses = '0'; feature_release_at = '0'
        packet_interval = '120'; adapter_ip = $config.AdapterIp; coin_chute = 1; buycard_cost = 8
        game_cost = 1; continue_cost = 1; fullcourse_cost = 4
    }
    [IO.File]::WriteAllText($maxiConfigPath, ($maxiConfig | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
}
