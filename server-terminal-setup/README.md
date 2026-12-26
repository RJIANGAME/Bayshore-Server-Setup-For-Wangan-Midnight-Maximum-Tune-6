# MaxiTerminal | server PC

Run **START-SERVER.bat** for automatic setup and startup. New servers accept registrations from matching player launchers on TCP 50767 within the local subnet. Use a trusted LAN. The relay sends heartbeats to the connecting address on UDP 50765.

For manual changes open SERVER-MENU.bat, stop with 3, configure with 4 and start with 2. Choose AUTO, enter comma-separated player IPs, or use NONE for multicast only. Enter retains current settings. The installer verifies the MaxiTerminal archive and executable before use.

**E0525 with all four local checks green** — install the server update first. Close the games, stop the old stack with `SERVER-MENU.bat` → **3**, and back up the server folder. Extract the complete Server Setup ZIP over the same folder. Run `START-SERVER.bat` once and approve Windows elevation. This applies the missing TCP 50765 rule even on an existing setup. Keep your database, `.env`, runtime and player settings. The server update works with existing clients.

UDP 50765 carries terminal discovery. The game also opens a TCP connection to MaxiTerminal on port 50765. A green local check or a healthy Bayshore service on 9002 alone cannot confirm this connection. Server option **5** checks the local listener. Updated player option **3** tests TCP reachability and UDP reception. If TCP fails, check the server firewall and LAN isolation. Keep this port private to the LAN.

## Verify delivery

1. Server option 5 checks the relay process and a recent successful send to every
   listed address. Startup waits up to 20 seconds. Check terminal-relay.log for errors.
2. Player option 3 checks receipt on that player. Run it before starting the game.
3. For a return to Story Mode run player option 4 simultaneously on all players.
   The relay sends terminal heartbeats only. It does not carry race traffic.

## Recovery

The watchdog checks PostgreSQL, Bayshore, MaxiTerminal and TCP/UDP 50765 every 10 seconds.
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
