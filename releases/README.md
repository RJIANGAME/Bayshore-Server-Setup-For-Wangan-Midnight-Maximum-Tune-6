# Setup packages v1.8.1

Use START-PLAYER.bat or START-SERVER.bat after extraction.

- [Client setup ZIP](Bayshore-WMMT6-Client-Setup-v1.8.1.zip?raw=true)
- [Complete server setup ZIP · r1](Bayshore-WMMT6-Server-Setup-v1.8.1-r1.zip?raw=true)
- [Two-file repair for npm ERESOLVE](Bayshore-WMMT6-Server-npm-Repair-v1.8.1-r1.zip?raw=true) and [r1 checksums](SHA256SUMS-Server-v1.8.1-r1.txt)
- [Original ZIP checksums](SHA256SUMS-v1.8.1.txt)
- [Optional Garage Preview ZIP](Bayshore-Garage-Preview-v1.8.1.zip?raw=true) and [checksum](Bayshore-Garage-Preview-v1.8.1.zip.sha256)
- [Quick start](../QUICK-START.md)

The bundled `server_wangan.key` is the existing public Bayshore compatibility
key from [ProjectAsakura/Bayshore](https://github.com/ProjectAsakura/Bayshore/blob/master/server_wangan.key).
It is not a newly generated or deployment-specific credential. Its content was
compared with that public source before publication: identical after normalizing
CRLF/LF line endings and trimming surrounding whitespace. Both normalized
copies have SHA-256
`45BB8CD715C742172029E402E1BE60E9E5E390466D5FDA9495EAD8960EEC2FAB`.
The packaged CRLF file has SHA-256
`56ABEB63F00A04D54D709253E5F0F13B35ED72D4C41262A0A40F8D8BEF557C2B`.

The package builder accepts only the fixed, verified compatibility assets.
It excludes `.env`, deployment configuration, player identities, saves,
database dumps, logs, the game, MaxiTerminal, and OpenParrot.
