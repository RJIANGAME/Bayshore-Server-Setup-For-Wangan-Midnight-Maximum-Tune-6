# Client portability inventory and audit baseline (1.8.10)

| Component | Inputs and dependencies | Finding |
|---|---|---|
| START-PLAYER, Configure-Client, Check-OpenParrot, Player | Extracted writable directory, Windows x64 PowerShell 5.1, elevation for writes, WinForms picker, NetTCPIP, NetSecurity, DNS client | Explicit selection avoids guessing between copies. JSON defaults prompt for LAN server and cabinet. Generated launcher paths are local. |
| Configure-Client, GameSettings and common helper | Japanese wmn6r.exe 1.03.04, AMCUS AMAuthd, iauthdll, AMConfig, MuchaBin/muchacd, code page 932, VC++ 2010 SP1 x64, regsvr32 | Hash and INI checks precede changes. Cabinet 1-4 maps to mPcbId 0-3. Settings editor needs an installed game. |
| BayshoreProfile, Keyboard | TeknoParrotUi.exe with XML GameProfiles, optional Metadata, InputBindings, GameSetup | Old preflight required UserProfiles. Revision 31 branch required a second revision 26 backup with identical GamePath. Both stock and LAN controls were overwritten. |
| OpenParrot.Common, Test-OpenParrot | x64 PE, embedded AMAuth serial, compatible loader and companion DLLs | Previously accepted arbitrary nested locations, missed incomplete sets and refused cores repair. Remote ZIP fetch failed on PC 2. No script loads a duplicate DLL at UI root. |
| Assets and third-party | Hash-checked BanaTap bngrw.dll, setting.lua.gz, server_wangan.crt and key, license and reader source | Game reader and runtime reader have different destinations. Shared LAN credentials are unsuitable for public deployment. Legacy patches are reference only. |
| Launch BAT, PS1, Client.Common, network tests | Hosts, firewall, multicast route, adapter, gateway, Windows WLAN API on Wi-Fi, server and relay, window APIs | Launcher checks hash and active IP. Optional isolated runtime only with use-backup.flag. Launch logs and user data must stay local. |
| Phone reader and garage | Optional APK, USB debugging and adb, Windows agent, Python for optional export | Independent of keyboard play. Server owns saves and MaxiTerminal. |
| Package builder | Python, source tree, verified asset ZIP, optional Tap binaries, server snapshot for combined build | Defaults replace workstation JSON. Old file allowlist omitted arbitrary XML. Backups, cards, logs and local launch JSON must stay excluded. |

No fixed development drive was found in production client PowerShell. Saving resolved paths locally is required. Rerun setup after moving an installation. The screenshots establish a download failure and profile rejection. They do not establish which input backend the running UI uses or why keyboard events failed.

## 1.8.11 implementation and test report

Option 1 checks the Windows environment, server route, cabinet, selected executables, game hash, AMCUS, runtime and assets. It accepts the stock GameProfiles/WMMT6.xml definition for revisions 26 and 31. Revision 31 can have an empty ProfileName. A verified clean revision 26 schema supplies both LAN XML files. Previous user backups are unnecessary. Settings are resolved on the target machine. Local LAN controls take priority, followed by compatible local stock controls. Unbound profiles receive keyboard bindings for DirectInput and Raw Input. UI 2 also gets a numeric InputBindings JSON preset when no saved bindings exist. The dedicated metadata entry is created from installed metadata when available.

Setup uses a matching four-file runtime set. The pinned archive identifies the supported build by content. A complete known legacy set can stay installed. A mismatched component stops setup. The UI root requires no additional DLL according to the installation paths. Confirm the actual loaded path in WMMT6-Launch-Logs during live testing.

Install-Files.ps1 applies the validated plan. Setup checks the saved launcher, game path, cabinet settings, runtime and reader before and after Windows integration. An ordinary failure restores tracked files. Empty directories may remain. Windows firewall, route and COM changes are outside file rollback. After a power interruption, close both applications and rerun setup. A missing half of a valid profile pair is regenerated. For damaged files inspect backups/<run>/files.jsonl and restore the listed copies before retrying. Do not share backups or card.ini.

The console prints a transcript path under %TEMP% and a shorter .summary.txt on caught failures. Review the summary for local paths or addresses before sharing. Keep the transcript private.

### Automated checks

From an extracted ZIP run each tests/Test-*.ps1 under Windows PowerShell 5.1. Pass -Archive pointing at assets/OpenParrotx64.zip to Test-OpenParrot. Test-Portable uses temporary directories and simulated accounts, XML definitions and AMCUS input. It exercises runtime repair, XML and JSON controls, changed paths, partial profiles, rollback, file deployment, repeated setup, cabinet values 1 through 4 and local card retention. Other tests cover runtime rejection, settings, multicast route simulation, window geometry and exit classification. Read-only option 1 passed on the existing setup and in a separate UI folder containing just the UI executable, stock definition and a launch JSON for test inputs. This check reused the existing game and Windows prerequisites. No clean Windows machine or live game was used for these checks.

### Live acceptance checklist (pending)

- [ ] Extract on a clean Windows account with a fresh UI, no user XML, no backups and no manually installed OpenParrot. Run option 1. Check the completion message and stock file hashes.
- [ ] Check that the LAN entry appears in TeknoParrot. Bind a controller there, save, close the UI and rerun setup. Confirm the bindings persist. Repeat on a second Windows account.
- [ ] Start option 2 and verify the loaded DLL path, 16:9 window, focus switching and keyboard controls including A/D, W, Space, Q/E and C. Check wheel and pedal response separately.
- [ ] Check option 3, server readiness, ALL.Net and actual game requests. Verify C and NFC independently, finish a race, restart and confirm the same player and saved progress.
- [ ] Assign different cabinet numbers on two machines. Confirm matching Service IDs and AMAuth netID. Run option 4 on both, then complete a Wi-Fi VS race. Setup cannot establish uniqueness across offline PCs.
- [ ] Test power interruption and recovery on a disposable installation. Check Windows integration separately after failure.
