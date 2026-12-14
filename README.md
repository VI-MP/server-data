# VI:MP server data

What you need to run your own VI:MP server, without the mod's source: an example `server.cfg` and the base
resources (sessions, spawning, player blips, admin commands, MySQL for scripts, a speedometer and an example to
start from). More resources: [resources.vimp.app](https://resources.vimp.app).

## Start a server

1. Get `vimp-server.exe` from the latest [VI:MP release](https://github.com/VI-MP/VI-MP/releases) (it is in the zip
   and in the installer's folder).
2. Clone this repo, or download it as a zip, and put `vimp-server.exe` beside `server.cfg`:
   ```
   git clone https://github.com/VI-MP/server-data.git
   ```
3. Start it with the config: `vimp-server --cfg server.cfg`. The resources are read from `resources/` beside it.

`server.cfg` says which resources start (`ensure`) and has the optional ones commented out. The full guide, with
every setting and how to open the ports: [vimp.app/host](https://vimp.app/host).

## Where it comes from

The files are those of the main repo's `testdata/example` folder ([VI-MP/VI-MP](https://github.com/VI-MP/VI-MP)),
where the server's tests also use them. The [Sync](.github/workflows/sync.yml) workflow copies them here every hour
from the `develop` branch, only when they pass [`tools/check.py`](tools/check.py) (every `ensure`d resource exists
and has its `fxmanifest.lua`). A change to them goes into the main repo; do not edit `server.cfg` or `resources/`
here, the next sync would undo it. Your own server's copy is yours to change.
