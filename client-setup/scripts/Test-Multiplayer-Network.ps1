# Use the shared network test from a source checkout. ZIP builds include it directly.
[CmdletBinding()]
param([string[]]$ClientIp, [ValidateRange(1,120)][int]$Samples = 20)
& (Join-Path $PSScriptRoot '..\..\server-terminal-setup\scripts\Test-Multiplayer-Network.ps1') @PSBoundParameters
