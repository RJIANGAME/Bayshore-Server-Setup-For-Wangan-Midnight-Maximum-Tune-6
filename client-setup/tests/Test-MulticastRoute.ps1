$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\launcher\WMMT6-Client.Common.ps1')
$script:hop = '192.168.0.4'
$script:removed = 0
$script:added = 0
function Get-WmmtLocalIp($Destination) {
    if ($Destination -eq '225.0.0.1' -and $script:hop -ne '0.0.0.0') { return '192.168.56.1' }
    return '192.168.0.12'
}
function Get-NetIPAddress { [pscustomobject]@{InterfaceIndex=2; InterfaceAlias='TP-Link'} }
function Get-NetRoute($DestinationPrefix,$InterfaceIndex,$NextHop,$PolicyStore,$ErrorAction) {
    if ($DestinationPrefix -ne '225.0.0.1/32' -or $InterfaceIndex -ne 2) { throw 'Wrong route scope' }
    if ($script:hop -and (!$NextHop -or $NextHop -eq $script:hop)) {
        [pscustomobject]@{NextHop=$script:hop;RouteMetric=1;Protocol='NetMgmt'}
    }
}
function Remove-NetRoute { process {
    if ($_.NextHop -ne '192.168.0.4') { throw 'Unexpected route deletion' }
    $script:removed++
    $script:hop = $null
} }
function netsh.exe {
    if ($args -notcontains 'interface=2' -or $args -notcontains 'nexthop=0.0.0.0' -or
        $args -notcontains 'prefix=225.0.0.1/32' -or $args -notcontains 'store=persistent') { throw 'Wrong route arguments' }
    $script:added++
    $script:hop = '0.0.0.0'
}
function New-NetRoute { throw 'Unexpected fallback' }
foreach ($pass in 1,2) {
    if ((Repair-WmmtMulticastRoute '192.168.0.12' '192.168.0.25') -ne '192.168.0.12') { throw 'Wrong multicast address' }
}
if ($removed -ne 1 -or $added -ne 1) { throw 'Repair should run exactly once' }
try { Repair-WmmtMulticastRoute '192.168.0.99' '192.168.0.25'; throw 'Accepted wrong adapter' }
catch { if ($_.Exception.Message -notlike 'Bayshore uses*') { throw } }
Write-Host 'Passed stale route repair, repeat launch and wrong adapter detection.'
