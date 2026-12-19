# vimp-derby

An opt-in Destruction Derby mode for VI:MP. Players queue in one lobby, drive on an arena above the ground or water, and try to be the last driver still in. This is intended for a dedicated Derby instance: the resource can move players to its lobby and protect their characters while they participate.

## Set up

1. Use matching VI:MP server and client builds with the server-side seat and vehicle position natives (server startup tested on 0.3.5-beta.8). Install the complete `resources/vimp-derby` directory next to the other resources. Keep the directory name: existing Derby arena settings and scores are stored with its resource key.
2. For a dedicated test server, make a separate copy of the server-data tree, and name the example config `server.derby.cfg` alongside its `resources/`. Keep it separate from production, including its data directory. Ensure `chat` for commands and messages, then enable Derby by uncommenting `#ensure vimp-derby`. No external database is required. Example:

   ```cfg
   # Keep the other resource lines from the example server.cfg.
   # If chat is already enabled, do not add it twice.
   ensure chat
   ensure vimp-derby

   # Optional: give admins access to /ddadmin. Replace this example value locally.
   add_ace group.admin command.ddadmin allow
   #add_principal identifier.license:<your-license> group.admin
   ```

3. Start with `vimp-server --cfg server.derby.cfg` (or set that config in your test panel). Set a distinct name and ports if running beside another server. Keep the production config, system paths, and player data out of this repository.
4. The default map settings in `config.lua` include Sahara Arena. Verify the lobby and spawn points on the exact game build first. Use `/ddadmin arena sahara` followed by `/ddadmin start` for a one-driver smoke test. Use two clients for collisions and three for late join/observation.

Only start one resource that controls player spawning and round placement on a standalone Derby server; if a custom freeroam or spawn resource also teleports everyone, configure it not to interfere. The commands and messages are currently in Spanish.

## How a round works

- An optional automatic queue opens at join. At the minimum player count the lobby countdown begins; a full queue uses the shorter countdown. A driver not ready when the preparation timer ends does not race. Players joining mid-round wait for the next one.
- Drivers receive cars on the selected arena and remain frozen through the start countdown. Cars fight inside a shrinking zone. Falls, water, leaving the zone or car for too long, idling, and running out of car HP can eliminate a driver. Tune timers, damage, models and arena rotation in `config.lua`.
- Collision reports are checked against the two assigned cars, their current drivers and their most recent synchronized positions. A player may still enter if vehicle synchronization is late, but uncorroborated impacts do not count. The server does not simulate GTA physics.
- The last surviving driver wins. If time runs out, surviving drivers tie. Victory, credited eliminations, and time-limit survivals award configurable points. Points and arena calibration are local to the server and are not shipped with the resource.

## Commands

| Command | What it does |
| --- | --- |
| `/dd entrar` / `/dd salir` | Join or leave the queue; leaving a live round also withdraws the driver |
| `/dd estado` / `/dd top` | Show the current phase or top scores |
| `/ddadmin start` / `/ddadmin stop` | Force-start a queued round or stop the current match |
| `/ddadmin arenas` / `/ddadmin arena <id>` | List arenas or pick the next one |
| `/ddadmin setarena <id> [radius] [name]` | Set the arena center to your current position |
| `/ddadmin addspawn <id>` | Add a spawn point; face the arena center first |
| `/ddadmin clearspawns <id>` / `/ddadmin reset <id>` | Clear saved spawn points or restore defaults |
| `/ddadmin setlobby` | Set the lobby to your current position |

Arena edits saved through the commands override the checked-in defaults. Set explicit spawn heights on bridges and roofs: querying ground height can pick the wrong level. Use the known, checked-in spawn points as your starting point rather than copying a live server database.

## Validation and rollback

- From this resource directory, run `lua5.4 tests/server_spec.lua` and `lua5.4 tests/client_spec.lua client.lua`. From the server-data root, run `lua5.4 resources/vimp-derby/tests/zone_test.lua` for arena geometry. These tests do not run GTA or reproduce physics.
- Test spawn alignment, exit and fall handling, countdown, time-limit ties, disconnection, and two consecutive clean rounds in a real client. With two identical car models, a collision should not swap drivers or cause an unintended explosion. Confirm other drivers still see the correct car and that cleanup does not remove unrelated vehicles.
- Test a copy of your configuration on a separate instance first. In Pterodactyl, create and verify a backup of the currently deployed resource, configuration, and server data before an authorized rollout. Preserve the old package while validating. If the update fails, stop the resource and restore its previous package/config; restore data only if necessary and after preserving current data. Keep the production installation private.

## Licenses and credits

Resource code and documentation are covered by the repository's [GPL-3.0-or-later license](../../LICENSE). Bundled Barlow Condensed fonts are copyright The Barlow Project Authors and are licensed separately under [SIL OFL 1.1](html/fonts/OFL-BarlowCondensed.txt).

Earlier versions credited place examples from Cookie Trainer / [GTADB](https://gtadb.org/) under CC BY 4.0. No trainer or game assets are included with this resource.
