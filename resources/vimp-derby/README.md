# vimp-derby

An opt-in Destruction Derby mode for VI:MP. The lobby and garage remain open to free-roam players; merely connecting or visiting either place never queues someone or moves them. Step onto a marked arena entry pad to race. There is one active match per server, with a separate queue for each arena.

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

- The countdown starts when enough players have joined the same arena pad. A full queue uses the shorter countdown once it reaches the smaller of the arena’s spawn count and the global player cap. Entrants waiting at other pads do not count. A driver not ready when the preparation timer ends does not race. Players joining mid-round wait for the next one.
- Drivers receive cars on the selected arena and remain frozen through the start countdown. Cars fight inside a shrinking zone. Falls, water, leaving the zone or car for too long, idling, and running out of car HP can eliminate a driver. Tune timers, damage, models and arena rotation in `config.lua`.
- Collision reports are checked against the two assigned cars, their current drivers and their most recent synchronized positions. A player may still enter if vehicle synchronization is late, but uncorroborated impacts do not count. The server does not simulate GTA physics.
- The last surviving driver wins. If time runs out, surviving drivers tie. Victory, credited eliminations, and time-limit survivals award configurable points. Points and arena calibration are local to the server and are not shipped with the resource.

## Lobby, garage and entry pads

- **Lobby:** meet other players freely. This is not a queue.
- **Garage:** enter on foot and open it with **J** or `/ddgarage`. Pick a vehicle for future rounds; the server saves the selection when a stable player identity is available. Browse the catalog without changing the saved vehicle, then use **Equipar** to save it. The camera and temporary preview are client-local and the menu never joins a queue. The menu releases controls when you leave or move to the grid.
- **Arena entry:** look for the named native map marker or the contextual zone hint. Stand briefly on the pad for your chosen arena. Leaving the pad before the match reserves its drivers takes you out of the queue. The actual fighting platform is distinct from the entry pad. The server validates height as well as horizontal distance so another floor does not count.
- **Charged ram:** when you are an active driver, **H** or `/ddpower` arms your next corroborated collision for a short window. It spends the charge and adds bonus Derby HP damage only on a valid hit; other drivers get a cue to avoid you. No physical push is applied to other cars.
- The experience uses the project's [VI:MP identity kit](https://github.com/VI-MP/VI-MP/blob/687eba4b2cdc7d1930627485565fc9fde5f3f3ff/docs/IDENTITY.md). The HUD distinguishes statuses with words and symbols, not just color.

The checked-in garage and entry coordinates near the existing lobby are **starting points**, not surveyed locations. In GTA, confirm that each pad is reachable at its configured Z, does not overlap the garage or another pad, and has a clear approach on foot. Validate the map markers and the NUI fallback on the server/client build you deploy. Actual GTA paint or tuning parts are not part of this version.

## Map and camera

Open the pause map and look for **Derby Arcade**. The lobby and garage have named pins, and the Arenas group lists entry pads and their queue counts. Reopen the map to refresh it. Older clients keep the regular pins and nearby on-screen hints. During countdown and play, a separate native radius tracks the circular arena in whole meters. Polygon arenas do not show a misleading circle.

Use **← / →** to browse and **Q / E** to orbit the selected vehicle. Without a native provider, the two stock entries have stylized, client-side 3D illustrations labeled **Vista ilustrativa**. They are not exact models or a source of handling data. Additional vehicle IDs remain selectable without artwork. Browsing never equips the car.

Once the driver is seated, the camera sweeps around the actual grid vehicle for up to 3.2 seconds. It releases before the final two seconds, on cancellation, or when another camera takes over. Set `Config.GridCamera = false` to disable that shot.

## Optional live showroom

With a verified owner-scoped provider and a surveyed `Config.Garage.Showroom.Anchor` (`x`, `y`, `z` and optional `heading`), the selector replaces the illustration with an elevated **in-game camera** aimed at the actual vehicle. Q and E turn the camera in quarter turns. This provider is optional and is not included in the resource.

For a dedicated **single-client test instance only**, set `Config.Garage.Showroom = { AllowWorldSpawnForTest = true, Anchor = { x = ..., y = ..., z = ..., heading = ... } }` using a surveyed paved point outside traffic and the arena. No test anchor is set by default. From the server console, `ddshowroomtrial <server player id>` grants the test for up to ten minutes if the player is alone and Derby is idle. Additional players or a match revoke the trial immediately. The test provider freezes the real car, disables collision and locks it, replaces stale selections, and deletes the car on normal exit. Do not enable it on public servers or reload the resource while a car is loading: the regular game spawner cannot guarantee cleanup if the resource VM dies or the native itself times out. The chat catalog remains available without NUI.

## Commands

| Command | What it does |
| --- | --- |
| `/dd entrar` / `/dd salir` | Opt back in on a valid entry pad / leave the queue or withdraw from a match |
| `/ddgarage` / `/ddpower` | Open the garage near its marker / arm the charged ram during a match |
| `/dd autos` / `/dd auto <id>` | List available vehicle IDs and your selection / select your car while on foot in the garage and out of the match. Works when the NUI is unavailable and never queues you. |
| `/ddringrate 8\|15` | Compare 8 Hz (default) and 15 Hz near a visible projected ring, on this client only |
| `/ddring off` / `/ddring on` | Hide or restore the world ring without affecting map pins or the queue |
| `/dd estado` / `/dd top` | Show the current phase or top scores |
| `/ddadmin start` / `/ddadmin stop` | Force-start a queued round or stop the current match |
| `/ddadmin arenas` / `/ddadmin arena <id>` | List arenas or pick the next one |
| `/ddadmin setarena <id> [radius] [name]` | Set the arena center to your current position |
| `/ddadmin setentry <id> [radius]` | Set an arena entry pad at your current position |
| `/ddadmin setgarage [radius]` | Move the garage to your current position |
| `/ddadmin addspawn <id>` | Add a spawn point; face the arena center first |
| `/ddadmin clearspawns <id>` / `/ddadmin reset <id>` | Clear saved spawn points or restore defaults |
| `/ddadmin setlobby` | Set the lobby to your current position |

Arena edits saved through the commands override the checked-in defaults. Set explicit spawn heights on bridges and roofs: querying ground height can pick the wrong level. Use the known, checked-in spawn points as your starting point rather than copying a live server database.

## Validation and rollback

- From this resource directory, run `lua5.4 tests/server_spec.lua`, `lua5.4 tests/arcade_spec.lua` and `lua5.4 tests/client_spec.lua client.lua`. From the server-data root, run `lua5.4 resources/vimp-derby/tests/zone_test.lua` for arena geometry. Also run `lua5.4 tests/arcade_client_spec.lua client.lua` and `lua5.4 tests/markers_spec.lua .` from the resource directory. These tests do not run GTA or reproduce physics.
- Test spawn alignment, exit and fall handling, countdown, time-limit ties, disconnection, and two consecutive clean rounds in a real client. With two identical car models, a collision should not swap drivers or cause an unintended explosion. Confirm other drivers still see the correct car and that cleanup does not remove unrelated vehicles.
- Test a copy of your configuration on a separate instance first. In Pterodactyl, create and verify a backup of the currently deployed resource, configuration, and server data before an authorized rollout. Preserve the old package while validating. If the update fails, stop the resource and restore its previous package/config; restore data only if necessary and after preserving current data. Keep the production installation private.

## Licenses and credits

Resource code and documentation are covered by the repository's [GPL-3.0-or-later license](../../LICENSE). Bundled Barlow Condensed fonts are copyright The Barlow Project Authors and are licensed separately under [SIL OFL 1.1](html/fonts/OFL-BarlowCondensed.txt).

Earlier versions credited place examples from Cookie Trainer / [GTADB](https://gtadb.org/) under CC BY 4.0. No trainer or game assets are included with this resource.
