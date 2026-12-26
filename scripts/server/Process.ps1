# A PID or a successful /readyz response alone can refer to another installation.
function Get-LocalBayshoreProcess([string]$Root, [int]$ProcessId) {
    if ($ProcessId -le 0) { return }
    $proc = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if (!$proc -or $proc.ProcessName -ne 'node') { return }
    $info = Get-CimInstance Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue
    $entry = [IO.Path]::GetFullPath((Join-Path $Root 'dist\index.js'))
    if ($info -and $info.CommandLine -and $info.CommandLine.TrimEnd().EndsWith(('"' + $entry + '"'),[StringComparison]::OrdinalIgnoreCase)) {
        $null = $proc.Handle
        if (!$proc.HasExited) { return $proc }
    }
}
