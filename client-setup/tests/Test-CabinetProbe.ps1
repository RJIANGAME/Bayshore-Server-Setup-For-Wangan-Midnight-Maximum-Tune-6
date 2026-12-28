$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\launcher\WMMT6-Client.Common.ps1"
$messages=[Collections.Generic.List[string]]::new()
function Write-LaunchLog($Message){$messages.Add($Message)}
$mock=[pscustomobject]@{Available=1;Packet='BAYPEER1 192.0.2.5 2'}
$mock | Add-Member ScriptMethod Send {param($bytes,$length,$target) return $length}
$mock | Add-Member ScriptMethod Receive {param($remote)
    $remote.Value=[Net.IPEndPoint]::new([ipaddress]'192.0.2.2',50766)
    $this.Available=0
    return ,([Text.Encoding]::ASCII.GetBytes($this.Packet))
}
$p=@{Clock=[Diagnostics.Stopwatch]::StartNew();Next=0;Socket=$mock;Local=[ipaddress]'192.0.2.1';Server='192.0.2.5';Cab=1;Seen=@{}}
Update-CabinetProbe $p
if($p.Seen.Count -ne 1){throw 'Missing peer'}
$p.Seen.Clear()
$p.Next=0
$mock.Available=1
$mock.Packet='BAYPEER1 192.0.2.5 1'
Update-CabinetProbe $p
if(!($messages -match 'DUPLICATE')){throw 'Duplicate missed'}
$p.Seen.Clear()
$p.Next=0
$mock.Available=1
$mock.Packet='BAYPEER1 192.0.2.6 2'
Update-CabinetProbe $p
if($p.Seen.Count){throw 'Accepted other server'}
Write-Host 'PASS simulated cabinet discovery, duplicate and server filter'
