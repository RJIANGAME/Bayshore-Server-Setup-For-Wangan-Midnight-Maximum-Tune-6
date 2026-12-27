$ErrorActionPreference='Stop'
$Borderless=$true
$s=Get-Content (Join-Path $PSScriptRoot '..\launcher\WMMT6-Launch.ps1') -Raw
$a=$s.IndexOf('if ($Borderless) {',$s.IndexOf('function Write-LaunchLog'))
$b=$s.IndexOf('# Observe Esc',$a)
. ([scriptblock]::Create($s.Substring($a,$b-$a)))
foreach($case in @(@(3440,1440,440,0,2560,1440),@(1920,1080,0,0,1920,1080),@(1920,1200,0,60,1920,1080),@(5120,1440,1280,0,2560,1440))){
    $r=New-Object WmmtBorderlessNative+RECT
    $r.Left=-$case[0];$r.Bottom=$case[1]
    $fit=[WmmtBorderlessNative]::Fit($r,(16.0/9))
    if(($fit.Left-$r.Left) -ne $case[2] -or $fit.Top -ne $case[3] -or ($fit.Right-$fit.Left) -ne $case[4] -or ($fit.Bottom-$fit.Top) -ne $case[5]){throw "Incorrect fit $case"}
}
'PASS centered ultrawide, 16:9, 16:10, 32:9, negative monitor coordinates'

