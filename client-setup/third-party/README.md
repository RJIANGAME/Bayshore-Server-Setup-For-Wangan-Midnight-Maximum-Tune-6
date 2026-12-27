# Client reader

BanaTap for Japanese WMMT6 1.03.04 uses the unmodified [upstream revision 24ac73b](https://github.com/valkyrieasyraf/BanaTap-OpenBanapass/tree/24ac73b3d3e18b762bc1aec5ce0150cb0294c8aa).
The corresponding source and GPLv3 license are included in BanaTap-source.zip and BanaTap-LICENSE.txt.
The reader applies a revision-specific change in memory. It does not change wmn6r.exe on disk.
The earlier OpenBanapass license is retained for attribution.

To reproduce this x64 build, extract the source, open the BanaTap directory and run LLVM-MinGW 20261215 UCRT x86_64 in PowerShell.

    clang++.exe -std=c++11 -O2 -static -shared '-Wl,--no-insert-timestamp' src\banapass.cpp src\dllmain_wm6_10304.cpp -luser32 -o bngrw.dll

Check the result against the SHA-256 in ../assets/README.md. Never distribute personal card.ini or player profiles.
