## Automatic MaxiTerminal installation

New servers can use **Server Setup → START-SERVER.bat → 1**. Setup downloads the Maxi6 archive from the [community guide](https://github.com/kritbualad/Bayshore_WMMT6/wiki/Setup-Guide) via Pixeldrain, checks the archive and executable SHA-256 hashes and installs only MaxiTerminal.exe. The download requires internet access. A verified installation is reused. If the mirror is unavailable, retry with **4** or type FILE to select a compatible local copy.

### Stuck at the MaxiTerminal file picker in v1.8.2?

1. Cancel the picker and exit the old setup. Keep your existing server folder.
2. Download the [MaxiTerminal setup update](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/releases/download/v1.8.3/Bayshore-MaxiTerminal-Setup-v1.8.3.zip). Copy its `server-terminal-setup` folder beside your existing `START-SERVER.bat`. Merge folders and replace the three supplied files.
3. Open `START-SERVER.bat` and choose **4**. Setup downloads MaxiTerminal, verifies it and completes the firewall and multicast configuration. Enter each **player PC's IPv4 address** separated by commas for Wi-Fi.
4. Choose **2** to start services. Use **5** to check the relay. You can keep the existing client and database.

A working v1.8.2 server needs no changes. No game files or MaxiTerminal binary are bundled. [Full setup guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.3/README.md)
