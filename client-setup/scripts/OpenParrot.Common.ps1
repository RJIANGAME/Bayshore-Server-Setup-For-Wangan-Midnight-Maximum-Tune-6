# Shared by client setup and the read-only diagnostic. Never load a DLL to inspect it.
function Get-WmmtOpenParrotInfo([string]$Path, [byte[]]$Bytes) {
    if (!$Bytes) { $Bytes = [IO.File]::ReadAllBytes($Path) }
    if ($Bytes.Length -lt 64 -or [BitConverter]::ToUInt16($Bytes,0) -ne 0x5A4D) { throw "Invalid DLL: $Path" }
    $pe = [BitConverter]::ToInt32($Bytes,60)
    if ($pe -lt 64 -or $pe -gt $Bytes.Length-26 -or
        [BitConverter]::ToUInt32($Bytes,$pe) -ne 0x4550 -or
        [BitConverter]::ToUInt16($Bytes,$pe+4) -ne 0x8664 -or
        [BitConverter]::ToUInt16($Bytes,$pe+24) -ne 0x20B -or
        !([BitConverter]::ToUInt16($Bytes,$pe+22) -band 0x2000)) {
        throw "Not an x64 DLL: $Path"
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-','') } finally { $sha.Dispose() }
    if ($hash -in @(
        'C91922AFAEEBFA9EF81BE2FA532DBCF0E6F4A2DF6EA3C91C5F84AD86D7790952',
        'BF36B6971738F8B43C400BF07CB422729A8B1065CB429A1978E89782FD09A5E9'
    )) { throw "Known crashing OpenParrot build at $Path. Repair OpenParrot with TeknoParrot's updater." }
    $serials = @([regex]::Matches([Text.Encoding]::ASCII.GetString($Bytes),'2808119900\d{2}') |
        ForEach-Object Value | Sort-Object -Unique)
    if ($serials.Count -ne 1) {
        throw "Found the x64 DLL at $Path but expected one WMMT6 AMAuth serial, found $($serials.Count). Check the installed OpenParrot build."
    }
    [pscustomobject]@{Path=$Path; Hash=$hash; Serial=$serials[0]; Repair=$null}
}

function Find-WmmtOpenParrot([string]$Root,[string]$Override) {
    $Root = (Get-Item -LiteralPath $Root -ErrorAction Stop).FullName
    if ($Override -and $Override -ne 'AUTO') {
        $path = [Environment]::ExpandEnvironmentVariables($Override)
        if (![IO.Path]::IsPathRooted($path)) { $path = Join-Path $Root $path }
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Configured OpenParrotPath not found: $path" }
        return Get-WmmtOpenParrotInfo (Get-Item -LiteralPath $path).FullName
    }
    # UI 2 moves runtimes under cores. An old root copy can survive migration.
    $modern = Join-Path $Root 'cores\OpenParrotx64\OpenParrot64.dll'
    if (Test-Path -LiteralPath $modern -PathType Leaf) { return Get-WmmtOpenParrotInfo $modern }
    $standard = Join-Path $Root 'OpenParrotx64\OpenParrot64.dll'
    if (Test-Path -LiteralPath $standard -PathType Leaf) { return Get-WmmtOpenParrotInfo $standard }

    # Search only the chosen UI tree. Skip backups, game data and directory junctions.
    $dirs = @($Root)
    $found = @()
    $errors = @()
    foreach ($depth in 0..5) {
        $children = @()
        foreach ($dir in $dirs) {
            foreach ($entry in Get-ChildItem -LiteralPath $dir -Force -ErrorAction Stop) {
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                if ($entry.PSIsContainer) {
                    if ($entry.Name -notmatch '(?i)backup|archive|\.bak$|^old$|^cache$|^temp$|^\.|^OpenParrotWin32$|^win32$|^x86$|^UserProfiles$|^GameProfiles$|^Bayshore|^WMMT6$|^logs$') {
                        $children += $entry.FullName
                    }
                } elseif ($entry.Name -in 'OpenParrot64.dll','OpenParrot.dll','OpenParrotx64.dll') {
                    try { $found += Get-WmmtOpenParrotInfo $entry.FullName }
                    catch { $errors += $_.Exception.Message }
                }
            }
        }
        if (!$children.Count) { break }
        $dirs = $children
    }
    if ($found.Count -eq 1) { return $found[0] }
    if ($found.Count -gt 1) {
        throw "Multiple compatible runtimes found. Set OpenParrotPath in client-config.json to the DLL used by this TeknoParrot installation: $($found.Path -join ' | ')"
    }
    if ($errors.Count) { throw ($errors -join ' | ') }
    return $null
}

function Get-WmmtOpenParrotRepair([string]$Root,[string]$Archive) {
    # Only fill in missing files in the standard Windows XML-profile layout.
    if (Test-Path -LiteralPath (Join-Path $Root 'cores') -PathType Container) {
        throw 'No x64 OpenParrot DLL detected in this cores installation. Repair OpenParrot through the TeknoParrot updater. Setup will not create a second runtime in the old location.'
    }
    if (!(Test-Path -LiteralPath (Join-Path $Root 'TeknoParrotUi.exe') -PathType Leaf) -or
        !(Test-Path -LiteralPath (Join-Path $Root 'GameProfiles') -PathType Container)) {
        throw "No x64 OpenParrot runtime or standard TeknoParrot GameProfiles folder under $Root. Select the installed UI folder and install the WMMT6 components first."
    }
    $dir = Join-Path $Root 'OpenParrotx64'
    if ((Test-Path -LiteralPath $dir) -and ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to install into a linked runtime folder: $dir"
    }
    $url = 'https://github.com/teknogods/OpenParrot/releases/download/OpenParrotx64/OpenParrotx64.zip'
    $expected = '7DA6B385B670734447FC1A56A13FB28361D517B0A4D7A56B24B2EC5C156AE5C0'
    if ($Archive -and (Test-Path -LiteralPath $Archive -PathType Leaf)) {
        $bytes = [IO.File]::ReadAllBytes($Archive)
    } else {
        Write-Host 'OpenParrot x64 is missing. Downloading the official TeknoGods runtime for verification...'
        $client = [Net.WebClient]::new()
        try { $bytes = $client.DownloadData($url) }
        catch { throw "Unable to download OpenParrotx64.zip. Repair OpenParrot in TeknoParrot or place the verified ZIP in client-setup\assets and retry. $($_.Exception.Message)" }
        finally { $client.Dispose() }
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','') } finally { $sha.Dispose() }
    if ($hash -ne $expected) { throw 'OpenParrotx64.zip differs from the pinned release. Nothing installed. Use the TeknoParrot updater or a newer Bayshore setup.' }
    Add-Type -AssemblyName System.IO.Compression
    $zip = [IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($bytes))
    $files = [ordered]@{}
    try {
        foreach ($name in 'OpenParrotLoader64.exe','iDmacDrv64.dll','bngrw.dll','OpenParrot64.dll') {
            $source = $zip.GetEntry($name).Open()
            $buffer = [IO.MemoryStream]::new()
            try { $source.CopyTo($buffer); $files[$name] = $buffer.ToArray() }
            finally { $buffer.Dispose(); $source.Dispose() }
        }
    } finally { $zip.Dispose() }
    $info = Get-WmmtOpenParrotInfo (Join-Path $dir 'OpenParrot64.dll') $files['OpenParrot64.dll']
    $info.Repair = $files
    return $info
}

function Install-WmmtOpenParrotRepair($Info) {
    if (!$Info.Repair) { return }
    $dir = Split-Path $Info.Path -Parent
    $null = [IO.Directory]::CreateDirectory($dir)
    if ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Runtime destination is a link.' }
    foreach ($name in $Info.Repair.Keys) {
        $dest = Join-Path $dir $name
        if (Test-Path -LiteralPath $dest -PathType Leaf) { continue }
        $stage = Join-Path $dir ([guid]::NewGuid().ToString('N')+'.tmp')
        try {
            [IO.File]::WriteAllBytes($stage,$Info.Repair[$name])
            [IO.File]::Move($stage,$dest)
            Write-Host "Installed missing component: $dest"
        } finally { if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) } }
    }
    if ((Get-FileHash -LiteralPath $Info.Path -Algorithm SHA256).Hash -ne $Info.Hash) { throw 'OpenParrot changed during setup. Rerun setup.' }
}
