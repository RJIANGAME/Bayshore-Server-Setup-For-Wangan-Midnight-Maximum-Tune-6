function Read-WmmtSettings([byte[]]$Bytes) {
    $inputStream = [IO.MemoryStream]::new($Bytes, $false)
    $gzip = [IO.Compression.GZipStream]::new($inputStream, [IO.Compression.CompressionMode]::Decompress)
    $outputStream = [IO.MemoryStream]::new()
    try {
        $gzip.CopyTo($outputStream)
        return [Text.UTF8Encoding]::new($false, $true).GetString($outputStream.ToArray())
    } finally {
        $gzip.Dispose()
        $inputStream.Dispose()
        $outputStream.Dispose()
    }
}

function Set-WmmtCabinetSettings([byte[]]$Bytes, [ValidateRange(1, 4)][int]$CabinetId) {
    $text = Read-WmmtSettings $Bytes
    $pattern = '(?m)^(\s*mPcbId\s*=\s*)\d+(\s*(?:--[^\r\n]*)?)$'
    if ([regex]::Matches($text, $pattern).Count -ne 1) {
        throw 'Game settings must contain exactly one mPcbId assignment. No settings were changed.'
    }
    # The game's Service menu displays 1-4; the saved PCB ID is zero-based (0-3).
    $pcbId = $CabinetId - 1
    $text = [regex]::Replace($text, $pattern, { param($match) $match.Groups[1].Value + $pcbId + $match.Groups[2].Value })
    $text=[regex]::Replace($text,'(?m)^([ \t]*mIcCardRw[ \t]*=[ \t]*)0(?=[ \t]*(?:--[^\r\n]*)?\r?$)','${1}1')
    return ,(Compress-WmmtSettings $text)
}

function Compress-WmmtSettings([string]$Text) {
    $outputStream = [IO.MemoryStream]::new()
    $gzip = [IO.Compression.GZipStream]::new($outputStream, [IO.Compression.CompressionMode]::Compress, $true)
    try {
        $encoded = [Text.UTF8Encoding]::new($false).GetBytes($text)
        $gzip.Write($encoded, 0, $encoded.Length)
        $gzip.Dispose()
        return ,$outputStream.ToArray()
    } finally {
        $gzip.Dispose()
        $outputStream.Dispose()
    }
}

function Get-WmmtExitOutcome([int]$ExitCode, [bool]$EscapeRequested, [bool]$HasCrashReport) {
    # NTSTATUS failures (including access violations) remain errors, even near Esc.
    $nativeFailure = $ExitCode -lt 0 -and $ExitCode -ne -1
    if ($HasCrashReport -or $nativeFailure) { return 'Crash' }
    if ($EscapeRequested) { return 'UserExit' }
    if ($ExitCode -eq 0) { return 'NormalExit' }
    return 'UnexpectedExit'
}

# Connecting a UDP socket selects a local address without sending a datagram.
function Get-WmmtLocalIp([string]$Destination) {
    $socket = [Net.Sockets.UdpClient]::new()
    try {
        $socket.Connect([Net.IPAddress]::Parse($Destination), 50765)
        return $socket.Client.LocalEndPoint.Address.ToString()
    } finally { $socket.Dispose() }
}

function Repair-WmmtMulticastRoute([string]$AdapterIp, [string]$ServerIp) {
    $service = Get-WmmtLocalIp $ServerIp
    if ($service -ne $AdapterIp) {
        throw "Bayshore uses $service but the cabinet is configured for $AdapterIp. Rerun player setup."
    }
    $nic = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $AdapterIp -AddressState Preferred -ErrorAction Stop | Select-Object -First 1
    if (!$nic) { throw "No active adapter for $AdapterIp." }
    $idx = $nic.InterfaceIndex
    $prefix = '225.0.0.1/32'
    $routes = @(Get-NetRoute -DestinationPrefix $prefix -InterfaceIndex $idx -ErrorAction SilentlyContinue)
    if ($routes.Count -and (Get-WmmtLocalIp '225.0.0.1') -eq $AdapterIp) { return $AdapterIp }
    if (!($routes | Where-Object NextHop -eq '0.0.0.0')) {
        # Older installers used the adapter's DHCP address as the gateway.
        # Windows can retain that route even after the address changes.
        $legacy = @($routes | Where-Object {
            $_.NextHop -ne '0.0.0.0' -and $_.RouteMetric -eq 1 -and $_.Protocol -eq 'NetMgmt'
        })
        if ($routes.Count -ne $legacy.Count) { throw "Custom route for $prefix on $AdapterIp left unchanged. Check Windows routing." }
        Write-Host "Setting an on-link WMMT6 multicast route on $($nic.InterfaceAlias) ($AdapterIp)."
        foreach ($old in $legacy) {
            foreach ($store in 'PersistentStore','ActiveStore') {
                Get-NetRoute -DestinationPrefix $prefix -InterfaceIndex $idx -NextHop $old.NextHop -PolicyStore $store -ErrorAction SilentlyContinue |
                    Remove-NetRoute -Confirm:$false -ErrorAction Stop
            }
        }
        & netsh.exe interface ipv4 add route prefix=225.0.0.1/32 interface=$idx nexthop=0.0.0.0 metric=1 store=persistent | Out-Host
        if (!(Get-NetRoute -DestinationPrefix $prefix -InterfaceIndex $idx -NextHop '0.0.0.0' -ErrorAction SilentlyContinue)) {
            New-NetRoute -DestinationPrefix $prefix -InterfaceIndex $idx -NextHop '0.0.0.0' -RouteMetric 1 -PolicyStore ActiveStore -ErrorAction Stop | Out-Null
        }
    }
    $actual = Get-WmmtLocalIp '225.0.0.1'
    if ($actual -ne $AdapterIp) {
        throw "Windows still sends multicast via $actual instead of $AdapterIp. Check competing routes for $prefix."
    }
    return $actual
}

function Get-WmmtHostsLines([string[]]$Lines, [string]$ServerIp) {
    $names = 'tenporouter.loc','bbrouter.loc','naominet.jp'
    foreach ($line in $Lines) {
        if ($line.Trim() -eq '# Bayshore portable client') { continue }
        $parts = $line -split '#',2
        $fields = $parts[0].Trim() -split '\s+'
        if ($fields.Count -lt 2) { $line; continue }
        $aliases = @($fields | Select-Object -Skip 1 | Where-Object { $_ -notin $names })
        if ($aliases.Count -eq $fields.Count - 1) { $line; continue }
        $entry = if ($aliases.Count) { "$($fields[0]) $($aliases -join ' ')" } else { '' }
        if ($parts.Count -gt 1) { $entry = "$entry #$($parts[1])".TrimStart() }
        if ($entry) { $entry }
    }
    '# Bayshore portable client'
    foreach ($name in $names) { "$ServerIp $name" }
}

# Requests apply to this WLAN client handle only. Never alter driver defaults,
# roaming policies, system power plans, or another adapter.
function Start-WmmtWifiSession([string]$AdapterIp) {
    $handle = [IntPtr]::Zero
    try {
        $nic = [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
            Where-Object { $_.NetworkInterfaceType -eq 'Wireless80211' -and $_.OperationalStatus -eq 'Up' -and
                $AdapterIp -in @($_.GetIPProperties().UnicastAddresses | ForEach-Object { $_.Address.ToString() }) } |
            Select-Object -First 1
        if (-not $nic) { return }
        if (-not ('WmmtWireless' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WmmtWireless {
    [DllImport("wlanapi.dll")]
    public static extern uint WlanOpenHandle(uint version, IntPtr reserved, out uint negotiated, out IntPtr handle);
    [DllImport("wlanapi.dll")]
    private static extern uint WlanSetInterface(IntPtr handle, ref Guid adapter, int opcode, uint size, ref int value, IntPtr reserved);
    [DllImport("wlanapi.dll")]
    public static extern uint WlanCloseHandle(IntPtr handle, IntPtr reserved);
    public static uint Set(IntPtr handle, Guid adapter, int opcode, int value) {
        return WlanSetInterface(handle, ref adapter, opcode, 4, ref value, IntPtr.Zero);
    }
}
'@
        }
        $version = [uint32]0
        $errorCode = [WmmtWireless]::WlanOpenHandle(2,[IntPtr]::Zero,[ref]$version,[ref]$handle)
        if ($errorCode) { throw "WlanOpenHandle returned $errorCode" }
        $id = [guid]$nic.Id
        $stream = [WmmtWireless]::Set($handle,$id,3,1)
        $scan = [WmmtWireless]::Set($handle,$id,2,0)
        return [pscustomobject]@{ Handle=$handle; Adapter=$id; Streaming=$stream; Scan=$scan }
    } catch {
        if ($handle -ne [IntPtr]::Zero) { [void][WmmtWireless]::WlanCloseHandle($handle,[IntPtr]::Zero) }
        Write-Warning "Wi-Fi session options unavailable. Continuing normally. $($_.Exception.Message)"
    }
}

function Stop-WmmtWifiSession($Session) {
    if (-not $Session) { return }
    try {
        if ($Session.Scan -eq 0) { [void][WmmtWireless]::Set($Session.Handle,$Session.Adapter,2,1) }
        if ($Session.Streaming -eq 0) { [void][WmmtWireless]::Set($Session.Handle,$Session.Adapter,3,0) }
    } finally { [void][WmmtWireless]::WlanCloseHandle($Session.Handle,[IntPtr]::Zero) }
}

function Register-WmmtRelay([ipaddress]$Address) {
    $peer = [Net.Sockets.TcpClient]::new()
    try {
        $task = $peer.ConnectAsync($Address,50767)
        if (!$task.Wait(800)) { return $false }
        $peer.ReceiveTimeout = 1500
        $stream = $peer.GetStream()
        $stream.Write([Text.Encoding]::ASCII.GetBytes('WMMT6LAN'),0,8)
        return $stream.ReadByte() -eq 1
    } catch { Write-Verbose $_.Exception.Message; return $false }
    finally { $peer.Dispose() }
}

function Test-WmmtTerminalTcp([ipaddress]$Address, [int]$TimeoutMs = 2500) {
    $peer = [Net.Sockets.TcpClient]::new()
    try {
        $task = $peer.ConnectAsync($Address,50765)
        return ($task.Wait($TimeoutMs) -and $peer.Connected)
    } catch { Write-Verbose $_.Exception.Message; return $false }
    finally { $peer.Dispose() }
}

# Sample cabinet multicast on the diagnostic port, never on the game's socket.
function Start-CabinetProbe([ipaddress]$LocalIp,[string]$ServerIp,[int]$Cabinet) {
    $socket=[Net.Sockets.UdpClient]::new()
    $rule='Bayshore-Peer-'+[guid]::NewGuid()
    try {
        $group=[ipaddress]'225.0.0.1'
        $socket.Client.Bind([Net.IPEndPoint]::new([ipaddress]::Any,50766))
        $socket.JoinMulticastGroup($group,$LocalIp)
        $socket.Client.SetSocketOption([Net.Sockets.SocketOptionLevel]::IP,[Net.Sockets.SocketOptionName]::MulticastInterface,$LocalIp.GetAddressBytes())
        $socket.Ttl=1
        New-NetFirewallRule -Name $rule -DisplayName $rule -Direction Inbound -Action Allow -Protocol UDP -LocalPort 50766 -RemoteAddress LocalSubnet -Program (Get-Process -Id $PID).Path -ErrorAction Stop | Out-Null
        return @{Socket=$socket;Rule=$rule;Local=$LocalIp;Server=$ServerIp;Cab=$Cabinet;Target=[Net.IPEndPoint]::new($group,50766);Seen=@{};Next=0;Clock=[Diagnostics.Stopwatch]::StartNew();Warned=$false}
    }catch{$socket.Dispose();throw}
}

function Update-CabinetProbe($Probe) {
    $now=$Probe.Clock.Elapsed.TotalSeconds
    if($now -lt $Probe.Next){return}
    $Probe.Next=$now+2
    $data=[Text.Encoding]::ASCII.GetBytes("BAYPEER1 $($Probe.Server) $($Probe.Cab)")
    [void]$Probe.Socket.Send($data,$data.Length,$Probe.Target)
    $remote=[Net.IPEndPoint]::new([ipaddress]::Any,0)
    for($i=0;$i -lt 32 -and $Probe.Socket.Available;$i++){
        $packet=$Probe.Socket.Receive([ref]$remote)
        if($remote.Address.Equals($Probe.Local) -or $remote.Port -ne 50766){continue}
        if([Text.Encoding]::ASCII.GetString($packet) -notmatch '^BAYPEER1 ([0-9.]+) ([1-4])$' -or $Matches[1] -ne $Probe.Server){continue}
        $id=[int]$Matches[2]
        $ip=$remote.Address.ToString()
        if(!$Probe.Seen.ContainsKey($ip)){
            Write-LaunchLog "Peer multicast received from cabinet $id at $ip."
            if($id -eq $Probe.Cab){Write-LaunchLog "DUPLICATE cabinet $id at $ip. Choose a different number in option 1."}
        }
        $Probe.Seen[$ip]=$now
    }
    foreach($ip in @($Probe.Seen.Keys)){
        if($now-$Probe.Seen[$ip] -gt 15){$Probe.Seen.Remove($ip);Write-LaunchLog "Peer multicast stopped from $ip."}
    }
    if(!$Probe.Warned -and !$Probe.Seen.Count -and $now -ge 30){
        Write-LaunchLog 'No peer beacons yet. If both clients run 1.8.14 or newer, check Wi-Fi isolation and multicast filtering.'
        $Probe.Warned=$true
    }
}

function Stop-CabinetProbe($Probe){
    if(!$Probe){return}
    $Probe.Socket.Dispose()
    Remove-NetFirewallRule -Name $Probe.Rule -ErrorAction Continue
}

function Sync-WmmtLanBindings([string]$Root,[string]$Runtime){
    $relative='InputBindings\WMMT6-BayshoreLAN.json'
    $main=Join-Path $Root $relative
    $active=Join-Path $Runtime $relative
    $selected=$null
    foreach($file in @($main,$active) | Select-Object -Unique){
        if(![IO.File]::Exists($file)){continue}
        $text=[IO.File]::ReadAllText($file)
        try{$items=@(ConvertFrom-Json -InputObject $text -ErrorAction Stop | ForEach-Object {$_})}
        catch{Write-Warning "Invalid input JSON at $file. $($_.Exception.Message)";continue}
        if(!($items|Where-Object {$_.ButtonName -and ($_.RawInputButton -or $_.XInputButton -or $_.DirectInputButton)})){continue}
        $time=[IO.File]::GetLastWriteTimeUtc($file)
        if(!$selected -or $time -gt $selected.Time){
            $selected=[pscustomobject]@{Path=$file;Time=$time;Buttons=$items}
        }
    }
    if(!$selected){return 'No saved JSON controls. Check LAN profile XML bindings.'}
    if($selected.Path -ne $active){
        $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($active))
        $tmp="$active.$([guid]::NewGuid()).tmp"
        try{
            [IO.File]::Copy($selected.Path,$tmp)
            if([IO.File]::Exists($active)){[IO.File]::Replace($tmp,$active,"$active.before-sync.bak")}
            else{[IO.File]::Move($tmp,$active)}
        }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
    }
    $status=foreach($name in 'Gas','Test','Wheel Axis Left','Wheel Axis Right'){
        $key=$selected.Buttons|Where-Object ButtonName -eq $name|Select-Object -First 1
        if($key.RawInputButton.KeyboardKey){"$name=$($key.RawInputButton.KeyboardKey)"}
        else{"$name=no keyboard key"}
    }
    return "Input bindings from $($selected.Path) -> $active. Virtual keys: $($status -join ', ')"
}
