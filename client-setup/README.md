# Universal WMMT6 Client Configurator

Open **START-PLAYER.bat** one folder up. Use 1 for setup, 2 to play, 3 for relay reception and 4 to test multiplayer together before launching. Choose **6** for English game settings. See QUICK-START.md for upgrades.

This folder configures a legally obtained Japanese WMMT6 1.03.04 client to use a separate Project Asakura Bayshore server. The client computer does not need Node.js, PostgreSQL, or a full Bayshore server checkout.

Use the **1.8.15 client ZIP**. Extract it separately on each PC, close the game, and run `Configure-Client.bat` as administrator. Choose different cabinet numbers (1, 2, 3, or 4), then launch with `WMMT6-Launch.bat` beside TeknoParrot. Users upgrading from 1.7 or earlier must rerun setup on each PC.

v1.7.0 fixes the cabinet selector: selection 1 writes game `mPcbId=0`, selection 2 writes `mPcbId=1`, and so on. Previous packages only changed AMAuth `netID`, leaving every game at cabinet 2. Setup now changes both and preserves existing calibration, credits, audio, and other Service settings. Esc closes the game normally without the CMD launch-failed message; native crashes remain failures with diagnostics.

## English game settings

Close the game and TeknoParrot and select player option 6. The editor reads
`TP\setting.lua.gz` beside the configured game, or prompts for `wmn6r.exe`.
Choose **Save settings** to apply changes next launch. The previous file is saved
as `TP\setting.lua.gz.bayshore.bak`. Restore backup loads the previous editable
values into the window. Save to apply or cancel to discard.

The editor offers audio levels 0–6 and credit costs 1–9. These are conservative
editor limits. Missing, duplicate and out-of-range settings stay untouched.
The force feedback toggle changes the game flag only. Wheel software and hardware
must also support it. Keep server pricing consistent. Use option 1 to change
cabinet number and the Japanese Service menu for hardware calibration if needed.

## What setup asks for

1. The Bayshore server IPv4 address, such as `192.168.0.25`.
2. A unique drive cabinet number from 1 through 4.
3. The client's WMMT6 `wmn6r.exe`.
4. The client's `TeknoParrotUi.exe`.

The server address is validated before setup continues. The active client IPv4 address and default gateway are detected automatically unless explicit values are placed in `client-config.json`.

## Required assets

The release ZIP includes four verified Bayshore-specific assets: `bngrw.dll`, `setting.lua.gz`, and the certificate/key pair. Setup preserves existing OpenParrot files. If the x64 runtime is absent from a standard installation, setup verifies the packaged TeknoGods archive. Setup checks the entire client, every asset, AMCUS configuration, the stock WMMT6 definition, client identity, and network adapter before modifying anything.

Every SHA-256 listed in [assets/README.md](assets/README.md) is verified before changing the client. No runtime file, certificate, or key needs to be selected separately when using the release ZIP.

The WMMT6 game folder must already contain its original `AMCUS` directory, including `AMAuthd.exe`, `AMConfig.ini`, `iauthdll.dll`, and `MuchaBin\muchacd.exe`.
The x64 Microsoft Visual C++ 2010 SP1 runtime (`MSVCR100.dll`) is also required by `iauthdll.dll`; setup checks it during preflight.

## Run

1. Close WMMT6 and TeknoParrot.
2. Right-click `Configure-Client.bat` and select **Run as administrator**.
3. Enter the Bayshore server IPv4 address.
4. Select the correct `wmn6r.exe` and `TeknoParrotUi.exe` when prompted.
5. Wait for `WMMT6 client configuration completed successfully`.
6. Start Bayshore and the single server-side MaxiTerminal.
7. Run `WMMT6-Launch.bat` from the selected TeknoParrot root.

## What is configured

- automatic detection of the installed x64 OpenParrot runtime and missing-file repair;
- the verified BanaTap reader for WMMT6 1.03.04;
- WMMT6 network certificates;
- Shift-JIS-safe `AMConfig.ini` changes for MUCHA;
- automatic matching of AMAuth `serialID` to the `280811...` auth identity embedded in OpenParrot;
- `WritableConfig.ini` with a unique cabinet `netID` from 1 through 4;
- the matching game Service cabinet number in `TP\setting.lua.gz` (`mPcbId` 0 through 3);
- a persistent, unique client/card identity;
- the dedicated LAN user profile, automatically corrected with the selected game path, single-executable launching, terminal emulation, card access, the active client adapter, the real router, `WhiteScreenFix=1`, and `Windowed=1`;
- Windows hosts entries for ALL.Net;
- the `225.0.0.1/32` multicast route on the active adapter;
- scoped Windows Firewall rules;
- `iauthdll.dll` registration;
- `WMMT6-Launch.bat` and its helper/config beside `TeknoParrotUi.exe`.

The launcher starts AMAuthd separately, then opens the game in a normal window and removes its frame. It fits a centered 16:9 picture on the monitor without changing desktop resolution. Black bars hide when you switch apps or minimize. The launcher leaves other apps in front until you return. Older OpenParrot builds that crash in windowed mode can use Windowed=0 as a fallback.

Setup backs up and removes the obsolete independent `WMMT6-Borderless.*` helper from the selected TeknoParrot root. Its aspect-preserving behavior is now built into `WMMT6-Launch.bat`, avoiding two launchers competing for AMAuth or the game window.

Existing files are backed up under `client-setup\backups` before replacement. Do not copy `generated-client-identity.json` or `card.ini` between active cabinets.

For simultaneous play, every computer must use a different cabinet number: cabinet 1 uses `netID=1` and `mPcbId=0`, cabinet 2 uses `netID=2` and `mPcbId=1`, and so on. Use player option 6 to check the cabinet number and AMAuth match. A different card ID or drive serial does not replace this requirement. If two clients were configured with an older package, update the package and rerun `Configure-Client.bat` on each computer, selecting a different cabinet number. Only one MaxiTerminal instance should run for the venue.

If versus starts but returns to Story Mode selection, check duplicate cabinet numbers and the connection between the player PCs. Use the same LAN and Ethernet for the most reliable test. Wi-Fi multicast loss, latency spikes, guest networks, and client isolation can interrupt versus even while Bayshore and MaxiTerminal remain healthy. The server terminal relay carries terminal heartbeats only; it cannot repair a dropped race connection. Use player option 5 on each PC against the other PC to inspect packet loss and latency. ICMP replies alone do not prove game UDP traffic works.

The supported OpenParrot source contains an AMAuth/terminal identity of `280811990002` and a separate drive-dongle identity beginning with `280813`. `AMCUS\WritableConfig.ini` requires the `280811...` identity. Setup detects that embedded value and writes it automatically. Using `280813...` causes startup error E0517 after ALL.Net and before MUCHA. Leave `DriveSerial` as `AUTO` unless diagnosing a custom build; an explicit value is rejected when it differs from the DLL.

MaxiTerminal is not installed on each client. Normally, one compatible MaxiTerminal instance runs on the server or another designated computer on the same LAN.

## Supported version

This package accepts only the known WMMT6 1.03.04 `wmn6r.exe` hash. It does not support WMMT6R or WMMT6RR.
The configurator refuses the known crashing custom OpenParrot hashes from v1.1.7-v1.2.0. Restore OpenParrot with TeknoParrot's updater or a clean TeknoParrot backup before running the current package.
The package never scans for or automatically selects a ROM when `GamePath` is `SELECT` (the default).

The multicast route is created as an on-link route (`NextHop 0.0.0.0`). Setup
uses the modern Windows networking command first and automatically falls back
to persistent `netsh` or `route.exe` syntax on Windows versions that reject it.

`iauthdll.dll` is registered from its AMCUS working directory. If Windows
rejects re-registration, setup accepts an existing COM registration only when
the registered DLL exists and its SHA-256 matches the selected client's DLL.

## OpenParrot detection and repair

Use Check-OpenParrot.bat to inspect the runtime. Option 1 verifies the pinned archive and fills missing files in OpenParrotx64 for legacy installations or cores\OpenParrotx64 for UI 2. It leaves mismatched binaries untouched. Keep the four components as one version. Do not copy a second DLL to the UI root.

The verified default archive is [OpenParrotx64.zip](https://github.com/teknogods/OpenParrot/releases/tag/OpenParrotx64). Its SHA-256 is 7DA6B385B670734447FC1A56A13FB28361D517B0A4D7A56B24B2EC5C156AE5C0. If missing, setup attempts the pinned download. A complete extracted ZIP works without downloading this dependency.

See [portability and testing](PORTABILITY.md) for the supported profiles, controls, verification status and recovery steps.

### Player input and USB checks

Run option 1 once after updating. No profile selection is needed. Option 2 checks the separate LAN input JSON before starting the isolated runtime. Newer valid isolated bindings take priority. Replaced input files have a .before-sync.bak backup. In WMMT6-Launch-Logs look for Input bindings and Input API. The default virtual keys are Gas=87 (W) and Test=112 (F1). These values confirm saved mappings only.

**Upgrading to 1.8.15** — run option 1 on both PCs. This replaces the two out-of-range DirectInput keyboard mappings. Use different cabinet numbers. Option 2 checks the game PCB ID and logs peer multicast on diagnostic UDP 50766. After 30 seconds with both players running, compare WMMT6-Launch-Logs on both PCs. A peer message confirms one direction of diagnostic traffic only. If peers are missing, check the Wi-Fi guest network, client isolation and multicast filtering. Try both PCs on Ethernet to isolate Wi-Fi issues.

Close WMMT6 and TeknoParrot. Run **option 1** to repair old Up/Down presets, enable the IC reader and configure Windows ADB. Steering remains A/D. Existing custom bindings are preserved.

Setup downloads verified Android Platform Tools from Google if missing. For offline installation, place the original platform-tools-latest-windows.zip (37.0.3) in client-setup/assets. Connect one unlocked phone, approve USB debugging and keep Bayshore Tap open. Start **option 2**. Use **9** only for troubleshooting with the game closed. Skip **8** if the APK is already installed. The yellow Banapassport unavailable warning can still block play even when USB passes.
