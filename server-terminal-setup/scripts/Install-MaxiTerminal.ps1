# The community archive also contains unrelated software. Read only the pinned entry.
function Install-MaxiTerminalDownload([string]$Destination) {
    $uri = 'https://pixeldrain.com/api/file/fhTN4eWM'
    $archiveHash = '0EE3579F1B34E68F03909EA8CF9009278D6FB1D7DB5845A3525A6CCD65B0EE62'
    $directory = Split-Path $Destination -Parent
    $stage = Join-Path $directory ([guid]::NewGuid().ToString('N'))
    $archive = Join-Path $stage 'source.zip'
    $candidate = Join-Path $stage 'MaxiTerminal.exe'
    New-Item -ItemType Directory -Path $stage -Force | Out-Null
    try {
        Write-Host "Downloading MaxiTerminal from the Bayshore community mirror ($uri, 19.6 MB)..."
        $ProgressPreference = 'SilentlyContinue'
        for ($attempt = 1; $attempt -le 2; $attempt++) {
            try {
                Invoke-WebRequest -UseBasicParsing -Uri $uri -OutFile $archive -TimeoutSec 180 -ErrorAction Stop
                break
            } catch {
                if ($attempt -eq 2) { throw }
                Write-Warning 'Download interrupted. Retrying once.'
                Start-Sleep -Seconds 2
            }
        }
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $archiveHash) {
            throw 'Unexpected MaxiTerminal archive SHA-256. The mirror may have changed or blocked the download.'
        }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead($archive)
        try {
            $entry = $zip.GetEntry('MaxiTerminal Maxi6 Own Server/MaxiTerminal.exe')
            if (!$entry -or $entry.Length -ne 28620494) { throw 'Missing or invalid MaxiTerminal entry.' }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $candidate)
        } finally { $zip.Dispose() }
        if ((Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash -ne $expectedMaxiHash) {
            throw 'Unexpected MaxiTerminal executable SHA-256.'
        }
        [IO.File]::Move($candidate, $Destination)
    } finally {
        foreach ($file in $candidate, $archive) {
            if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) }
        }
        [IO.Directory]::Delete($stage)
    }
}
