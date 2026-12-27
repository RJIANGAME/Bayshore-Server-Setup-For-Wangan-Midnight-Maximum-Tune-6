[CmdletBinding()]
param(
    [switch]$Borderless
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WMMT6-Client.Common.ps1')
$tapAgent = $null
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $quotedScript = '"' + $PSCommandPath.Replace('"', '""') + '"'
    $elevationArguments = @('-Sta', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $quotedScript)
    if ($Borderless) { $elevationArguments += '-Borderless' }
    $child = Start-Process -FilePath 'powershell.exe' -Verb RunAs -Wait -PassThru -WorkingDirectory $PSScriptRoot `
        -ArgumentList $elevationArguments
    exit $child.ExitCode
}

$configPath = Join-Path $PSScriptRoot 'WMMT6-Launch.json'
if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw "Missing $configPath. Run Configure-Client.bat again."
}
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
$gameExe = [IO.Path]::GetFullPath([string]$config.GameExecutable)
$authExe = [IO.Path]::GetFullPath([string]$config.AuthExecutable)
$muchaExe = [IO.Path]::GetFullPath([string]$config.MuchaExecutable)
$openParrot = [IO.Path]::GetFullPath([string]$config.OpenParrotPath)
$adapterIp = [string]$config.AdapterIp
$serverUri = [string]$config.ServerUri
$profileFile = [IO.Path]::GetFileName([string]$config.ProfileFile)
$teknoParrotExe = Join-Path $PSScriptRoot 'TeknoParrotUi.exe'
$profilePath = Join-Path $PSScriptRoot "UserProfiles\$profileFile"

foreach ($required in $gameExe, $authExe, $muchaExe, $openParrot, $teknoParrotExe, $profilePath) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Required launch file is missing: $required" }
}
[xml]$profileXml = Get-Content -LiteralPath $profilePath -Raw
function Get-ProfileValue([string]$Name) {
    $field = @($profileXml.GameProfile.ConfigValues.FieldInformation) |
        Where-Object { [string]$_.FieldName -eq $Name } |
        Select-Object -First 1
    if (-not $field) { return $null }
    return [string]$field.FieldValue
}
$whiteScreenFix = Get-ProfileValue 'WhiteScreenFix'
$windowed = Get-ProfileValue 'Windowed'
if ($whiteScreenFix -ne '1') {
    throw "WhiteScreenFix must be 1 to prevent flashing (current value: '$whiteScreenFix'). Run Configure-Client.bat again."
}
if ($windowed -ne '0') {
    throw "Windowed must be 0 to avoid the unstable window hook (current value: '$windowed'). Run Configure-Client.bat again."
}
if ((Get-FileHash -LiteralPath $openParrot -Algorithm SHA256).Hash -ne [string]$config.OpenParrotSha256) {
    throw 'OpenParrot64.dll changed after client configuration. Run Configure-Client.bat again before launching.'
}
if (-not (Get-NetIPAddress -AddressFamily IPv4 -IPAddress $adapterIp -ErrorAction SilentlyContinue)) {
    throw "The configured client adapter address is not active: $adapterIp"
}

$logRoot = Join-Path $PSScriptRoot 'WMMT6-Launch-Logs'
New-Item -ItemType Directory -Path $logRoot -Force | Out-Null
$logPath = Join-Path $logRoot ("launch-{0}.log" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
function Write-LaunchLog([string]$Message) {
    $line = "{0:yyyy-MM-dd HH:mm:ss.fff} {1}" -f (Get-Date), $Message
    Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8
    Write-Host $line
}

if ($Borderless) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    if (-not ('WmmtBorderlessNative' -as [type])) {
        Add-Type @'
using System;
using System.Runtime.InteropServices;

public static class WmmtBorderlessNative
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct MONITORINFO
    {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
    }

    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();

    [DllImport("user32.dll")]
    public static extern IntPtr GetWindowLongPtr(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll", SetLastError=true)]
    public static extern IntPtr SetWindowLongPtr(IntPtr hWnd, int nIndex, IntPtr value);

    [DllImport("user32.dll", SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool SetWindowPos(IntPtr hWnd, IntPtr insertAfter, int x, int y, int width, int height, uint flags);

    [DllImport("user32.dll")]
    public static extern IntPtr MonitorFromWindow(IntPtr hWnd, uint flags);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool GetMonitorInfo(IntPtr monitor, ref MONITORINFO info);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool IsWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool ShowWindow(IntPtr hWnd, int command);
}
'@
    }
    [void][WmmtBorderlessNative]::SetProcessDPIAware()
}

$borderlessState = $null
function Start-BorderlessSession([Diagnostics.Process]$GameProcess) {
    $windowDeadline = (Get-Date).AddMinutes(1)
    $window = [IntPtr]::Zero
    do {
        $GameProcess.Refresh()
        if ($GameProcess.HasExited) { throw 'WMMT6 exited before creating its game window.' }
        $window = $GameProcess.MainWindowHandle
        if ($window -ne [IntPtr]::Zero) { break }
        Start-Sleep -Milliseconds 250
    } while ((Get-Date) -lt $windowDeadline)
    if ($window -eq [IntPtr]::Zero) { throw 'WMMT6 did not create a usable window within one minute.' }

    $monitor = [WmmtBorderlessNative]::MonitorFromWindow($window, 2)
    $monitorInfo = New-Object WmmtBorderlessNative+MONITORINFO
    $monitorInfo.cbSize = [Runtime.InteropServices.Marshal]::SizeOf([type][WmmtBorderlessNative+MONITORINFO])
    if (-not [WmmtBorderlessNative]::GetMonitorInfo($monitor, [ref]$monitorInfo)) {
        throw 'Could not read the WMMT6 monitor bounds.'
    }

    $bounds = $monitorInfo.rcMonitor
    $monitorWidth = $bounds.Right - $bounds.Left
    $monitorHeight = $bounds.Bottom - $bounds.Top
    $aspectWidth = 16.0
    $aspectHeight = 9.0
    if ($config.PSObject.Properties.Name -contains 'AspectWidth' -and [double]$config.AspectWidth -gt 0) {
        $aspectWidth = [double]$config.AspectWidth
    }
    if ($config.PSObject.Properties.Name -contains 'AspectHeight' -and [double]$config.AspectHeight -gt 0) {
        $aspectHeight = [double]$config.AspectHeight
    }
    $targetAspect = $aspectWidth / $aspectHeight
    $targetWidth = $monitorWidth
    $targetHeight = [int][Math]::Floor($targetWidth / $targetAspect)
    if ($targetHeight -gt $monitorHeight) {
        $targetHeight = $monitorHeight
        $targetWidth = [int][Math]::Floor($targetHeight * $targetAspect)
    }
    $targetLeft = $bounds.Left + [int][Math]::Floor(($monitorWidth - $targetWidth) / 2.0)
    $targetTop = $bounds.Top + [int][Math]::Floor(($monitorHeight - $targetHeight) / 2.0)

    $originalStyle = [WmmtBorderlessNative]::GetWindowLongPtr($window, -16)
    $originalExStyle = [WmmtBorderlessNative]::GetWindowLongPtr($window, -20)
    $originalRect = New-Object WmmtBorderlessNative+RECT
    [void][WmmtBorderlessNative]::GetWindowRect($window, [ref]$originalRect)

    $backdrop = New-Object System.Windows.Forms.Form
    $backdrop.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $backdrop.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $backdrop.ShowInTaskbar = $false
    $backdrop.BackColor = [Drawing.Color]::Black
    $backdrop.TopMost = $true
    $backdrop.Bounds = New-Object Drawing.Rectangle($bounds.Left, $bounds.Top, $monitorWidth, $monitorHeight)
    $backdrop.Show()

    $state = [pscustomobject]@{
        Window = $window
        OriginalStyle = $originalStyle
        OriginalExStyle = $originalExStyle
        OriginalRect = $originalRect
        Backdrop = $backdrop
        Left = $targetLeft
        Top = $targetTop
        Width = $targetWidth
        Height = $targetHeight
        Aspect = ('{0:g}:{1:g}' -f $aspectWidth, $aspectHeight)
    }
    try { Set-BorderlessWindow $state }
    catch { Stop-BorderlessSession $state; throw }
    return $state
}

function Set-BorderlessWindow($State) {
    $window = [IntPtr]$State.Window
    if ($window -eq [IntPtr]::Zero -or -not [WmmtBorderlessNative]::IsWindow($window)) { return }
    [void][WmmtBorderlessNative]::ShowWindow($window, 9)
    $removeStyle = [long](0x00C00000L -bor 0x00040000L -bor 0x20000000L -bor 0x01000000L -bor 0x00080000L -bor 0x00020000L -bor 0x00010000L)
    $removeExStyle = [long](0x00000001L -bor 0x00000200L -bor 0x00020000L)
    $liveStyle = [WmmtBorderlessNative]::GetWindowLongPtr($window, -16).ToInt64()
    $liveExStyle = [WmmtBorderlessNative]::GetWindowLongPtr($window, -20).ToInt64()
    [void][WmmtBorderlessNative]::SetWindowLongPtr($window, -16, [IntPtr]($liveStyle -band (-bnot $removeStyle)))
    [void][WmmtBorderlessNative]::SetWindowLongPtr($window, -20, [IntPtr]($liveExStyle -band (-bnot $removeExStyle)))
    $positioned = [WmmtBorderlessNative]::SetWindowPos(
        $window, [IntPtr](-1), $State.Left, $State.Top, $State.Width, $State.Height, [uint32]0x0060
    )
    if (-not $positioned) {
        $win32Error = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw "Could not resize the WMMT6 window (Win32 error $win32Error)."
    }
    [System.Windows.Forms.Application]::DoEvents()
}

function Stop-BorderlessSession($State) {
    if (-not $State) { return }
    if ($State.Backdrop -and -not $State.Backdrop.IsDisposed) {
        $State.Backdrop.Close()
        $State.Backdrop.Dispose()
    }
    $window = [IntPtr]$State.Window
    if ($window -ne [IntPtr]::Zero -and [WmmtBorderlessNative]::IsWindow($window)) {
        [void][WmmtBorderlessNative]::SetWindowLongPtr($window, -16, $State.OriginalStyle)
        [void][WmmtBorderlessNative]::SetWindowLongPtr($window, -20, $State.OriginalExStyle)
        $rect = $State.OriginalRect
        [void][WmmtBorderlessNative]::SetWindowPos(
            $window, [IntPtr](-2), $rect.Left, $rect.Top,
            ($rect.Right - $rect.Left), ($rect.Bottom - $rect.Top), [uint32]0x0060
        )
    }
}

# Observe Esc without intercepting input. Only the configured game's foreground
# window can request a normal exit; keys in another app do not hide failures.
if (-not ('WmmtExitMonitor' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Threading;
public static class WmmtExitMonitor {
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
    static Thread worker;
    static volatile bool running;
    static long lastEscape;
    // The launcher handles only the card key for the foreground game it started.
    [StructLayout(LayoutKind.Explicit, Size=40)]
    struct CardKey {
        [FieldOffset(0)] public uint type;
        [FieldOffset(10)] public ushort scan;
        [FieldOffset(12)] public uint flags;
    }
    [DllImport("user32.dll")] static extern uint SendInput(uint n, CardKey[] keys, int size);
    static bool CardInput(uint flags) {
        return SendInput(1,new[]{new CardKey{type=1,scan=0x2e,flags=flags}},40)==1;
    }
    static bool Focused(int pid) {
        uint actual;
        GetWindowThreadProcessId(GetForegroundWindow(),out actual);
        return actual==(uint)pid;
    }
    static void CheckTap(int gamePid) {
        if(IntPtr.Size!=8 || !Focused(gamePid))return;
        string prefix=@"Local\BayshoreTap.C."+gamePid;
        EventWaitHandle request;
        if(!EventWaitHandle.TryOpenExisting(prefix,out request))return;
        using(request){
            if(!request.WaitOne(0))return;
            using(var ack=EventWaitHandle.OpenExisting(prefix+".sent"))
            using(var fail=EventWaitHandle.OpenExisting(prefix+".fail")){
                foreach(int key in new[]{16,17,18,91,92,67})
                    if(GetAsyncKeyState(key)<0){fail.Set();return;}
                if(!running||!Focused(gamePid)||!CardInput(8)){fail.Set();return;}
                bool complete=true;
                try {
                    for(int i=0;i<60;i++){
                        if(!running||!Focused(gamePid)){complete=false;break;}
                        Thread.Sleep(20);
                    }
                } finally {
                    bool up=CardInput(10);
                    if(!up)CardInput(10);
                    if(complete&&up)ack.Set();else fail.Set();
                }
            }
        }
    }
    public static void Start(int gamePid) {
        Stop();
        Interlocked.Exchange(ref lastEscape, 0);
        running = true;
        worker = new Thread(() => {
            int poll=0;
            while (running) {
                if(++poll>=6){
                    poll=0;
                    try{CheckTap(gamePid);}catch(Exception){ /* USB reader is optional. */ }
                }
                uint foregroundPid;
                GetWindowThreadProcessId(GetForegroundWindow(), out foregroundPid);
                if (foregroundPid == (uint)gamePid && (GetAsyncKeyState(0x1B) & 0x8000) != 0)
                    Interlocked.Exchange(ref lastEscape, DateTime.UtcNow.Ticks);
                Thread.Sleep(20);
            }
        });
        worker.IsBackground = true;
        worker.Start();
    }
    public static bool EscapeRequested {
        get { long ticks = Interlocked.Read(ref lastEscape);
            return ticks > 0 && DateTime.UtcNow.Ticks - ticks <= TimeSpan.FromSeconds(3).Ticks; }
    }
    public static void Stop() {
        running = false;
        if (worker != null) { worker.Join(1000); worker = null; }
    }
}
'@
}

$mutex = [Threading.Mutex]::new($false, 'Local\Bayshore-WMMT6-Safe-Launcher')
if (-not $mutex.WaitOne(0)) { throw 'Another WMMT6 safe launcher is already running.' }

function Get-ProcessAtPath([string]$Name, [string]$ExpectedPath) {
    foreach ($candidate in @(Get-Process -Name $Name -ErrorAction SilentlyContinue)) {
        try {
            if ([IO.Path]::GetFullPath($candidate.Path) -ieq $ExpectedPath) { return $candidate }
        }
        catch { }
    }
    return $null
}

function Stop-ProcessAtPath([string]$Name, [string]$ExpectedPath) {
    $candidate = Get-ProcessAtPath $Name $ExpectedPath
    if ($candidate) {
        Write-LaunchLog "Stopping stale $Name process $($candidate.Id)."
        Stop-Process -Id $candidate.Id -Force -ErrorAction Stop
        try { $candidate.WaitForExit(5000) } catch { }
    }
}

function Get-LatestWerReport([datetime]$StartedAt) {
    $werRoots = @('ReportArchive', 'ReportQueue') | ForEach-Object {
        Join-Path $env:ProgramData "Microsoft\Windows\WER\$_"
    } | Where-Object { Test-Path -LiteralPath $_ -PathType Container }
    if (-not $werRoots) { return $null }
    return Get-ChildItem -LiteralPath $werRoots -Directory -Filter 'AppCrash_wmn6r.exe*' -ErrorAction SilentlyContinue |
        Where-Object LastWriteTime -ge $StartedAt |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
}

function Save-LatestWerReport([datetime]$StartedAt) {
    $latest = Get-LatestWerReport $StartedAt
    if (-not $latest) { return }
    $destination = Join-Path $logRoot ("WER-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    Get-ChildItem -LiteralPath $latest.FullName -File -ErrorAction SilentlyContinue | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $destination -Force
    }
    Write-LaunchLog "Copied the latest WER report to $destination"
}

$wifiSession = $null
$startedAuth = $null
$game = $null
$launchStarted = Get-Date
$exitCode = 0
try {
    if ($Borderless) {
        Write-LaunchLog 'Safe launch started with integrated aspect-preserving borderless mode. WhiteScreenFix=1, Windowed=0.'
    } else {
        Write-LaunchLog 'Safe launch started without borderless mode. WhiteScreenFix=1, Windowed=0.'
    }
    Write-LaunchLog "Profile=$profileFile Adapter=$adapterIp Server=$serverUri"
    Write-LaunchLog "OpenParrot SHA256=$($config.OpenParrotSha256)"

    $existingGame = Get-ProcessAtPath 'wmn6r' $gameExe
    if ($existingGame) { throw "The configured wmn6r.exe is already running (PID $($existingGame.Id))." }
    $manualCard = Join-Path (Split-Path $gameExe -Parent) 'card.ini'
    $cardBackup = "$manualCard.tap-live.bak"
    if (Test-Path -LiteralPath $cardBackup) {
        if ((Test-Path -LiteralPath $manualCard) -and
            (Get-FileHash -LiteralPath $manualCard).Hash -eq (Get-FileHash -LiteralPath $cardBackup).Hash) {
            [IO.File]::Move($cardBackup, "$cardBackup.$([guid]::NewGuid().ToString('N')).duplicate")
        } else {
            throw "Interrupted NFC tap. Compare card.ini with its manual card backup before playing. Restore the original and move the backup aside: $cardBackup"
        }
    }

    Stop-ProcessAtPath 'AMAuthd' $authExe
    Stop-ProcessAtPath 'muchacd' $muchaExe

    Write-LaunchLog 'Checking Bayshore before starting the cabinet.'
    foreach ($attempt in 1..3) {
        & curl.exe --noproxy '*' --insecure --silent --fail --max-time 5 "$serverUri/readyz" *> $null
        if ($LASTEXITCODE -eq 0) { break }
        if ($attempt -lt 3) { Start-Sleep -Seconds 2 }
    }
    if ($LASTEXITCODE -ne 0) { throw "Bayshore is not ready at $serverUri. Start the server stack before the client." }

    $serviceIp = Get-WmmtLocalIp ([uri]$serverUri).Host
    $multicastIp = Repair-WmmtMulticastRoute $adapterIp ([uri]$serverUri).Host
    Write-LaunchLog "Cabinet=$($config.CabinetId) Multicast=$multicastIp Service=$serviceIp"

    $registered = Register-WmmtRelay ([uri]$serverUri).Host
    Write-LaunchLog "Automatic relay registration: $registered (older servers use manual relay or multicast)."
    $renew = [datetime]::UtcNow.AddSeconds(30)
    $terminalAddress = ([uri]$serverUri).Host
    if (!(Test-WmmtTerminalTcp $terminalAddress) -and !(Test-WmmtTerminalTcp $terminalAddress)) {
        throw "E0525: Bayshore is ready but MaxiTerminal TCP 50765 is unreachable at $terminalAddress. Run START-SERVER.bat from server v1.8.7 or newer. Check server option 5 and player option 3."
    }
    Write-LaunchLog "MaxiTerminal TCP 50765 reachable on $terminalAddress."
    if ($config.WifiSession -ne $false) {
        $wifiSession = Start-WmmtWifiSession $adapterIp
        if ($wifiSession) { Write-LaunchLog "Wi-Fi requests (0=accepted): streaming=$($wifiSession.Streaming) pauseBackgroundScan=$($wifiSession.Scan)" }
    }
    Write-LaunchLog 'Starting AMAuth directly (OpenParrot is not injected into AMAuth).'
    $startedAuth = Start-Process -FilePath $authExe -WorkingDirectory (Split-Path $authExe -Parent) `
        -WindowStyle Minimized -PassThru
    Start-Sleep -Seconds 3
    $startedAuth.Refresh()
    if ($startedAuth.HasExited) { throw "AMAuth exited before the game started (exit code $($startedAuth.ExitCode))." }

    Write-LaunchLog 'Starting the existing single-executable TeknoParrot profile.'
    Start-Process -FilePath $teknoParrotExe -ArgumentList "--profile=$profileFile" -WorkingDirectory $PSScriptRoot | Out-Null

    $deadline = (Get-Date).AddMinutes(2)
    do {
        $game = Get-ProcessAtPath 'wmn6r' $gameExe
        if ($game) { break }
        $startedAuth.Refresh()
        if ($startedAuth.HasExited) { throw "AMAuth exited while waiting for WMMT6 (exit code $($startedAuth.ExitCode))." }
        Start-Sleep -Milliseconds 500
    } while ((Get-Date) -lt $deadline)
    if (-not $game) { throw 'TeknoParrot did not start the configured wmn6r.exe within two minutes.' }

    Write-LaunchLog "wmn6r.exe started as PID $($game.Id)."
    # Retain the process handle so ExitCode remains readable after Esc closes it.
    $null = $game.Handle
    $gameStartedAt = $game.StartTime
    [WmmtExitMonitor]::Start($game.Id)
    $reader = Join-Path $PSScriptRoot 'BayshoreTap\BayshoreTap.exe'
    if (Test-Path -LiteralPath $reader -PathType Leaf) {
        try {
            if ((Get-Item -LiteralPath $reader).VersionInfo.FileMajorPart -lt 2) {
                throw 'Legacy card manager detected.'
            }
            $tapAgent = Start-Process -FilePath $reader -ArgumentList "--agent $($game.Id)" -WindowStyle Hidden -PassThru
            Write-LaunchLog "USB reader PID $($tapAgent.Id) follows game PID $($game.Id)."
        } catch { Write-LaunchLog 'USB reader unavailable. Manual C remains available.' }
    }
    if ($Borderless) {
        try {
            $borderlessState = Start-BorderlessSession $game
            Write-LaunchLog "Borderless mode active at $($borderlessState.Width)x$($borderlessState.Height), aspect $($borderlessState.Aspect); unused monitor area is black."
        } catch {
            if ($game.HasExited) { throw }
            Write-LaunchLog "Window adjustment unavailable. Keeping AMAuth running. $($_.Exception.Message)"
        }
    }
    Write-LaunchLog 'Waiting for wmn6r.exe to exit.'
    while (-not $game.HasExited) {
        if ([datetime]::UtcNow -ge $renew) {
            $null = Register-WmmtRelay ([uri]$serverUri).Host
            $renew = [datetime]::UtcNow.AddSeconds(30)
        }
        if ($Borderless -and $borderlessState) {
            $liveWindow = $game.MainWindowHandle
            if ($liveWindow -ne [IntPtr]::Zero -and $liveWindow -ne $borderlessState.Window) {
                $borderlessState.Window = $liveWindow
            }
            # Window recreation during a mode transition must not end the auth session.
            try { Set-BorderlessWindow $borderlessState }
            catch {
                Write-LaunchLog "Disabling borderless adjustment for this session. $($_.Exception.Message)"
                Stop-BorderlessSession $borderlessState
                $borderlessState = $null
            }
        }
        Start-Sleep -Milliseconds 500
        $game.Refresh()
    }
    try { $exitCode = $game.ExitCode } catch { $exitCode = -1 }
    if ($null -eq $exitCode) { $exitCode = -1 }
    $runtime = [Math]::Round(((Get-Date) - $launchStarted).TotalSeconds, 1)
    Write-LaunchLog "wmn6r.exe exited after $runtime seconds with code $exitCode."
    $outcome = Get-WmmtExitOutcome $exitCode ([WmmtExitMonitor]::EscapeRequested) ([bool](Get-LatestWerReport $gameStartedAt))
    if ($outcome -in 'UserExit', 'NormalExit') {
        Write-LaunchLog "Game closed normally ($outcome)."
        $exitCode = 0
    } else {
        Write-LaunchLog "Outcome=$outcome AMAuthExited=$($startedAuth.HasExited) Cabinet=$($config.CabinetId)"
        try {
            $event = Get-WinEvent -FilterHashtable @{LogName='Application'; Id=1000; StartTime=$gameStartedAt} -MaxEvents 20 -ErrorAction Stop |
                Where-Object { $_.Properties[0].Value -eq 'wmn6r.exe' } | Select-Object -First 1
            if ($event) { Write-LaunchLog "Windows fault module=$($event.Properties[3].Value) exception=$($event.Properties[6].Value)" }
        } catch { Write-LaunchLog 'No Windows application fault details available yet.' }
        throw "WMMT6 terminated unexpectedly (exit code $exitCode, runtime ${runtime}s). See $logPath"
    }
}
catch {
    Write-LaunchLog "ERROR: $($_.Exception.Message)"
    Save-LatestWerReport $launchStarted
    $exitCode = 1
}
finally {
    if ($tapAgent -and $game.HasExited) {
        if (!$tapAgent.WaitForExit(10000)) { Write-LaunchLog 'USB reader still cleaning up.' }
        elseif ($tapAgent.ExitCode -ne 0) { Write-LaunchLog "USB reader exited with code $($tapAgent.ExitCode)." }
    }
    Stop-WmmtWifiSession $wifiSession
    [WmmtExitMonitor]::Stop()
    Stop-BorderlessSession $borderlessState
    if ($startedAuth -and -not $startedAuth.HasExited) {
        Write-LaunchLog "Stopping launcher-owned AMAuth process $($startedAuth.Id)."
        Stop-Process -Id $startedAuth.Id -Force -ErrorAction SilentlyContinue
    }
    Stop-ProcessAtPath 'muchacd' $muchaExe
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}

exit $exitCode
