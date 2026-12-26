## Safer server startup and MaxiTerminal diagnostics

The launcher verifies the absolute Bayshore entry point before reusing or stopping Node.js. A stale PID or another server answering /readyz is insufficient. Shutdown targets only this installation's MaxiTerminal. Startup captures terminal errors, checks the configured adapter and retries once for selected network errors. It restores a missing multicast route on the active server adapter when possible.

**Upgrading from v1.8.5** — close games and stop the old stack before updating. If multiple copies were running or a server keeps coming back, restart Windows once and leave old launchers closed. Back up the installation you want to keep. Extract Server Setup over that folder and run only its `START-SERVER.bat`. Keep the matching `server\.env`, `server\.data`, `server\.runtime` and configuration. Existing clients need no update.

If startup fails, check `server-start.log`. A busy TCP 9002 means another process may own the service. Check the reported PID and any auto-starting server or watchdog. For terminal errors see `server-terminal-setup\maxiterminal.err.log`. A bind error can indicate a UDP 50765 conflict. An unreachable network error points to the LAN adapter or multicast route.

[Setup guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.6/README.md)
