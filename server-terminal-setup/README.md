# MaxiTerminal | server PC

Use **START-SERVER.bat** in the installation folder. First installation uses option 1.
To change players, close the games, stop with 3, configure with 4 and start with 2.
For a standalone terminal folder use Configure-Server-Terminal.bat.

Setup detects the adjacent server or server subfolder and reuses a verified installed
MaxiTerminal.exe. If missing, setup downloads the Maxi6 archive from Pixeldrain and checks both SHA-256 hashes. Only MaxiTerminal.exe is extracted. If the mirror fails, retry with option 4 or type FILE to browse for a compatible copy. An unrecognized installed file must be moved aside manually. Type the player IPv4 addresses from
START-PLAYER.bat separated by commas. Enter preserves the previous active list.
NONE turns off unicast. Setup backs up the configuration before writing settings.

## Verify delivery

1. Server option 5 checks the relay process and a recent successful send to every
   listed address. Startup waits up to 20 seconds. Check terminal-relay.log for errors.
2. Player option 3 checks receipt on that player. Run it before starting the game.
3. For a return to Story Mode run player option 4 simultaneously on all players.
   The relay sends terminal heartbeats only. It does not carry race traffic.

## Recovery

The watchdog checks PostgreSQL, Bayshore, MaxiTerminal and UDP 50765 every 10 seconds.
Three consecutive core failures trigger stack recovery. A relay without a successful
send for 15 seconds is stale. Three failed relay checks restart only the relay,
at most once a minute. See watchdog.log. Idle restarts are opt-in via
`IdleRestartEnabled` in server-terminal.json. Configure `IdleRestartMinutes` for the interval.
Set `WatchdogEnabled` to false to disable monitoring.

Daily startup may request elevation and stop IIS services on a port 80 conflict,
changing their startup type to Manual. Use a dedicated server PC.

The ZIP does not contain MaxiTerminal because no redistribution license is available. The approved WMMT6 executable SHA-256 is `DF792DE6500F1A9836439535846B12E2391024E98097DE4E7145F29027F262AF`.

Run only one MaxiTerminal instance per LAN venue. This package is for Japanese WMMT6 revision 1.03.04, not WMMT6R or WMMT6RR.

The terminal is installed on the **server PC**, not in every TeknoParrot client. Its generated `adapter` and `adapter_ip` values use Bayshore's configured server LAN IP. Clients discover it over UDP 50765 on the same LAN.
