## Automatic PostgreSQL port recovery

The server checks the bundled cluster before creating roles, applying migrations or starting Bayshore. Database command failures stop setup immediately. Startup, health checks and backup tools follow the selected port.

**If v1.8.4 stopped at Prisma P1000**, close setup. Keep your existing folder and back it up. Extract the full Server Setup ZIP into that folder so the new `START-SERVER.bat` replaces the old one. Keep `server\.env`, `server\.data`, `server\.runtime` and `server\config.json` together. Run `START-SERVER.bat` again. Your v1.8.4 players can stay as they are.

The server checks its own PostgreSQL data directory. If the saved port is busy, it selects a free loopback port from 15432–15463 and updates both `POSTGRES_URL` and `POSTGRES_PORT` in `server\.env`. The previous file is saved privately beside it. Do not upload these files. Other PostgreSQL installations keep running. If the bundled cluster itself rejects the password, restore the matching `.env` from your backup. Setup never resets an existing password or deletes saves.

For a fresh installation, extract Server Setup and open `START-SERVER.bat`. [Full guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.5/README.md)
