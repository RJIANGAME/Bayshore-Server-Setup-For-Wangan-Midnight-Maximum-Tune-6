[CmdletBinding()]
param([switch]$CheckOnly,[string]$FromLauncher)

$ErrorActionPreference = 'Stop'
$currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
$currentPrincipal = [Security.Principal.WindowsPrincipal]::new($currentIdentity)
if (!$CheckOnly -and -not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Client setup must run as administrator. Right-click Configure-Client.bat and select Run as administrator.'
}
$clientRoot = Split-Path $PSScriptRoot -Parent
$configPath = Join-Path $clientRoot 'client-config.json'
$assetRoot = Join-Path $clientRoot 'assets'

if (-not (Test-Path -LiteralPath $configPath)) { throw "Missing $configPath" }
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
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
        if (Test-Path -LiteralPath $explicitFile -PathType Leaf) { return $explicitFile }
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

$gameExe = Resolve-ExecutablePath ([string]$config.GamePath) 'WMMT6 game' 'wmn6r.exe' @(
    'WMMT6\wmn6r.exe',
    'Games\WMMT6\wmn6r.exe',
    'Arcade\Games\WMMT6\wmn6r.exe',
    'WMMT6\WMMT6\Wangan Midnight Maximum Tune 6 (Namco ES3)\wmn6r.exe',
    'Games\Wangan Midnight Maximum Tune 6 (Namco ES3)\wmn6r.exe'
)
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

foreach ($required in $gameExe, $tpExe, (Join-Path $amcus 'AMAuthd.exe'), (Join-Path $amcus 'AMConfig.ini'), (Join-Path $amcus 'iauthdll.dll'), (Join-Path $amcus 'MuchaBin\muchacd.exe')) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Required client file is missing: $required" }
}
$expectedGameHashes = @('92F02199A44FA65A35AF3ED162B5CE5477CFC8B2E3A13CCC95936356680F1479')
$gameHash = (Get-FileHash -LiteralPath $gameExe -Algorithm SHA256).Hash
if ($gameHash -notin $expectedGameHashes) {
    throw "Unsupported wmn6r.exe SHA-256: $gameHash. This package supports WMMT6 1.03.04 only."
}

. (Join-Path $PSScriptRoot 'OpenParrot.Common.ps1')
$openParrotInfo = Find-WmmtOpenParrot $tpRoot ([string]$config.OpenParrotPath)
if (!$openParrotInfo) {
    $openParrotInfo = Get-WmmtOpenParrotRepair $tpRoot (Join-Path $assetRoot 'OpenParrotx64.zip')
}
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
$preflightRequestedProfile = if ($config.PSObject.Properties.Name -contains 'ProfileName') { [string]$config.ProfileName } else { 'AUTO' }
$preflightBaseProfile = $null
if ($preflightRequestedProfile -and $preflightRequestedProfile -ne 'AUTO') {
    $preflightRequestedFile = if ($preflightRequestedProfile.EndsWith('.xml', [StringComparison]::OrdinalIgnoreCase)) { $preflightRequestedProfile } else { "$preflightRequestedProfile.xml" }
    $preflightCandidate = Join-Path $preflightProfilesRoot $preflightRequestedFile
    if (Test-Path -LiteralPath $preflightCandidate -PathType Leaf) { $preflightBaseProfile = Get-Item -LiteralPath $preflightCandidate }
    else { throw "Requested TeknoParrot profile is missing: $preflightCandidate. No client files were changed." }
} else {
    $preflightBaseProfile = Get-ChildItem -LiteralPath $preflightProfilesRoot -Filter '*.xml' -File |
        Where-Object { $_.BaseName -match '(?i)(WMMT.?6|Wangan.*Maximum.*Tune.*6)' -and $_.BaseName -notmatch '(?i)(6R|6RR|Bayshore)' } |
        Sort-Object @{ Expression = { if ($_.BaseName -ieq 'WMMT6') { 0 } else { 1 } } }, Name |
        Select-Object -First 1
    if (-not $preflightBaseProfile) {
        $preflightBaseProfile = Get-ChildItem -LiteralPath $preflightProfilesRoot -Filter '*.xml' -File |
            Where-Object {
                $text = Get-Content -LiteralPath $_.FullName -Raw
                $text -match '(?i)(WMMT.?6|Wangan Midnight Maximum Tune 6)' -and $text -notmatch '(?i)(WMMT.?6R|Maximum Tune 6R)'
            } |
            Select-Object -First 1
    }
    if (-not $preflightBaseProfile) { throw 'Could not find a WMMT6 TeknoParrot profile. No client files were changed.' }
}

$preflightUserProfile = Join-Path (Join-Path $tpRoot 'UserProfiles') $preflightBaseProfile.Name
if (-not (Test-Path -LiteralPath $preflightUserProfile -PathType Leaf)) {
    throw "TeknoParrot user profile is missing: $preflightUserProfile. Configure WMMT6 once in TeknoParrot, then run setup again. No client files were changed."
}
$preflightProfileXml = [xml](Get-Content -LiteralPath $preflightUserProfile -Raw)
$baseRuntime = ([xml][IO.File]::ReadAllText($preflightBaseProfile.FullName)).GameProfile.EmulatorType
$lanPlan = $null
. (Join-Path $PSScriptRoot 'BayshoreProfile.ps1')
Set-WmmtFullHD $preflightProfileXml
if ($baseRuntime -eq 'TeknoParrot' -or $preflightProfileXml.GameProfile.EmulatorType -eq 'TeknoParrot') {
    if ($preflightBaseProfile.Name -ne 'WMMT6.xml') { throw 'Choose the standard WMMT6 profile for Bayshore setup.' }
    $lanPlan = Get-BayshoreProfilePlan $tpRoot $clientRoot $gameExe
    Set-WmmtKeyboard $preflightProfileXml
    Write-Host 'Using a dedicated Bayshore LAN profile. Setup applies keyboard controls and resolution to both profiles.'
}
if (-not $preflightProfileXml.SelectSingleNode('/GameProfile/GamePath') -or
    -not $preflightProfileXml.SelectSingleNode('/GameProfile/ConfigValues')) {
    throw 'Profile missing GamePath or ConfigValues. Save the WMMT6 profile in TeknoParrot first.'
}
$preflightProfileTexts = @(
    [IO.File]::ReadAllText($preflightBaseProfile.FullName),
    [IO.File]::ReadAllText($preflightUserProfile)
)
foreach ($profileText in $preflightProfileTexts) {
    foreach ($fieldName in @('HasTwoExecutables', 'LaunchSecondExecutableFirst')) {
        if (-not [regex]::IsMatch($profileText, "(?is)<$fieldName>\s*(true|false)\s*</$fieldName>")) {
            throw "TeknoParrot profile lacks required launch field '$fieldName'. No client files were changed."
        }
    }
}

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
Install-WmmtOpenParrotRepair $openParrotInfo
if ($lanPlan) {
    Install-BayshoreProfilePlan $lanPlan
    $preflightBaseProfile = Get-Item -LiteralPath $lanPlan.Base
    $preflightUserProfile = $lanPlan.User
}

$backupRoot = Join-Path $clientRoot ("backups\{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null
$backupNumber = 0

function Backup-File([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    $script:backupNumber++
    $safeName = ($Path -replace '^[A-Za-z]:', '') -replace '[\\/:*?"<>|]', '_'
    Copy-Item -LiteralPath $Path -Destination (Join-Path $backupRoot ("{0:D3}_{1}" -f $script:backupNumber, $safeName)) -Force
}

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
    New-Item -ItemType Directory -Force -Path (Split-Path $Destination -Parent) | Out-Null
    Copy-Item -LiteralPath $source -Destination $Destination -Force
}

$readerPath = Join-Path $gameRoot 'bngrw.dll'
$readerBackup = "$readerPath.before-banatap"
if ((Test-Path -LiteralPath $readerPath -PathType Leaf) -and
    !(Test-Path -LiteralPath $readerBackup) -and
    (Get-FileHash -LiteralPath $readerPath).Hash -eq '1B4222AA81F55E020CEDFF1A254A32F5F6F7B0CE5D67D88E71134C52F3941E74') {
    [IO.File]::Copy($readerPath, $readerBackup, $false)
}
Install-VerifiedAsset 'bngrw.dll' $readerPath 'D5810791A14D3DA64EBCC186D81DE7574FDBF67E89EBBFE225F65D941507627B'
Write-Host 'BanaTap for WMMT6 1.03.04 installed.'
Backup-File $gameSettingsPath
New-Item -ItemType Directory -Force -Path (Split-Path $gameSettingsPath -Parent) | Out-Null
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
    $amConfig = [regex]::Replace($amConfig, $pattern, ($item.Key + '=' + $item.Value))
}
[IO.File]::WriteAllText($amConfigPath, $amConfig, $encoding)

# Apply exactly the profile validated before the first write.
$gameProfilesRoot = $preflightProfilesRoot
$baseProfile = $preflightBaseProfile
$profilePath = $preflightUserProfile
if (-not (Test-Path -LiteralPath $profilePath -PathType Leaf)) { throw "TeknoParrot user profile disappeared during setup: $profilePath" }

$identityPath = Join-Path $clientRoot 'generated-client-identity.json'
$cardPath = Join-Path $gameRoot 'card.ini'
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
[xml]$profileXml = Get-Content -LiteralPath $profilePath -Raw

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
Set-WmmtKeyboard $profileXml
Save-WmmtProfile $profileXml $profilePath
if ($lanPlan) {
    Backup-File $lanPlan.Original
    Save-WmmtProfile $preflightProfileXml $lanPlan.Original
}
Write-Host 'Custom resolution configured: 1920 x 1080. Windows display mode unchanged.'

# Remove only the obsolete filenames generated by client setup v1.2/v1.3.
# Each file is copied into this run's timestamped backup before removal.
foreach ($obsoleteProfile in @(
    (Join-Path $gameProfilesRoot "$($baseProfile.BaseName)-Bayshore.xml"),
    (Join-Path (Join-Path $tpRoot 'UserProfiles') "$($baseProfile.BaseName)-Bayshore.xml")
)) {
    if (Test-Path -LiteralPath $obsoleteProfile -PathType Leaf) {
        Backup-File $obsoleteProfile
        Remove-Item -LiteralPath $obsoleteProfile -Force
    }
}

$identity.ProfileFile = $baseProfile.Name
[IO.File]::WriteAllText($identityPath, ($identity | ConvertTo-Json), [Text.UTF8Encoding]::new($false))

# Install the coordinated launcher. It starts AMAuth directly, lets TeknoParrot
# launch/inject only wmn6r.exe, then applies a centered 16:9 borderless window
# with black bars when the monitor is not 16:9. It never changes display mode.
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
    New-Item -ItemType Directory -Force -Path $tapFolder | Out-Null
    foreach ($file in 'BayshoreTap.exe','BayshoreTap.apk','README.md') {
        $from = Join-Path $tapSource $file
        $to = Join-Path $tapFolder $file
        if (!(Test-Path -LiteralPath $from -PathType Leaf)) { continue }
        if ((Test-Path -LiteralPath $to) -and (Get-FileHash $from).Hash -eq (Get-FileHash $to).Hash) { continue }
        try {
            Backup-File $to
            Copy-Item -LiteralPath $from -Destination $to -Force -ErrorAction Stop
        } catch { Write-Warning "Close Bayshore Tap and retry the optional reader update for $file." }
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

$regsvr32 = Join-Path $env:WINDIR 'System32\regsvr32.exe'
$regArguments = '/s "' + $iauthDll.Replace('"', '""') + '"'
$regProcess = Start-Process -FilePath $regsvr32 -ArgumentList $regArguments -WorkingDirectory $amcus `
    -WindowStyle Hidden -Wait -PassThru
if ($regProcess.ExitCode -ne 0) {
    $registeredIauthPath = $null
    $iauthClsidPath = 'Registry::HKEY_CLASSES_ROOT\CLSID\{045A5150-D2B3-4590-A38B-C1158678E1AC}\InProcServer32'
    try { $registeredIauthPath = [string](Get-Item -LiteralPath $iauthClsidPath -ErrorAction Stop).GetValue('') }
    catch { }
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
$local = [ordered]@{ AdapterIp = $adapterIp; ServerIp = $serverIp; CabinetId = $cabinetId; Launcher = $safeLauncherBat }
[IO.File]::WriteAllText((Join-Path $clientRoot 'player-local.json'), ($local | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
Write-Host "Cabinet $cabinetId - add $adapterIp to the server relay for Wi-Fi."
Write-Host 'WMMT6 client configuration completed successfully.' -ForegroundColor Green
Write-Host "Backups: $backupRoot"
Write-Host "Server: https://$($config.ServerIp):9002"
Write-Host "TeknoParrot profile (configured in place): $profilePath"
Write-Host "Aspect-preserving borderless launcher: $safeLauncherBat"
Write-Host 'White Screen Fix and Windowed mode enabled'
Write-Host 'Borderless mode: centered 16:9 with black bars; display resolution is unchanged'
Write-Host "Client identity: $identityPath"
Write-Host "Cabinet number: $cabinetId (game mPcbId=$($cabinetId - 1), AMAuth netID=$cabinetId)"
Write-Host "Matched AMAuth serial: $driveSerial"
if (-not $maxiExe) { Write-Host 'MaxiTerminal: server-side venue service; nothing is installed on this client' }
