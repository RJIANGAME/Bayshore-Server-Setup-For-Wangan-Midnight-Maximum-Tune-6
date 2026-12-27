# Bayshore WMMT6 v1.8.9

Download the Client Setup ZIP on each player PC. Close WMMT6, TeknoParrot and any older Bayshore Tap window before setup. Extract the ZIP and run **START-PLAYER.bat → 1**. Back up existing player identities and settings before changing installations.

- Setup searches for compatible x64 OpenParrot DLLs in alternate locations. If the component is missing from a standard Windows installation, setup can download and verify the official TeknoGods archive and install only missing files. Run **client-setup/Check-OpenParrot.bat** for a read-only check.
- The launcher repairs stale multicast routes on the selected cabinet adapter.
- **START-PLAYER.bat → 8** opens Bayshore Tap 1.3.0. The optional Android app is included in client-setup/BayshoreTap. Tap a new tag at the card prompt for automatic local enrollment. Existing links persist. Manual C retains its selected identity.
- The server ZIP adds an optional read-only player catalog exporter in database-editor. Servers already running v1.8.8 can keep running. Copy only Export-Tap-Players.pyw into the existing database-editor folder if needed.

NFC mappings stay on each client. Export encrypted backups separately from server database backups. The phone requires NFC, an authorized USB debugging connection and the app open. The reader detects game focus, so scan only at the card prompt.

Tested in Windows PowerShell with the installed runtime and isolated recovery fixtures. The other PC and every TeknoParrot layout have not been verified. Setup still requires a compatible WMMT6 1.03.04 XML profile.
