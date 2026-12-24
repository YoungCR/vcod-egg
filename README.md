# vcod server egg

Run **[vcod](https://github.com/janost/vcod)-server**, an open-source dedicated server, for one of four games on Calagopus or Pterodactyl:

| Game | `Game` value | Data the installer downloads |
| --- | --- | --- |
| Call of Duty 1.5 | `cod` | LinuxGSM's CoD 1.5 archive, 1.2 GB |
| Call of Duty 1.1 | `cod` with manual data | None: upload `main/` from a 1.1 install |
| United Offensive 1.51 | `uo` | LinuxGSM's UO 1.51 archive, 2.1 GB |
| Call of Duty 2 1.3 | `cod2` | LinuxGSM's CoD2 1.3 archive, 3.6 GB |
| Call of Duty 4 1.7 | `cod4` | The stock 1.7 files from LinuxGSM's CoD4x archive, 3.1 GB |

vcod-server is a native x86-64 binary. It needs no 32-bit libraries, no Wine and no game executables. It reads only the stock game data. It speaks each game's original protocol, so the vcod client and retail clients can join. vcod's docs confirm retail CoD 1.1 and CoD2 1.3 clients. The installer fetches vcod's nightly build and the game data, and verifies both with SHA-256 before installing.

[Download the importable egg](https://raw.githubusercontent.com/YoungCR/vcod-egg/main/egg-vcod.json)

## Install on Calagopus or Pterodactyl

1. Use a Linux x86-64 Wings node. Disk use is about the size in the table above plus 20 MB. The installer streams the archive straight into the server folder, so it needs no room for a separate download. Use with a licensed copy of the game you host.
2. In the admin panel, open **Nests**, choose or create a nest, and import `egg-vcod.json`. On Calagopus you can also paste the raw download URL into the egg import dialog.
3. Create a server with this egg and its default Docker image. Set **Game** to `cod`, `uo`, `cod2` or `cod4`. Assign a primary UDP port and open it on the host firewall. Game traffic and queries share this allocation. The games default to **28960/UDP**.
4. Start the server after installation. In the game's multiplayer console, enter `/connect HOST:PORT` with the node's public address and allocated port. A UO server needs the UO client, and vcod's client needs `--mod-dir uo`.

### Call of Duty 1.1, or your own files

Set **Game data source** to `manual` and reinstall. Then upload the data folders from your own install, keeping their names:

| Game | Upload |
| --- | --- |
| CoD 1.1 or 1.5 | `main/` |
| United Offensive | `main/` and `uo/` |
| CoD2 | `main/` |
| CoD4 | `main/` and `zone/` |

vcod tells 1.1 from 1.5 by `main/pak0.pk3`, so a 1.1 upload runs a 1.1 server (protocol 1). Only the `.pk3`, `.iwd` and `.ff` files are needed. A `Main/` folder from a Windows install is linked to `main/` at the next install or start.

## Configure and operate

| Setting | Where to change it | Default |
| --- | --- | --- |
| Game | Panel startup settings, then reinstall | `cod` |
| Starting map | Panel startup settings | `mp_carentan`, `mp_cassino`, `mp_toujane` or `mp_crash` |
| Game type | Panel startup settings | `tdm`, or `war` on CoD4 |
| Player slots, bots, server name | Panel startup settings | `20`, `0`, `vcod server` |
| Master server listing | Panel startup settings | `none` |
| Rcon and join passwords, map rotation | `server.cfg` | Rcon off, no password, four stock maps |
| Any other cvar | `set name "value"` lines in `server.cfg` | None |
| Game port | Primary panel allocation | `28960/udp` suggested |

vcod-server cannot run a config file itself. The start script reads each `set name "value"` line of `server.cfg` and passes it as `--set name=value`. Those values are applied again once the level has loaded, so they override the game scripts. Other lines are skipped with a warning. Restart after editing.

**Master server listing:**
- `none` keeps the server off public lists.
- `vcod` sends heartbeats to `master.cod.pm`, which vcod's browser reads.
- `all` also sends them to Activision's master for the game, where retail clients look.

The panel console is the server's console. Type commands without a password: `status`, `map_rotate`, `map mp_harbor`, `addbot 4`, `removebot all`, `kick`, `banUser`. The panel's Stop action sends `quit`. Bans are kept in `ban.txt`. The bots' navigation graphs are cached in `navcache/`, so later loads of a map start faster.

### Reinstalling and switching games

Reinstalling always fetches the latest vcod nightly. It skips the game-data download when the same data is already installed. When you switch to another game, the installer deletes the files from the previous download before it extracts the new game. It keeps uploaded files, logs and `server.cfg`.

An unedited `server.cfg` is rewritten for the new game. A `server.cfg` you have edited is kept, so change its `sv_mapRotation` to maps of the new game.

## Limitations

These come from vcod itself:

- vcod is a hobby project and the nightly build is unstable by definition. Rcon covers a few dozen commands.
- There is no PunkBuster and no anti-cheat.
- vcod's docs confirm the vcod client on CoD4 servers, but not yet the retail CoD4 1.7 client.
- `no wavelet decode tables` warnings on CoD2 and CoD4 concern texture drawing, which a server does not do. They are harmless.

## Runtime and sources

The runtime image provides bash and glibc 2.36. vcod's Linux build needs glibc 2.35 or newer. The installer runs in Alpine. It extracts only `vcod-server`, its licence files and `vcod/start.sh` into `vcod/`, and only the data files each game needs into `main/`, `uo/` and `zone/`. Edit `src/install.sh` and `src/start.sh`, then run `tools/build-egg.py` to rebuild the egg.

- [vcod: getting started and server usage](https://github.com/janost/vcod/blob/master/docs/getting-started.md)
- [vcod nightly release](https://github.com/janost/vcod/releases/tag/nightly)
- [LinuxGSM server archive selection](https://github.com/GameServerManagers/LinuxGSM/blob/master/lgsm/modules/install_server_files.sh)
- [Pterodactyl Bookworm runtime image](https://github.com/pterodactyl/yolks/tree/master/oses/debian_bookworm)
