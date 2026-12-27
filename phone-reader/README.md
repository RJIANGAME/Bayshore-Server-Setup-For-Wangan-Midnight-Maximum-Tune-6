# Bayshore Tap 1.3.0

Use an NFC-enabled Android phone as a wired tap button for the Bayshore WMMT6 Windows client. No changes to the server, PostgreSQL or MaxiTerminal are required.

## Register on first tap

Start the Windows companion and keep the unlocked phone on USB connected. At the Banapass prompt, focus WMMT6 and tap a new tag once. The companion saves a new local identity, names it Player 1, Player 2 and so on, and sends it immediately. It cannot detect which screen the game is showing. Any unknown tag scanned while WMMT6 has focus will be registered. Only use cards with stable IDs. Complete the game's own registration if prompted.

Subsequent taps reuse that driver even after restarting. If sending C fails, tap again with the game focused. A failed local save stops the tap. Registration on the PC does not confirm a server login.

Existing links are preserved. To give a tag that currently shares your C profile its own fresh account, close the game, select the player in the manager, choose **Unlink tag**, then tap it in WMMT6. The previous driver remains available. **Set active** is the explicit way to change the normal C account. Taps outside the game no longer change it.

## Using the USB reader during play

Use the updated launcher and companion together. On an existing installation, close the game and old companion. Extract the client update over the player setup folder and run Configure-Client.bat to deploy the updated launcher and BayshoreTap subfolder. Skip this step if the updated launcher and companion are installed already. Keep your existing Android app. Run WMMT6-Launch.bat normally. It starts the installed reader minimized before the normal Windows elevation prompt. If you start from an already elevated session, open BayshoreTap.exe yourself.

Keep the phone awake on **USB connected**. **Waiting for Windows** means there is no active desktop link. Open BayshoreTap.exe, check the USB cable and allow USB debugging. The Windows program needs to stay running. Minimize it instead of closing it.

At the card prompt, keep the game focused and tap a linked tag. The launcher sends C only to the foreground game it started. With a different linked identity the companion temporarily replaces the card.ini values for the duration of the keypress and restores the previous file afterward. The TeknoParrot profile stays unchanged. Manual C uses the normal card outside that short interval. Do not use C at the same time. A successful keypress does not confirm server login. Use one identity per play session and wait for the next card prompt before tapping another tag.

If an interrupted tap leaves card.ini.tap-live.bak, exit the game and the companion. Compare the backup with the profile and preserve a copy of both files before restoring. The helper stops on inconsistent data. A reader build that caches the identity at startup may require choosing Set active before launch.

## Player & Card Manager

**Delete player** removes the selected local entry and unlinks its tag after confirmation. Server saves, backups and the current game profile stay intact. Switch to another player or restore the original first if this is the only record of the active identity. Deleting the original player's visible entry keeps the hidden Restore original backup. Use Unlink tag to keep a driver in the list.

This is a Windows update. Keep the existing Android app. Exit the older Windows program before opening the new BayshoreTap.exe. Both versions use the same Windows account and launcher-based storage. Use the new version for edits. Export a backup before making changes.

Open **Player & Card Manager** from the Windows companion. With the client update extracted beside START-PLAYER.bat, menu option **8** opens the manager. While the manager has focus, a tap selects a player or captures a new tag. When WMMT6 has focus, a tap goes to the game even with the manager open.

- **Rename** changes the name shown on this PC. To change the actual car name, use the server database editor and Save car.
- **Set active** selects the driver's card identity in TeknoParrot and card.ini. Close the game and TeknoParrot before switching. The active label tracks the selected identity. Multiple tags for one identity share the same save.
- **Assign / replace tag** works without the old card. Tap the new tag, choose the driver and confirm. If the new tag belongs to someone else, unlink it there first.
- **Unlink tag** keeps the driver in the list. It does not remove server progress or sign out the active profile. Select a different driver or Restore original if needed.
- **Existing account** accepts your own 20-digit access code and 32-character card ID. Tap a new tag first to add a linked driver. **Reassign selected driver** moves its tag to the supplied account and retains the previous driver unlinked. Verify the details carefully and use Set active when ready.
- **Export backup** creates a new password-encrypted .tapbackup file. Use at least 12 characters and save the password separately. **Import backup** merges drivers into this PC. Existing mappings win on an identical account. A conflicting tag cancels the import. Each PC keeps its own original profile. Backups contain local player identities, not game progress. Keep the server database backed up separately.

## Optional server player and car search

On the server, copy Export-Tap-Players.pyw into database-editor beside BayshoreDatabaseEditor.pyw. Run it with Python 3.10+ and Tkinter while PostgreSQL is running. Save the .taplist file privately and copy it to the client. No new network port or database login is needed on the client.

Choose **Existing account → Open server catalog**. Search by player ID, car name or model. The first 300 matches show car names, model IDs and power and handling values. Select a row to verify the account details you enter against its fingerprint. A row alone cannot log in. Without a selected row only the format is checked. Treat the catalog as private because it includes player IDs, car data and account fingerprints. Re-export after server changes. This is a snapshot with a stats preview, not a live 3D viewer.

## First use

1. Extract the ZIP to a folder on the player PC. Keep BayshoreTap.apk next to BayshoreTap.exe. Windows x64 needs .NET Framework 4.8 and adb.exe in the Android SDK platform-tools directory or on PATH. [Get Android SDK Platform Tools](https://developer.android.com/tools/releases/platform-tools).
2. Connect one Android phone with a USB data cable. Enable USB debugging, authorize your own PC and turn on NFC. USB tethering is unnecessary. Only approve computers you trust.
3. Open BayshoreTap.exe. Use **Install phone app** once and approve the phone prompt. If HyperOS blocks USB installation, copy BayshoreTap.apk to Downloads and open it on the phone. Skip installation if the app is already present.
4. Keep Bayshore Tap open on the unlocked phone. The reader pauses in the background. Wait for **USB connected** on the PC. Choose your own trusted WMMT6-Launch.json if the detected path is wrong. The companion checks E:\WMMT6 by default.
5. No manual enrollment is required. To deliberately share the C account, scan an unknown tag with the game closed and choose **Link current driver** before its first in-game tap.
6. Run WMMT6-Launch.bat as usual. At the Banapass prompt, focus the game and tap a new or linked card. The helper holds the C scan key for about 1.2 seconds. Leave the C binding and Banapass Connection enabled. Keyboard C still works.
7. To change the persistent manual C account, close the game and TeknoParrot and use Set active. Restore original selects the identity active at first enrollment.

## Limits and recovery

- Try a compatible Banapassport or regular NFC tag. The phone uses the public tag identifier only. This works with stable identifiers, including supported NFC-F tags. Some cards randomize their IDs or cannot be read by the phone. Check for a repeatable identifier in offline mode. A tap does not import arcade saves, read protected card data or sign in to an official account.
- A tap is a convenience shortcut. Anyone with a matching identifier can trigger it. Avoid payment cards. Repeated reads of the same tag within 2.5 seconds are ignored.
- If the PC says C was sent but the game ignores it, verify manual C first. Check focus and run both apps with the same Windows access level. Some game input systems ignore simulated keys. In that case use manual C after selecting the driver.
- The phone sends a SHA-256 digest over a USB ADB forward. Keep debugging off when no longer needed. ADB authorization permits more than card reading. Revoke authorization for shared computers.
- The PC stores links under %LOCALAPPDATA%\BayshoreTap encrypted for the Windows account. Keep this folder private and backed up. The launcher's path identifies the set of links. Moving it or changing Windows accounts may require relinking. Keep separate backups of player data and game profiles.
- Switching writes only the two Banapass values in UserProfiles\WMMT6.xml (or the configured profile) and card.ini beside wmn6r.exe. The previous files are saved as .tap.bak. These files contain private credentials. If a write is interrupted, close the game and compare both files with the last matching backups before restoring. The helper refuses mismatched pairs. Running client setup again may reset the active identity.
- The Android app has no Internet permission. Close the Windows app to release its USB forward. Disconnecting the phone keeps manual C available.

## Rebuild from the source folder

Use Windows PowerShell 5.1, the .NET Framework x64 compiler, JDK 17, Android SDK platform 36 and Build Tools 36.1.0. Adjust SDK and JDK paths in build.ps1 as needed. Keep the work folder private and outside the source tree. Reuse it for updates signed with the same key.

~~~powershell
.\build.ps1 -Work "$env:LOCALAPPDATA\BayshoreTapBuild" -Out "$env:USERPROFILE\Downloads\TapBuild"
& "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /platform:x64 /main:Tests /codepage:65001 /r:System.Web.Extensions.dll /r:System.Security.dll "/out:$env:TEMP\TapTests.exe" Companion.cs Manager.cs Tests.cs
& "$env:TEMP\TapTests.exe"
~~~

Close WMMT6 and TeknoParrot before running tests. Tests use disposable fixture files and a loopback phone simulator. A different signing key requires uninstalling the old Android app before installing the rebuild.
