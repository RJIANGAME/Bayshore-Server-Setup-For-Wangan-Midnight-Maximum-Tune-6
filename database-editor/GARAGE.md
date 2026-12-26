# Optional Garage Preview for Bayshore v1.8.1

This add-on extends the server database editor. The two standard v1.8.1 installation ZIPs remain unchanged. The server does not need the WMMT6 game.

## Server PC

1. Close the database editor. Keep a copy of the existing database-editor folder.
2. Copy the contents of the add-on's SERVER folder into the existing server package root beside START-SERVER.bat. Replace the supplied editor files only. Leave .env, server, .data and player backups in place.
3. Run START-SERVER.bat and choose 7. Select a player and a car, then click the dashboard to expand it.
4. Choose **Game modes** for saved Story, Versus and Ghost statistics and Time Attack records. These use the selected car in the existing Bayshore database, with no game assets required.
5. For 3D, choose **3D model & parts → Open pack** and select a private .wmgarage file from your player PC. Keep it at a stable location. The editor remembers the path in garage-images/preview-source.txt. If the game is installed locally you can instead choose **Game folder**.
6. Confirm the model and wheels. If the database ID is ambiguous, select a model manually. Click **Open 3D preview in browser**. Drag or use arrow keys to rotate, scroll to zoom and double-click to reset the view and parts. Select different aero, bonnet, mirror, wing, trunk, roll bar or exhaust meshes where available.

## Player PC

Skip this step if you already have a private pack. Otherwise install Python 3.10+ with Tkinter and run PLAYER/Export-Garage.bat from the extracted add-on. Choose your own WMMT6 installation or its data/car folder, then a new .wmgarage file name. Allow time for the export. Check the reported car and wheel counts. Copy only your private pack to your own server. Keep it outside the public repository and do not publish it or share it with others.

## What the preview shows

The viewer uses supported local XMD geometry, tire positions, paint palettes and compatible BC1 body textures. It tries visualModel first and falls back to a unique model match. It skips unsupported body meshes. Part IDs and variant letters can differ. Wheel sets are manually selected. The renderer approximates lighting, paint, glass and materials. Some lamps, decals, special wings, licensed variants and custom finishes may differ or be missing. This is a preview, not a game emulator.

The 3D tab is a snapshot. No browser selection writes to the database. Open another preview after changing cars. The editor serves a single in-memory page on a random loopback URL for up to 60 seconds. Open a new preview instead of refreshing it. Use a local WebGL 2 browser. No external viewer service, game process or internet connection is required.

Use only packs you created from your own files. Keep the pack, garage images and player saves backed up separately. To uninstall, close the editor and restore the previous database-editor folder. No database migration is needed.
