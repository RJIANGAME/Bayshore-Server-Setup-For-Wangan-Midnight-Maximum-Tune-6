# Bayshore for Wangan Midnight Maximum Tune 6

A Windows setup kit for one Bayshore server and up to four player PCs on a private LAN. This guide covers **Japanese WMMT6 1.03.04**. WMMT6R and 6RR require different files.

## TeknoParrot 2.0 client setup

The v1.8.15 client setup uses BanaTap for Japanese WMMT6 1.03.04. Option 1 installs the verified `bngrw.dll` beside the game and keeps a backup of the previous reader. A valid manual card.ini takes priority over the saved setup identity. Use C for that card or the phone reader for a separate NFC identity.

Extract the new client ZIP over your existing setup, keeping your backups. Run option 1, then option 2. On the server, Players & cars → Delete Player previews affected records and creates a mandatory backup. Close all games before deletion.

**Client v1.8.15** includes a clean revision 26 template and verified offline OpenParrot archive. See the [audit and clean-PC checklist](client-setup/PORTABILITY.md).

Run option 1 with TeknoParrot closed. Select your local executables. The new installer creates a separate WMMT6-BayshoreLAN entry and preserves the stock profiles. Open the LAN entry in TeknoParrot to configure a wheel or controller, save, close the UI and play through option 2.

Unbound profiles receive keyboard defaults. Steer with A/D, accelerate with W, brake with Space, shift with Q/E or 1–6, change view with Tab and toggle interruptions with I. C reads the local manual card. Never copy another player's profile or card files.

Option 2 uses a centered 16:9 borderless window. Black bars fill any unused space while the game has focus. Alt+Tab works without an always-on-top backdrop. Setup requests 1920×1080 in the LAN profile and leaves the Windows desktop unchanged. Older OpenParrot builds may ignore this setting. Profile migration and rendering still need in-game verification.


### Player input and USB checks

Run option 1 once after updating. No profile selection is needed. Option 2 checks the separate LAN input JSON before starting the isolated runtime. Newer valid isolated bindings take priority. Replaced input files have a .before-sync.bak backup. In WMMT6-Launch-Logs look for Input bindings and Input API. The default virtual keys are Gas=87 (W) and Test=112 (F1). These values confirm saved mappings only.

**Upgrading to 1.8.15** — run option 1 on both PCs. This replaces the two out-of-range DirectInput keyboard mappings. Use different cabinet numbers. Option 2 checks the game PCB ID and logs peer multicast on diagnostic UDP 50766. After 30 seconds with both players running, compare WMMT6-Launch-Logs on both PCs. A peer message confirms one direction of diagnostic traffic only. If peers are missing, check the Wi-Fi guest network, client isolation and multicast filtering. Try both PCs on Ethernet to isolate Wi-Fi issues.

Close WMMT6 and TeknoParrot. Run **option 1** to repair old Up/Down presets, enable the IC reader and configure Windows ADB. Steering remains A/D. Existing custom bindings are preserved.

Setup downloads verified Android Platform Tools from Google if missing. For offline installation, place the original platform-tools-latest-windows.zip (37.0.3) in client-setup/assets. Connect one unlocked phone, approve USB debugging and keep Bayshore Tap open. Start **option 2**. Use **9** only for troubleshooting with the game closed. Skip **8** if the APK is already installed. The yellow Banapassport unavailable warning can still block play even when USB passes.

## Downloads for client v1.8.15 and server v1.8.15

| Where | Download | Open after extraction |
| --- | --- | --- |
| One server PC | [Server setup ZIP](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.15/Bayshore-WMMT6-Server-Setup-v1.8.15.zip) | `START-SERVER.bat` |
| Each player PC | [Player setup ZIP](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.15/Bayshore-WMMT6-Client-Setup-v1.8.15.zip) | `START-PLAYER.bat` |

[Release notes](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/tag/v1.8.15) · [Client and server checksums](releases/SHA256SUMS-v1.8.15.txt) · [Quick start](QUICK-START.md) · [Advanced manual](MANUAL.md)

Choose the named setup ZIPs under **Assets**. GitHub's automatic source archives contain the setup project. The server ZIP also includes the Bayshore application source, and the player ZIP includes four verified runtime assets.

**Already running a server?** Follow [Upgrade an existing installation](#upgrade-an-existing-installation) before extracting anything over it.

**Server PC** — extract the Server Setup ZIP to a permanent writable folder and double-click `START-SERVER.bat`. Approve Windows elevation if requested. Setup detects the LAN IP, installs missing components and starts services. Use the same file every day. The server needs internet during installation. Check `server-start.log` for the server IP or a startup error.

**Server controls** — options **2**, **3** and **5** request administrator access when needed. Approve Windows elevation so the menu can verify the running processes. On older versions, right-click `SERVER-MENU.bat` and choose **Run as administrator** before stopping the stack. If a PID still cannot be verified, leave it running until you identify its owner.

**E0525 with all four local checks green** — install the server update first. Close the games, stop the old stack with `SERVER-MENU.bat` → **3**, and back up the server folder. Extract the complete Server Setup ZIP over the same folder. Run `START-SERVER.bat` once and approve Windows elevation. This applies the missing TCP 50765 rule even on an existing setup. Keep your database, `.env`, runtime and player settings. The server update works with existing clients.

UDP 50765 carries terminal discovery. The game also opens a TCP connection to MaxiTerminal on port 50765. A green local check or a healthy Bayshore service on 9002 alone cannot confirm this connection. Server option **5** checks the local listener. Updated player option **3** tests TCP reachability and UDP reception. If TCP fails, check the server firewall and LAN isolation. Keep this port private to the LAN.

If startup fails, check `server-start.log`. A busy TCP 9002 means another process may own the service. Check the reported PID and any auto-starting server or watchdog. For terminal errors see `server-terminal-setup\maxiterminal.err.log`. A bind error can indicate a TCP or UDP 50765 conflict. An unreachable network error points to the LAN adapter or multicast route.

**If v1.8.4 stopped at Prisma P1000**, close setup. Keep your existing folder and back it up. Extract the full Server Setup ZIP into that folder so the new `START-SERVER.bat` replaces the old one. Keep `server\.env`, `server\.data`, `server\.runtime` and `server\config.json` together. Run `START-SERVER.bat` again. Your v1.8.4 players can stay as they are.

The server checks its own PostgreSQL data directory. If the saved port is busy, it selects a free loopback port from 15432–15463 and updates both `POSTGRES_URL` and `POSTGRES_PORT` in `server\.env`. The previous file is saved privately beside it. Do not upload these files. Other PostgreSQL installations keep running. If the bundled cluster itself rejects the password, restore the matching `.env` from your backup. Setup never resets an existing password or deletes saves.

**Interrupted v1.8.1 or v1.8.2 setup** — close the old installer, back up the folder and extract the full Server Setup ZIP into it, beside the old `START-SERVER.bat`. Allow replacement of package files. Keep the existing `server\.env`, `server\.data`, `server\.runtime` and `server\config.json`. Run `START-SERVER.bat`. Setup reuses a completed build when possible.

**Automatic relay** — use the matching Client Setup ZIP on each player PC. Run player option **1** once to install the updated launcher. It registers its address when you play. Existing manual server settings are preserved. For maintenance, use `SERVER-MENU.bat`.

## Guide

1. [How the PCs connect](#how-the-pcs-connect)
2. [Prepare the PCs](#prepare-the-pcs)
3. [Install the server](#install-the-server)
4. [Configure each player](#configure-each-player)
5. [Start, verify and stop](#start-verify-and-stop)
6. [Game settings in English](#game-settings-in-english)
7. [MaxiTerminal and Wi-Fi](#maxiterminal-and-wi-fi)
8. [Player database and live garage](#player-database-and-live-garage)
9. [Backup, restore and merge](#backup-restore-and-merge)
10. [Upgrade an existing installation](#upgrade-an-existing-installation)
11. [Troubleshooting](#troubleshooting)
12. [Files and configuration](#files-and-configuration)
13. [Build and test the packages](#build-and-test-the-packages)

## How the PCs connect

```text
Server PC
  PostgreSQL  <-->  Bayshore  <-->  MaxiTerminal
                       |                |
                  game services     heartbeats
                       |                |
                 Player 1  <------>  Player 2
                         versus
```

Bayshore handles startup services and player saves. PostgreSQL stores the data on the server. One MaxiTerminal supplies terminal discovery for the whole LAN. The optional relay sends a copy of each matching terminal heartbeat directly to the listed players. During versus, cabinets also communicate with each other. A working login alone cannot confirm that race traffic gets through.

### Example network

| Device | Example IPv4 | Cabinet | What to enter |
| --- | --- | --- | --- |
| Router | 192.168.1.1 | — | Setup normally detects the gateway |
| Server | 192.168.1.20 | — | Both players enter this as the server address |
| Player A | 192.168.1.21 | 1 | Registers on launch |
| Player B | 192.168.1.22 | 2 | Registers on launch |

Use your own addresses. Reserve the addresses on the router if possible. Keep everyone on the same LAN, avoid isolated guest Wi-Fi, and start with Ethernet when diagnosing a fault.

### Ports and routes

| Traffic | Role |
| --- | --- |
| TCP 80 | ALL.Net startup |
| TCP 10082 | MUCHA authentication |
| TCP 9002 | Bayshore HTTPS game service and `/readyz` |
| TCP 5432 or 15432–15463 | Local PostgreSQL, loopback only |
| TCP 12345 | Local AMAuth to MUCHA |
| TCP 50765 | Game connection to MaxiTerminal on the server LAN address |
| UDP 50765 | Terminal and cabinet traffic, multicast group `225.0.0.1` and optional unicast relay |
| UDP 50766 | Player multicast diagnostic only |

Keep this setup private. Do not forward these ports to the internet. The [packaged compatibility key](releases/README.md) is public. Never reuse it to protect another service.

## Prepare the PCs

| PC | What you supply |
| --- | --- |
| Server | Windows x64 and internet for first setup. Portable Node.js installs automatically when needed |
| Server editor only | [Python](https://www.python.org/downloads/windows/) 3.10+ with Tkinter. No pip packages required |
| Player | Your legally obtained Japanese WMMT6 1.03.04, TeknoParrot with the WMMT6 game definition, and the Microsoft Visual C++ 2010 SP1 x64 runtime |

Neither ZIP includes the game, TeknoParrot or MaxiTerminal. Keep the original game `AMCUS` folder, including `AMAuthd.exe`, `AMConfig.ini`, `iauthdll.dll` and `MuchaBin\muchacd.exe`. Close TeknoParrot before setup.

1. Download and extract each ZIP to a permanent writable folder, for example `C:\Bayshore` or `C:\WMMT6-Player`. Keep the files together.
2. To verify a download, run the following from the download folder in PowerShell and compare the hash for each file with the corresponding player or server checksum file linked above.
   ```powershell
   Get-FileHash -Algorithm SHA256 -Path .\Bayshore-WMMT6-*-Setup-v*.zip
   ```
3. Open the player menu on each cabinet and note its LAN IPv4 address. If multiple addresses appear, choose the adapter connected to the server LAN.

<details>
<summary>Supported executable fingerprints</summary>

The setup scripts check these SHA-256 values. If a check fails, verify the executable and revision before continuing.

| File | SHA-256 |
| --- | --- |
| `wmn6r.exe` | `92F02199A44FA65A35AF3ED162B5CE5477CFC8B2E3A13CCC95936356680F1479` |
| `MaxiTerminal.exe` | `DF792DE6500F1A9836439535846B12E2391024E98097DE4E7145F29027F262AF` |

</details>

## Install the server

1. Run `START-SERVER.bat`. Windows may request administrator approval. The installer prefers a previously configured active IP, then a connected adapter with a gateway and a low interface metric. Use the server menu for a manual override if you have several networks.
2. Leave setup running while it downloads portable PostgreSQL, initializes the local database, creates configuration, installs Node dependencies, generates Prisma files, applies migrations and builds Bayshore.
3. Setup reuses a verified installation or downloads the 19.6 MB archive from the [community guide](https://github.com/kritbualad/Bayshore_WMMT6/wiki/Setup-Guide) via Pixeldrain. It checks the archive and executable SHA-256 hashes, installs only `MaxiTerminal.exe` under `server\bin\MaxiTerminal`, and writes its adapter and service URL. It also sets up Windows Firewall and the multicast route.
4. Services start automatically. Wait for the readiness message and share the displayed IP with your players. Automatic startup stops with an error if HTTP.sys occupies TCP 80.

> [!WARNING]
> Option 2 restarts the stack. Close games first. If Windows IIS occupies port 80, startup can stop IIS services and change their startup type to Manual. Use a dedicated PC if this would interrupt another site.

### Server menu

Open `SERVER-MENU.bat` for the optional numbered controls below.

| Key | Action |
| --- | --- |
| 1 | Manual setup and configuration |
| 2 | Start or restart PostgreSQL, Bayshore, MaxiTerminal, enabled relay and watchdog |
| 3 | Stop the stack, including the bundled database |
| 4 | Reconfigure MaxiTerminal and player IPs using the existing server |
| 5 | Check whether the relay recently sent to all configured addresses |
| 6 | Create a verified player database backup |
| 7 | Open the player database editor and garage |
| Q | Close the menu. Services continue running |

## Configure each player

1. Close WMMT6 and TeknoParrot. Open `START-PLAYER.bat` and choose **1**. Approve administrator access for setup.
2. Enter the **server's** IPv4 and a unique cabinet number. Select the installed `wmn6r.exe` and `TeknoParrotUi.exe` when prompted.
3. Setup validates the game, runtime assets, profile and adapter. It backs up files before replacement and configures the LAN profile, AMAuth settings, card identity, hosts entries, multicast route, firewall rules and DLL registration. It keeps TeknoParrot's installed OpenParrot DLL.
4. Wait for **WMMT6 client configuration completed successfully**. The launcher registers automatically with a new server.
5. Choose **6** to verify the cabinet number matches AMAuth. Repeat on every player PC.

| Cabinet | AMAuth `netID` | Game `mPcbId` |
| --- | --- | --- |
| 1 | 1 | 0 |
| 2 | 2 | 1 |
| 3 | 3 | 2 |
| 4 | 4 | 3 |

The game saves a zero-based number. Let setup change both values together. Keep `generated-client-identity.json` and `card.ini` unique to each cabinet. Copying a configured player folder can duplicate a card even when the cabinet numbers differ.

### Player menu

| Key | Action |
| --- | --- |
| 1 | Configure the game, network, cabinet and launcher |
| 2 | Play using the installed launcher beside TeknoParrot |
| 3 | Check for unicast heartbeats from the server relay |
| 4 | Test direct multicast with the other cabinets |
| 5 | Measure ping replies, loss and latency to another PC |
| 6 | Edit common settings in English with the game closed |
| 7 | Export a private 3D garage pack for the server |
| 8 | Install the optional Android USB reader on one connected phone |
| Q | Exit the menu |

### OpenParrot setup check

Run `client-setup\Check-OpenParrot.bat` to locate the x64 runtime without modifying any files. Setup now recognizes alternate DLL locations and can restore missing files from a verified upstream package on standard Windows installations. See [OpenParrot detection and repair](client-setup/README.md#openparrot-detection-and-repair).

### Optional USB phone reader

On main, the Windows NFC reader starts invisibly with **2** and exits with WMMT6. Keep the Android app open over USB. At the card prompt press **C** for your manual card or tap a tag once for a stable virtual identity. The agent temporarily swaps card.ini during delivery and restores it afterward. No enrollment or client card list is required. Manage players on the server.

Old manager links are ignored, so a previously linked tag may open a new player. Keep your backups. See the [USB reader guide](phone-reader/README.md).  When building an updated package, pass the directory containing the new EXE and APK to scripts/build_setup_packages.py with --tap-dir.

## Start, verify and stop

**Start.** Run `START-SERVER.bat` and wait for readiness. With the relay enabled, check server **5**, then player **3** on each cabinet. On a new multiplayer setup, run player **4** together before playing.

**Play.** Choose player **2** or run `WMMT6-Launch.bat` beside TeknoParrot. The launcher checks Bayshore and network routes, starts AMAuth separately, then starts WMMT6 through TeknoParrot. It centers a 16:9 borderless window without changing desktop resolution.

**Verify.** Check the terminal link and game service, load a known card, and confirm the expected car appears. After a completed save, reopen the card and verify the progress. Test versus with two cabinets before adding more.

**Stop.** Exit each game normally with Esc. Wait for saves to finish. Use server **3** before shutting down Windows or moving files.

## Game settings in English

Close WMMT6 and TeknoParrot. Open **START-PLAYER.bat → 6** to change common settings
without navigating the Japanese Service menu. Choose **Save settings** and launch the game again.

![English game settings showing cabinet status, audio, credit costs and the backup button](docs/game-settings.png)

The editor verifies the saved cabinet number against AMAuth. Change the number with
**player option 1** so both values stay synchronized. **Restore backup** previews the previous
editable values. Save to apply them. The editor preserves calibration and card identity.
It does not translate the game or change server pricing.

The editor reads `TP\setting.lua.gz`. If it cannot locate the installation, select `wmn6r.exe`. It offers free play, steering force feedback, game and demo volume (0–6), and four credit costs (1–9). Missing, duplicate and out-of-range settings stay untouched. The previous file is saved as `TP\setting.lua.gz.bayshore.bak`. Use the in-game Service menu for hardware calibration if needed.

## MaxiTerminal and Wi-Fi

**Automatic registration.** On a trusted LAN, the relay listens on TCP 50767 for up to four player addresses. It uses the connecting IP. The launcher renews every 30 seconds and idle registrations expire after 150 seconds. Player option 3 also registers for its test. Terminal heartbeats use UDP 50765. An idle relay can be ready before a player joins.

**Change the relay list.** With games closed, select server **3 → 4 → 2**. Option 4 reuses a verified installed terminal. Type `AUTO` for automatic registration, enter the complete updated list, press Enter to keep the active list, or enter `NONE` to disable unicast. Only one MaxiTerminal should run on the LAN.

**Check the path that failed.**

| Test | What counts as success | What it measures |
| --- | --- | --- |
| Server 5 | Recent successful sends to all listed IPs | Server activity, without a delivery acknowledgement |
| Player 3 | TCP 50765 connects and three matching heartbeats arrive in 12 seconds | Unicast receipt on this player. Skip when using native multicast alone |
| Player 4 | Every screen sees every other cabinet, with distinct IDs and steady packets | 30 seconds of multicast on a separate test port |
| Player 5 | Consistent round trips to a peer | ICMP reachability. Some PCs block ping |

Close games before tests 3 and 4. They request temporary inbound firewall rules. Let them finish so the rules are removed. After an interruption, check for leftover `Bayshore-Diagnostic-` rules. The packet test counts gaps only between the first and last packets it received. Repeat the test if start times differed.

**Recovery.** Startup waits up to 20 seconds for relay activity. The watchdog normally checks every 10 seconds. It treats a relay send older than 15 seconds as stale. Three failed relay checks trigger a relay-only restart, at most once per minute. Repeated core service failures trigger full recovery. Idle restarts are off by default. See [watchdog settings](server-terminal-setup/README.md).

**Wi-Fi.** The launcher requests streaming mode and pauses background scans on supported adapters during play. It releases those requests on exit. Set `WifiSession` to `false` in `WMMT6-Launch.json` to compare. These settings cannot overcome router isolation or packet loss between players.

## Player database and live garage

On the server, choose **7** with Python 3.10+ and Tkinter installed. Select a player and car,
then click the preview to expand it. The gauges update while you edit. Choose **Reset form**
to discard edits or **Save car** to review the old and new values before writing.

![Garage showing a sample car with power changed from 12 to 16 before saving](docs/garage-preview.png)

The example uses fictional data. The built-in car is an illustration. Choose **Use car image**
in the expanded window to attach your own PNG. The editor does not render game models or parts.

Search by player ID, access code, card ID or car name. Browse results in pages of 100. Select the account carefully before changing a ban flag. Avoid editing while the cabinet is saving. The editor rejects stale changes to the edited fields. Keep **Backup before writes** enabled.

**Table browser** supports sorting, exact and literal searches, page CSV export and guarded row edits. Tables without primary keys are view-only. **SQL console** starts read-only. Write mode requires explicit selection and confirmation. See the [database editor guide](database-editor/README.md).

### Optional 3D models, parts and mode stats

The [garage tools](database-editor/GARAGE.md) are included in both setup ZIPs. **The server does not need a copy of the game.**

1. **Player** — choose **7** in `START-PLAYER.bat` with Python 3.10+ and Tkinter. Select your own game installation and save the private `.wmgarage` pack. Transfer it to your server and keep it out of Git. Skip this step if you already have a pack.
2. **Server** — open **7**, select a player and car, and click the dashboard. **Game modes** shows Story, Versus, Ghost and Time Attack data without a pack.
3. Choose **3D model & parts → Open pack**. Confirm the car and wheel set, then open the browser preview. Drag to orbit, scroll to zoom and try different parts. Reopen from the editor to reload the car.

![Example of saved game mode statistics using fictional records](docs/game-modes.png)

The viewer uses local meshes and supported textures. It approximates lighting and part selection. Some vehicles and details may be unavailable. Changes in the 3D viewer are visual only. The garage viewer includes no WMMT6 game files or player data.

## Backup, restore and merge

| Goal | Tool | Effect |
| --- | --- | --- |
| Save a copy | Server **6** or `Backup-Player-Data.bat` | Creates and verifies a PostgreSQL dump in the package's `backups` folder |
| Replace all players | `Restore-Player-Data.bat` | Choose a trusted dump and type `RESTORE`. This replaces the destination database |
| Add new cards | `Merge-Player-Data.bat` | Choose a trusted dump and type `MERGE`. Existing destination cards remain unchanged |

Before restore or merge, close games and make a separate backup. Both tools preserve terminal configuration and create a safety dump. Leave PostgreSQL and Windows running until the tool finishes. Confirm services restarted and test a known card before deleting any safety copies.

Merge requires matching migration sets. It imports new players, cars, associated items and supported records. Global rankings, crowns, rival history and other venue-wide data stay with the destination. See [exact merge scope](server-tools/README.md). Store copies of local garage images, client identities and configuration separately from database dumps.

## Upgrade an existing installation

1. Exit games, back up saves with server **6**, stop with **3**, and close the editor. Extract updates to a separate staging folder.
2. Merge the full server ZIP into the stopped installation. Keep the database, .env, .runtime, server configuration, terminal settings and backups. Preserve any custom code separately. Run `START-SERVER.bat`. Existing static relay settings stay active. To switch, use `SERVER-MENU.bat` → **3 → 4**, type `AUTO`, then start again.
3. On each player, update the client files and keep that PC's generated identity, player-local.json and custom settings. Run player **1** again to deploy the new launcher.

## Troubleshooting

| Symptom | Check first |
| --- | --- |
| Missing server folder or client assets | Extract the named release ZIP, keeping the folder structure intact |
| Unsupported file hash | Check revision and executable fingerprints above. Restore a compatible installation |
| Missing profile or DLL registration failure | Check GameProfiles/WMMT6.xml in the selected UI. Check the original AMCUS files and Visual C++ 2010 SP1 x64 runtime |
| E0517 | Leave `DriveSerial` on `AUTO`. Check the matching AMAuth identity in the [client guide](client-setup/README.md) |
| Server offline | Check the address, services, port conflicts and Windows Firewall. Inspect the server logs |
| Terminal link stays NG | Confirm exactly one terminal, the correct adapter and UDP 50765. Check server **5** and player **3** if using the relay |
| Race returns to Story Mode | Check unique cabinet IDs. Run **4** simultaneously on all players, inspect gaps, disable guest isolation on your private LAN and compare Ethernet |
| Game closes to Windows | Inspect `WMMT6-Launch-Logs` beside TeknoParrot for the exit code, AMAuth status and fault module |
| Player IP changed | Rerun player **1** and update the server relay list with **3 → 4 → 2** |
| Editor cannot connect | Confirm Python with Tkinter, the correct server folder, PostgreSQL and the existing `.env` |
| Stale save refused | Reload the player, compare the latest values and reapply only intended changes |

On the Japanese startup screen, `チェック中` means checking, `オフライン` means offline, `湾岸ターミナルリンク状況` is the terminal link and `ゲームサーバー接続チェック` is the game server check. `NG` means the check failed.

## Files and configuration

Paths below refer to extracted packages. A flat server installation may keep application files at the package root instead of under `server`.

| Path | Purpose |
| --- | --- |
| [server-setup](server-setup) | Validates Node.js, server files and LAN address. Calls bundled installation and firewall scripts |
| `server\scripts`, `server\src`, `server\prisma` | Application setup, source and database migrations in the server ZIP |
| `server\.env`, `server\config.json` | Local database credentials, service ports and server address |
| `server\.runtime`, `server\.data` | PostgreSQL binaries, live data and service logs |
| [server-terminal-setup](server-terminal-setup) | Terminal installation, combined startup, shutdown, relay, network tests and watchdog |
| `server-terminal-setup\server-terminal.json` | Installed paths, server IP, relay targets and recovery settings |
| `server-terminal-setup\terminal-relay.log`, `watchdog.log` | Recent relay sends, errors and recovery attempts |
| [client-setup](client-setup) | Profile configuration, network tests, settings UI and launcher source |
| `client-setup\client-config.json` | Setup prompts and overrides. Leave `AdapterIp`, `RouterIp`, `ProfileName` and `DriveSerial` on `AUTO` unless diagnosing a specific issue |
| `client-setup\player-local.json`, `generated-client-identity.json` | Per-PC launcher location, network settings and private card identity |
| [client assets](client-setup/assets/README.md) and [third-party notices](client-setup/third-party/README.md) | Hashes, licenses and source patch history |
| [server-tools](server-tools) | PostgreSQL backup, restore and merge scripts |
| [database-editor](database-editor) | Python/Tkinter editor, illustration and regression tests |
| [scripts](scripts) | ZIP builder, clean client defaults and network tests |
| [docs](docs) and [releases](releases) | Screenshots, packages, checksums and release notes |

Keep credentials, database dumps, card identifiers, local images and runtime files out of Git. Remove private values before sharing logs.

## Build and test the packages

For developers, clone this repository and use a clean compatible Bayshore application tree. The extracted `server` directory from the matching server ZIP is one suitable input. The player ZIP supplies the verified assets. Use separate input files and a new version to avoid overwriting the release you are testing.

```powershell
# Run from the repository root with Windows PowerShell and Python 3.10+.
powershell.exe -NoProfile -File .\scripts\Test-Network.ps1
powershell.exe -NoProfile -File .\client-setup\tests\Test-Client-Setup.ps1
powershell.exe -NoProfile -File .\client-setup\tests\Test-GameSettings.ps1
py -3 .\database-editor\test_editor.py -v

py -3 .\scripts\build_setup_packages.py --setup-root . --bayshore-root C:\Build\server --asset-zip .\releases\Bayshore-WMMT6-Client-Setup-v1.8.15.zip --tap-dir C:\Build\BayshoreTap --runtime-zip C:\Build\OpenParrotx64.zip --version 1.8.15
```

The builder verifies the four asset hashes, packages the two roles, checks the ZIPs and writes a checksum manifest under `releases`. Inspect the file lists before publishing. Test extracted packages on separate PCs, including card persistence and a complete versus race. The offline tests do not exercise a real LAN or live player saves.

For manual builds, architecture, dependencies and recovery procedures, see [MANUAL.md](MANUAL.md). For the shortest installation checklist, see [QUICK-START.md](QUICK-START.md).
