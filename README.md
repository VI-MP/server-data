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
| [`vimp-loadscreen`](resources/vimp-loadscreen/README.md) | The loading screen, in VI:MP's design: the server's name, players, how far the join is, tips and links (its `config.lua`). A server with a loading screen of its own starts that one instead |
| `oxmysql`, `mysql-async` | FiveM's `MySQL.*` for scripts, on the server's own database (SQLite) |
| `sessionmanager` | Who is in the session, for scripts and the server window |
| `spawnmanager` | Spawn points, `spawnPlayer` and auto-respawn |
| `basic-gamemode` | Where players start, who they are and that they come back after dying, with `spawnmanager`; a player the game brings back on a hospital's roof is put at its door |
| `hardcap` | Refuses players past `sv_maxclients` |
| `chat` | The text chat, with who joins, leaves and dies (for every player) |
| [`vimp-appearance`](resources/vimp-appearance/README.md) | Freeroam character studio. Use `/character` on foot to choose a model, proportions and clothes, or `/look <name>` to become someone else with one line. |
| `playerlist` | The player list (for every player) |
| `playernames` | Name tags over the other players (for every player) |
| `playerblips` | The other players on the minimap and the map (for every player) |
| `voice` | Voice chat: push to talk, heard by the players nearby (`setr voice_range 15`), and its HUD (for every player). VI:MP has no voice chat of its own: without a voice resource no microphone opens. `pma-voice` can take its place |
| `pvp` | `/passive`, `/pvp` and `/team` |
| `admin` | `/players`, `/tp`, `/bring`, `/spectate` (a camera behind any player, wherever they are) and `/announce`, only for who you allow in `server.cfg` |

**Server-side session roster.** With `sessionmanager` started,
`exports.sessionmanager:getSessionInBucket(bucket)` returns a fresh table keyed by
numeric player server ID, each value `{ name, since }` (same shape as
`getSession()`; `since` is the server game timer at join or resource restart).
Pass an integer routing bucket, including `0` for the default world. Missing,
non-numeric, out-of-range or empty buckets return an empty table, never the
whole server. The export reads the current *applied* routing assignments;
a queued change made in the same script turn may not yet be reflected.
Disconnected players are removed when the resource handles `playerDropped`.
Use `pairs(roster)`, not `#roster`, to enumerate it. This is a connected
roster for a dimension, not a list of nearby entities, a team, queue, or
reservation to rejoin. The original `getSession()` remains unfiltered.

In `resources/` but off (remove the `#` in `server.cfg`): `vimp-speedometer`, `hello` (an example to start your
own from), `jumptest`, [`synctest`](resources/synctest/README.md) (53 bots, a camera and a button for each, to check how
other players look in your game), and [`vimp-derby`](resources/vimp-derby/README.md) (Destruction Derby for a dedicated instance).
`jumptest` and `pma-test` are test resources for VI:MP's developers.

[Team pings](resources/team-pings/README.md) is also available. It is off by default and sends temporary map markers only to ACE-approved teammates in the same routing bucket.

### Updating an older server.cfg

Voice chat became the `voice` resource after VI:MP 0.3.3-beta.10 (until then it was built in and always on). A `server.cfg` from before has
no `ensure voice`, so its players would have no voice: add the line (and copy `resources/voice` if your folder
lacks it). VI:MP's window does this once by itself for the `server\server.cfg` it hosts, unless that file already
names `voice` (even as `#ensure voice`) or `pma-voice`.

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
