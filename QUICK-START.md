# Bayshore WMMT6 LAN setup | 1.8.3

Use Japanese WMMT6 1.03.04, one server PC and a separate Windows PC per player.
Extract the ZIPs before opening the menus. Keep the folders together.

| PC | Open | First time | Daily |
| --- | --- | --- | --- |
| Server | START-SERVER.bat | 1 installs Bayshore and MaxiTerminal | 2 starts or restarts, 3 stops |
| Player | START-PLAYER.bat | 1 sets up this cabinet | 2 plays |

### Stuck at the MaxiTerminal file picker in v1.8.2?

1. Cancel the picker and exit the old setup. Keep your existing server folder.
2. Download the [MaxiTerminal setup update](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.3/Bayshore-MaxiTerminal-Setup-v1.8.3.zip). Copy its `server-terminal-setup` folder beside your existing `START-SERVER.bat`. Merge folders and replace the three supplied files.
3. Open `START-SERVER.bat` and choose **4**. Setup downloads MaxiTerminal, verifies it and completes the firewall and multicast configuration. Enter each **player PC's IPv4 address** separated by commas for Wi-Fi.
4. Choose **2** to start services. Use **5** to check the relay. You can keep the existing client and database.

### Server setup stopped at npm ERESOLVE

**New installation** — v1.8.3 includes the OpenTelemetry fix. The repair below applies only to a failed original v1.8.1 installation.

**Already saw PostgreSQL start, then `npm error code ERESOLVE` for `@opentelemetry/api`?** Resume in the same installation.

1. Close the failed setup window. Download the [two-file npm repair](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.1/Bayshore-WMMT6-Server-npm-Repair-v1.8.1-r1.zip).
2. Extract it into the existing folder containing `START-SERVER.bat`. Merge the `server` folder and replace **only** `server\package.json` and `server\package-lock.json`. If Windows creates another folder, open it and copy those two files into the existing `server` folder.
3. Keep `server\.env`, `server\.runtime`, `server\.data` and `server\config.json`. Do not delete or reinitialize PostgreSQL.
4. Run `START-SERVER.bat` → **1** again with the same server IP. After the build succeeds, complete terminal setup. Use **2** to start services.

This repair targets the original v1.8.1 manifests. It pins the API to 1.9.0 so npm can enforce peer requirements normally. If your server is already working, no repair is required. Keep custom dependency changes separate.

## Upgrading from 1.8.0 or 1.8.1

The server runtime can stay in place. For the new garage, close the editor and copy
START-SERVER.bat, Bayshore-Database-Editor.bat and database-editor into the existing package root. Close the game and TeknoParrot.
Replace START-PLAYER.bat and merge the new client-setup folder into the existing one.
Keep your player-local.json, generated-client-identity.json and custom client-config.json.
Choose 6 to edit settings. The existing 1.8.0 server works with this player package.

## Upgrading from 1.7

Close all games. Back up the server with Backup-Player-Data.bat, then stop the old stack.
Copy START-SERVER.bat and merge the new server-terminal-setup folder into the existing
installation. Keep server-terminal.json, server, .env, .runtime, .data and backups.
Also copy database-editor and Bayshore-Database-Editor.bat for the garage preview.
Run server option 4, then 2. Do not run first installation over existing saves.

On each player PC keep its own client-setup\generated-client-identity.json.
Copy START-PLAYER.bat and merge the new client-setup files into that PC's setup folder.
Keep any customized client-config.json separately and reapply your changes.
Run player option 1 again. Never share identities across cabinets.

## First installation

1. Open the player menu on each PC and note the LAN IPv4 shown. Keep all PCs
   on the same private network. Use stable addresses, ideally DHCP reservations.
2. On the server install Node.js LTS 22 or newer. Open the server menu, choose 1,
   confirm the LAN IPv4 and wait for MaxiTerminal to download and verify.
   First installation downloads PostgreSQL and dependencies. Run only one terminal.
3. For Wi-Fi, enter every player IPv4 separated by commas, for example
   192.168.1.21,192.168.1.22. Enter alone leaves a new relay off.
   Later, stop with 3 and edit this list with 4. Enter keeps the list, NONE clears it.
4. Start with server option 2. Wait for readiness. With relay enabled, 5 shows
   whether the server recently sent to all configured addresses.
5. Close TeknoParrot and the game. On each player choose 1, enter the server IP,
   choose a unique cabinet number from 1 to 4, and select wmn6r.exe and TeknoParrotUi.exe.
   Confirm the player IP printed after setup matches the server list.
6. Before launching, run the checks below. Choose player option 2 to play.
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
| Waiting for Wangan Terminal | Player 3 with game closed | Expect three unicast heartbeats in 12 seconds with relay enabled. Check this PC's address in the server list. Native multicast alone will not pass. |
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
