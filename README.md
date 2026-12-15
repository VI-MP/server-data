# VI:MP server data

What you need to run your own VI:MP server, without the mod's source: an example `server.cfg` and the default
resources. More resources: [resources.vimp.app](https://resources.vimp.app).

## Start a server

1. Get `vimp-server.exe` from the latest [VI:MP release](https://github.com/VI-MP/VI-MP/releases) (it is in the zip
   and in the installer's folder; the release's `server` folder already has a copy of this repo).
2. Clone this repo, or download it as a zip, and put `vimp-server.exe` beside `server.cfg`:
   ```
   git clone https://github.com/VI-MP/server-data.git
   ```
3. Start it with the config: `vimp-server --cfg server.cfg`. The resources are read from `resources/` beside it.

The full guide, with every setting and how to open the ports: [vimp.app/host](https://vimp.app/host).

## The resources

`server.cfg` starts these (`ensure`). Remove a line, or the folder, to do without one: the parts of VI:MP marked
"for every player" are then off for everyone on your server; no player setting brings them back.

| Resource | What it does |
|---|---|
| `oxmysql`, `mysql-async` | FiveM's `MySQL.*` for scripts, on the server's own database (SQLite) |
| `sessionmanager` | Who is in the session, for scripts and the server window |
| `spawnmanager` | Spawn points, `spawnPlayer` and auto-respawn |
| `basic-gamemode` | Where players start, who they are and that they come back after dying, with `spawnmanager` |
| `hardcap` | Refuses players past `sv_maxclients` |
| `chat` | The text chat, with who joins, leaves and dies (for every player) |
| `playerlist` | The player list (for every player) |
| `playernames` | Name tags over the other players (for every player) |
| `playerblips` | The other players on the minimap and the map (for every player) |
| `pvp` | `/passive`, `/pvp` and `/team` |
| `admin` | `/players`, `/tp`, `/bring` and `/announce`, only for who you allow in `server.cfg` |

In `resources/` but off (remove the `#` in `server.cfg`): `vimp-speedometer`, `hello` (an example to start your
own from) and `jumptest`; `jumptest` and `pma-test` are test resources for VI:MP's developers.

## Changing them

This repo is where the default resources live. The main repo, [VI-MP/VI-MP](https://github.com/VI-MP/VI-MP),
includes it as a git submodule (`server-data/`), pinned to one commit: its server tests use these files, and each
release packs the commit it points to. So a change goes like this:

1. A pull request here. The [Check](.github/workflows/check.yml) workflow runs [`tools/check.py`](tools/check.py)
   (every `ensure`d resource exists and has its `fxmanifest.lua`).
2. Then, in VI-MP/VI-MP, move the submodule to the new commit (`git -C server-data pull origin main`, commit
   `server-data`), with the server change that goes with it if there is one.

## Licence

GPL-3.0-or-later ([LICENSE](LICENSE)), like VI:MP. `hardcap`, `sessionmanager` and `spawnmanager` are adapted from
[vimp](https://github.com/Geckomacabre/vimp) (commit c4a47fe, GPL-3.0-or-later, copyright the vimp contributors);
each of those files says so at its top.
