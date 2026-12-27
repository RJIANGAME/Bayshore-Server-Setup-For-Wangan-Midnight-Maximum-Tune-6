# Bayshore Tap USB reader

Connect one phone with NFC enabled. Approve USB debugging for this PC and keep the Android app open. Start the game with START-PLAYER.bat option 2. The Windows reader has no window and exits with the game. Waiting for Windows is normal when the game is closed. Option 8 installs the APK if needed. Windows needs Android SDK Platform Tools in the standard SDK directory or on PATH.

At the card screen, either press C for your normal card.ini or tap once and lift the tag. Keep the game focused. Do not press C during a tap. The phone confirms delivery to the launcher, not whether the server saved progress.

The Android app sends a fingerprint of the NFC tag ID over USB. The agent derives a stable virtual game identity from it. This is not the original Banapassport account. Tags with changing IDs cannot reliably identify one player. Anyone with a copy of a tag ID can reproduce its identity. Use this only on a trusted private LAN.

No card list, enrollment or client links are needed. Edit player data on the server. Old random links are ignored and may correspond to different players. Preserve legacy files and back up your database before migrating. Source in legacy/ is for recovery only.

The game reads card.ini. During a tap the reader temporarily substitutes the virtual card, sends C through the launcher and restores the original file, including on a timeout. After a power failure, compare card.ini.tap-live.bak with card.ini while the game is closed. Preserve both before restoring the original manual card and moving the backup aside.

For a local build run build.ps1 with -Work pointing to your private signing directory and -Out pointing to your client-setup\BayshoreTap folder. Use the same signing key for Android updates. Compile Agent.cs and Tests.cs with /main:Tests for the fixture tests.
