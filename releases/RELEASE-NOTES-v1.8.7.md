## MaxiTerminal TCP 50765 fix

**E0525 with all four local checks green** — install the server update first. Close the games, stop the old stack with `SERVER-MENU.bat` → **3**, and back up the server folder. Extract the complete Server Setup ZIP over the same folder. Run `START-SERVER.bat` once and approve Windows elevation. This applies the missing TCP 50765 rule even on an existing setup. Keep your database, `.env`, runtime and player settings. The server update works with existing clients.

UDP 50765 carries terminal discovery. The game also opens a TCP connection to MaxiTerminal on port 50765. A green local check or a healthy Bayshore service on 9002 alone cannot confirm this connection. Server option **5** checks the local listener. Updated player option **3** tests TCP reachability and UDP reception. If TCP fails, check the server firewall and LAN isolation. Keep this port private to the LAN.

The firewall rule is limited to the installed MaxiTerminal executable, the selected LAN address and local subnet. The updated player launcher checks TCP 50765 before opening the game. For this extra diagnostic, update the client and run player setup once.

[Full guide](https://github.com/RJIANGAME/Bayshore-Server-Setup-For-Wangan-Midnight-Maximum-Tune-6/blob/v1.8.7/README.md)
