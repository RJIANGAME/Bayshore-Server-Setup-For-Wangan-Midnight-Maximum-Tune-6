## One server download

**Server PC** — extract the Server Setup ZIP to a permanent writable folder and double-click `START-SERVER.bat`. Approve Windows elevation if requested. Setup detects the LAN IP, installs missing components and starts services. Use the same file every day. The server needs internet during installation. Check `server-start.log` for the server IP or a startup error.

**Interrupted v1.8.1 or v1.8.2 setup** — close the old installer, back up the folder and extract the full Server Setup ZIP into it, beside the old `START-SERVER.bat`. Allow replacement of package files. Keep the existing `server\.env`, `server\.data`, `server\.runtime` and `server\config.json`. Run `START-SERVER.bat`. Setup reuses a completed build when possible.

**Automatic relay** — use the matching Client Setup ZIP on each player PC. Run player option **1** once to install the updated launcher. It registers its address when you play. Existing manual server settings are preserved. For maintenance, use `SERVER-MENU.bat`.

The server automatically downloads portable Node.js if needed, PostgreSQL, dependencies and the verified MaxiTerminal executable. No separate terminal installer or game installation is needed on the server. Use a trusted private LAN. Registration uses TCP 50767 and terminal traffic uses UDP 50765.

[Full guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.4/README.md)
