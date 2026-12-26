## Bayshore WMMT6 v1.8.2

Download **Server Setup** for the host and **Client Setup** for each player. Extract each ZIP before opening its menu. The GitHub source archives lack the packaged server application.

- Server setup includes the OpenTelemetry 1.9.0 fix for the npm dependency conflict after PostgreSQL starts.
- Player option **7** exports a private garage pack from your own game installation. The server needs no game files installed.
- Server option **7** opens the database editor. Select a car and click its dashboard for saved Story, Versus, Ghost and Time Attack statistics. Choose **3D model & parts → Open pack** for a local WebGL 2 preview. Appearance is approximate and preview selections do not change saves.

### Upgrading from v1.8.1

Back up your player data first. On a working server, close the editor and merge the new database-editor folder into the existing installation. Keep the server runtime, database and configuration in place. On each player PC, replace START-PLAYER.bat and merge client-setup while preserving local configuration and cabinet identity. No separate garage add-on is required.

If the original setup stopped at npm ERESOLVE, copy only server/package.json and server/package-lock.json from the new server ZIP into the existing server folder. Rerun START-SERVER.bat option **1** with the same IP. Keep the existing PostgreSQL data.

[Full guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.2/README.md) · [Quick start](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.2/QUICK-START.md) · [Garage guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.2/database-editor/GARAGE.md)
