# Bayshore WMMT6 v1.8.1

Windows LAN setup for Japanese WMMT6 1.03.04. Use the two named ZIPs under **Assets**. The automatic GitHub source archives do not include the complete installation payloads.

- **Server Setup** — extract once on the server and run `START-SERVER.bat`. Install Node.js LTS 22+ and provide your own compatible MaxiTerminal executable.
- **Client Setup** — extract a separate copy per player and run `START-PLAYER.bat`. Bring your own game and TeknoParrot installation.
- **SHA256SUMS-v1.8.1.txt** — compare both downloads with PowerShell `Get-FileHash`.

## Changes since v1.7.0

- Separate player and server menus with numbered setup, launch and diagnostic actions.
- English game settings editor with backup, restore and cabinet checks.
- Server-side relay activity monitoring, relay-only recovery, and player-side receipt checks.
- Wi-Fi session options and simultaneous multicast testing for up to four cabinets.
- Player database editor with searchable pages, old and new values before saving, a live tuning dashboard, and local PNG support. The included car is an illustration.

## Upgrading

Back up saves and close the games before upgrading. Keep the configured server application, database, terminal settings and each player's own identity. The 1.8.0 server runtime remains compatible. Python 3.10+ with Tkinter is only needed for the database editor.

[Full guide and upgrade instructions](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.1/README.md) · [Quick start](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.1/QUICK-START.md)

Local package, menu and editor checks passed. Full installation, live PostgreSQL saves and physical Wi-Fi races were not verified. The relay carries terminal heartbeats only.
