# Bayshore WMMT6 v1.8.1

Windows LAN setup for Japanese WMMT6 1.03.04. For new setups choose **Server Setup v1.8.1-r1** and **Client Setup v1.8.1** under Assets. The automatic GitHub source archives do not include the complete installation payloads.

- **Server Setup v1.8.1-r1** — extract once on the server and run `START-SERVER.bat`. Install Node.js LTS 22+ and provide your own compatible MaxiTerminal executable.
- **Client Setup** — extract a separate copy per player and run `START-PLAYER.bat`. Bring your own game and TeknoParrot installation.
- **SHA256SUMS-v1.8.1.txt** — covers the original v1.8.1 ZIPs only. For r1 use the separate manifest below. Check downloads with PowerShell `Get-FileHash`.

## Server setup stopped at npm ERESOLVE

**New installation** — use [Server Setup v1.8.1-r1](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.1/Bayshore-WMMT6-Server-Setup-v1.8.1-r1.zip). It includes the corrected OpenTelemetry dependency. The original player ZIP works unchanged. [Server revision checksums](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.1/SHA256SUMS-Server-v1.8.1-r1.txt)

**Already saw PostgreSQL start, then `npm error code ERESOLVE` for `@opentelemetry/api`?** Resume in the same installation.

1. Close the failed setup window. Download the [two-file npm repair](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.1/Bayshore-WMMT6-Server-npm-Repair-v1.8.1-r1.zip).
2. Extract it into the existing folder containing `START-SERVER.bat`. Merge the `server` folder and replace **only** `server\package.json` and `server\package-lock.json`. If Windows creates another folder, open it and copy those two files into the existing `server` folder.
3. Keep `server\.env`, `server\.runtime`, `server\.data` and `server\config.json`. Do not delete or reinitialize PostgreSQL.
4. Run `START-SERVER.bat` → **1** again with the same server IP. After the build succeeds, select MaxiTerminal and complete setup. Use **2** to start services.

This repair targets the original v1.8.1 manifests. It pins the API to 1.9.0 so npm can enforce peer requirements normally. If your server is already working, no repair is required. Keep custom dependency changes separate.

## Changes since v1.7.0

- Separate player and server menus with numbered setup, launch and diagnostic actions.
- English game settings editor with backup, restore and cabinet checks.
- Server-side relay activity monitoring, relay-only recovery, and player-side receipt checks.
- Wi-Fi session options and simultaneous multicast testing for up to four cabinets.
- Player database editor with searchable pages, old and new values before saving, a live tuning dashboard, and local PNG support. The included car is an illustration.

## Optional Garage Preview add-on

**Bayshore-Garage-Preview-v1.8.1.zip** is a separate update to the database editor. The original server and player downloads are unchanged. Verify the add-on with its own `.zip.sha256` file.

- Copy the contents of `SERVER` into the installed server package with the editor closed. In server menu **7**, select a car, expand its dashboard and choose **Game modes** for Story, Versus, Ghost and Time Attack.
- For 3D, use `PLAYER/Export-Garage.bat` on the game PC with Python 3.10+ and Tkinter. Transfer your private `.wmgarage` file to your own server, then choose **3D model & parts → Open pack**. The server needs no game installation.
- Preview geometry, compatible textures and wheel sets locally. Materials and part matching are approximate. No game assets are bundled. Keep private packs off GitHub.

[Add-on guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/main/database-editor/GARAGE.md) · [Current full README](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6#readme)

## Upgrading

Back up saves and close the games before upgrading. Keep the configured server application, database, terminal settings and each player's own identity. The 1.8.0 server runtime remains compatible. Python 3.10+ with Tkinter is only needed for the database editor.

[Full guide and upgrade instructions](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.1/README.md) · [Quick start](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.1/QUICK-START.md)

Local package, menu and editor checks passed. Full installation, live PostgreSQL saves and physical Wi-Fi races were not verified. The relay carries terminal heartbeats only.
