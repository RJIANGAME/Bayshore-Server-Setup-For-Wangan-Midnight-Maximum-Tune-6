# Bayshore for Wangan Midnight Maximum Tune 6

Set up one Windows server and up to four player PCs on a private LAN.
For **Japanese WMMT6 1.03.04** only. WMMT6R and 6RR use different software.

## Download v1.8.1

| Install on | Download | Open after extraction |
| --- | --- | --- |
| Server PC | [Server setup ZIP](releases/Bayshore-WMMT6-Server-Setup-v1.8.1.zip?raw=true) | `START-SERVER.bat` |
| Each player PC | [Player setup ZIP](releases/Bayshore-WMMT6-Client-Setup-v1.8.1.zip?raw=true) | `START-PLAYER.bat` |

[Quick start and upgrades](QUICK-START.md) · [SHA-256 checksums](releases/SHA256SUMS-v1.8.1.txt) · [Manual installation](MANUAL.md)

Use your own legally obtained game, TeknoParrot installation and compatible MaxiTerminal executable.
The server requires [Node.js LTS](https://nodejs.org/en/download) 22 or newer.
Keep each installation in a permanent folder. Back up existing player data before upgrading.

## First session

1. **Players** open the menu and share their LAN IPv4 addresses with the server operator.
2. **Server** selects **1** to install, confirms the server address and selects MaxiTerminal.
   For Wi-Fi, enter all player IPs separated by commas. Select **2** and wait for startup checks.
3. **Each player** closes the game and TeknoParrot, selects **1**, enters the server IP,
   and picks a different cabinet number from 1 to 4. Select the game and TeknoParrot executables.
4. **Players** select **6** to check settings, then **2** to play.
   Close the games before stopping the server with **3**.

## Game settings in English

Close WMMT6 and TeknoParrot. Open **START-PLAYER.bat → 6** to change common settings
without navigating the Japanese Service menu. Choose **Save settings** and launch the game again.

![English game settings showing cabinet status, audio, credit costs and the backup button](docs/game-settings.png)

The editor verifies the saved cabinet number against AMAuth. Change the number with
**player option 1** so both values stay synchronized. **Restore backup** previews the previous
editable values. Save to apply them. The editor preserves calibration and card identity.
It does not translate the game or change server pricing.

## Player database and live garage

On the server, choose **7** with Python 3.10+ and Tkinter installed. Select a player and car,
then click the preview to expand it. The gauges update while you edit. Choose **Reset form**
to discard edits or **Save car** to review the old and new values before writing.

![Garage showing a sample car with power changed from 12 to 16 before saving](docs/garage-preview.png)

The example uses fictional data. The built-in car is an illustration. Choose **Use car image**
in the expanded window to attach your own PNG. The editor does not render game models or parts.

## What server installation does

Option 1 downloads portable PostgreSQL, creates the local database and configuration files,
installs dependencies, runs migrations, builds Bayshore and configures MaxiTerminal,
Windows Firewall and the multicast route. Allow administrator access and an internet connection.
Confirm the LAN address and select your own compatible MaxiTerminal executable.
Use **2** to start services after installation. Back up saves with **6** before upgrades.

## Troubleshooting multiplayer

| What happens | What to do |
| --- | --- |
| Stuck connecting to Wangan Terminal | Check **server 5** for recent sends. With relay enabled, run **player 3** on each PC before launching to confirm receipt. |
| Race starts and returns to Story Mode | Close the games and run **player 4** together for 30 seconds. Compare missing packets, long gaps and duplicate cabinet IDs on every screen. |
| A player IP changed | Stop services with **server 3**, update the list with **4**, then restart with **2**. Rerun **player 1** on the changed PC. |
| Game exits to Windows | Check `WMMT6-Launch-Logs` beside TeknoParrot for the exit code and fault details. |

The relay forwards MaxiTerminal heartbeats. Races still depend on direct connections between players.
If Wi-Fi drops packets, compare with Ethernet and check guest network or client isolation settings.
The launcher requests streaming mode and pauses background scanning on supported Wi-Fi adapters during play.

## Tools and reference

- [Player setup and troubleshooting](client-setup/README.md)
- [MaxiTerminal, relay and automatic recovery](server-terminal-setup/README.md)
- [Back up, restore or merge player data](server-tools/README.md)
- [Database editor](database-editor/README.md)
- [Manual setup, port map and technical reference](MANUAL.md)
