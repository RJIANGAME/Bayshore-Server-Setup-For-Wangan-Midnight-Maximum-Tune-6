# Bayshore WMMT6 LAN setup | client 1.8.15, server 1.8.15

Use Japanese WMMT6 1.03.04, one server PC and a separate Windows PC per player.
Extract the ZIPs before opening the menus. Keep the folders together.

| PC | Open | First time | Daily |
| --- | --- | --- | --- |
| Server | START-SERVER.bat | Automatic installation and start | Open again to start |
| Player | START-PLAYER.bat | 1 sets up this cabinet | 2 plays |

**Server PC** — extract the Server Setup ZIP to a permanent writable folder and double-click `START-SERVER.bat`. Approve Windows elevation if requested. Setup detects the LAN IP, installs missing components and starts services. Use the same file every day. The server needs internet during installation. Check `server-start.log` for the server IP or a startup error.

**Server controls** — options **2**, **3** and **5** request administrator access when needed. Approve Windows elevation so the menu can verify the running processes. On older versions, right-click `SERVER-MENU.bat` and choose **Run as administrator** before stopping the stack. If a PID still cannot be verified, leave it running until you identify its owner.

**E0525 with all four local checks green** — install the server update first. Close the games, stop the old stack with `SERVER-MENU.bat` → **3**, and back up the server folder. Extract the complete Server Setup ZIP over the same folder. Run `START-SERVER.bat` once and approve Windows elevation. This applies the missing TCP 50765 rule even on an existing setup. Keep your database, `.env`, runtime and player settings. The server update works with existing clients.

UDP 50765 carries terminal discovery. The game also opens a TCP connection to MaxiTerminal on port 50765. A green local check or a healthy Bayshore service on 9002 alone cannot confirm this connection. Server option **5** checks the local listener. Updated player option **3** tests TCP reachability and UDP reception. If TCP fails, check the server firewall and LAN isolation. Keep this port private to the LAN.

If startup fails, check `server-start.log`. A busy TCP 9002 means another process may own the service. Check the reported PID and any auto-starting server or watchdog. For terminal errors see `server-terminal-setup\maxiterminal.err.log`. A bind error can indicate a TCP or UDP 50765 conflict. An unreachable network error points to the LAN adapter or multicast route.

**If v1.8.4 stopped at Prisma P1000**, close setup. Keep your existing folder and back it up. Extract the full Server Setup ZIP into that folder so the new `START-SERVER.bat` replaces the old one. Keep `server\.env`, `server\.data`, `server\.runtime` and `server\config.json` together. Run `START-SERVER.bat` again. Your v1.8.4 players can stay as they are.

The server checks its own PostgreSQL data directory. If the saved port is busy, it selects a free loopback port from 15432–15463 and updates both `POSTGRES_URL` and `POSTGRES_PORT` in `server\.env`. The previous file is saved privately beside it. Do not upload these files. Other PostgreSQL installations keep running. If the bundled cluster itself rejects the password, restore the matching `.env` from your backup. Setup never resets an existing password or deletes saves.

**Interrupted v1.8.1 or v1.8.2 setup** — close the old installer, back up the folder and extract the full Server Setup ZIP into it, beside the old `START-SERVER.bat`. Allow replacement of package files. Keep the existing `server\.env`, `server\.data`, `server\.runtime` and `server\config.json`. Run `START-SERVER.bat`. Setup reuses a completed build when possible.

**Automatic relay** — use the matching Client Setup ZIP on each player PC. Run player option **1** once to install the updated launcher. It registers its address when you play. Existing manual server settings are preserved. For maintenance, use `SERVER-MENU.bat`.

## First installation

1. Start the server as above and wait for readiness. Keep all PCs on the same private LAN.
2. Close TeknoParrot and the game. On each player choose 1, enter the server IP,
   choose a unique cabinet number from 1 to 4, and select wmn6r.exe and TeknoParrotUi.exe.
   The updated launcher registers with the server automatically.
3. Before launching, run the checks below. Choose player option 2 to play.
   Use player option 6 before launch to verify the cabinet and AMAuth match. Close games
   before stopping or restarting the server. Closing the menu leaves services running.

## Game settings in English

With the game and TeknoParrot closed, choose player 6. If prompted, select wmn6r.exe.
Edit free play, steering force feedback, game or demo volume and credit costs.
Save settings to apply at next launch. The last backup is TP\setting.lua.gz.bayshore.bak.
Restore backup loads only the supported fields. Choose Save settings to commit or Cancel to discard.
Use player 1 to change cabinet number. Keep credit costs consistent with MaxiTerminal.

## Diagnose the right connection

| Symptom | Check | Next action |
| --- | --- | --- |
| Server cannot confirm sends | Server 5 | Check terminal-relay.log, server adapter and UDP 50765. Stop, configure with 4 and start again. |
| Waiting for Wangan Terminal | Player 3 with game closed | Expect three unicast heartbeats in 12 seconds with relay enabled. Check TCP 50767 and UDP 50765 on the LAN. Native multicast alone will not pass. |
| Race starts then returns to Story Mode | Player 4 on every PC together | Compare every screen. Each should see every other cabinet, with unique IDs, no missing packets and steady intervals. |
| Game closes to Windows | WMMT6-Launch-Logs beside TeknoParrot | Review exit code, fault module and AMAuth status. Keep logs private. |

Player checks 3 and 4 request administrator access for a temporary inbound Windows
Firewall rule scoped to PowerShell and the test port. Let the check finish so it can
remove the rule. If interrupted, check for leftover Bayshore-Diagnostic- rules.

Player 4 samples the game multicast group on a separate UDP port (50766) for 30 seconds.
Run it with games closed. Repeat if starts were staggered. Missing counts only cover the
interval between first and last received packets. Player 5 checks ping separately.
These are diagnostics, not proof a race will finish. The relay carries terminal heartbeats only.

If multicast fails or shows gaps, check guest Wi-Fi, AP/client isolation, VPN routes
and duplicate cabinet IDs. Repeat on the same access point, then compare both PCs on
Ethernet. If the problem persists, record each screen's results and the time of the drop.
The launcher requests Wi-Fi streaming mode and a pause in background scans during play.
Check the launch log for result codes. Set WifiSession to false in WMMT6-Launch.json
beside TeknoParrot to compare without those requests.

## Maintenance

Server 6 backs up player data. For restore and merge see server-tools/README.md.
Server 7 opens the player database and live garage with Python 3.10+ and Tkinter.
Select a player and car. Click the preview to expand it or attach your own PNG. Keep database files private.

For saved statistics, click the dashboard and choose Game modes.
For 3D, use player option 7 with Python 3.10+ and Tkinter to export a private .wmgarage pack.
Copy it to the server and choose 3D model & parts → Open pack in the expanded dashboard.
The server needs no game installation. Keep the pack private.

## Fresh player PCs

Close TeknoParrot, run player option 1 and select the local game and UI. No saved user profile or XML backup is required. Leave the stock game entry alone. To change controls, open Wangan Midnight Maximum Tune 6 (Bayshore LAN) in TeknoParrot, save the controls and exit the UI. Play with option 2. See client-setup/PORTABILITY.md for diagnostics and acceptance checks.

### Player input and USB checks

Run option 1 once after updating. No profile selection is needed. Option 2 checks the separate LAN input JSON before starting the isolated runtime. Newer valid isolated bindings take priority. Replaced input files have a .before-sync.bak backup. In WMMT6-Launch-Logs look for Input bindings and Input API. The default virtual keys are Gas=87 (W) and Test=112 (F1). These values confirm saved mappings only.

**Upgrading to 1.8.15** — run option 1 on both PCs. This replaces the two out-of-range DirectInput keyboard mappings. Use different cabinet numbers. Option 2 checks the game PCB ID and logs peer multicast on diagnostic UDP 50766. After 30 seconds with both players running, compare WMMT6-Launch-Logs on both PCs. A peer message confirms one direction of diagnostic traffic only. If peers are missing, check the Wi-Fi guest network, client isolation and multicast filtering. Try both PCs on Ethernet to isolate Wi-Fi issues.

Close WMMT6 and TeknoParrot. Run **option 1** to repair old Up/Down presets, enable the IC reader and configure Windows ADB. Steering remains A/D. Existing custom bindings are preserved.

Setup downloads verified Android Platform Tools from Google if missing. For offline installation, place the original platform-tools-latest-windows.zip (37.0.3) in client-setup/assets. Connect one unlocked phone, approve USB debugging and keep Bayshore Tap open. Start **option 2**. Use **9** only for troubleshooting with the game closed. Skip **8** if the APK is already installed. The yellow Banapassport unavailable warning can still block play even when USB passes.
