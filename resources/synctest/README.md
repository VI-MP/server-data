# synctest

A row of bots in front of you, each doing one thing a player does over and over on its own lane, to see at a
glance how other players look in your game.

1. On the server: `ensure synctest` (in `server.cfg`, or in the server console).
2. Start the bots against that server: `vimp-bot --synctest --server <ip>:7788`. They join as `sync-walk`,
   `sync-run` and so on: the name tags say which lane is which.
3. In game, on foot, type `/synctest`. It takes you to the test spot (`Config.spot`: a runway of the airport),
   and the bots line up in front of you, the lanes running the way you face. `/synctest here` lines them up
   where you stand instead, `/synctest stop` stops them where they are. Until then the bots already run their lanes
   at the spot (as soon as they join), so the others in the server see them there and not at 0, 0. From the server console:
   `synctest [here|water|stop] <player id>`.
4. The `swim` bot (`vimp-bot --synctest --lanes swim`) swims in the sea, at `Config.water`: `/synctest water` takes you
   there, and it swims in front of you at the height you float at. The other lanes stay where they are.

Each time the bots line up, the cars on the lanes are hidden from everyone first (`Config.clearRadius`, 40 m from
the lanes' middle): the ones bots of an earlier run left behind, and anybody's parked there; a car within 4 m of a
player is left alone. The server cannot delete a car, so it moves it to a routing bucket no one is in, and drops it
once unused for `vimp_vehicle_keep` minutes. `/synctest clear` does it at any time. The bots let their own cars go
when they leave by themselves (`--seconds`); killed, their cars are cleared the next time.

With `Config.autoStartAfter` (15 s by default) it starts by itself for the first player who joins with the bots
there, once per server start: no keys needed for an unattended run.

## Plates and dents

Each bot's car carries the plate `SYNC <lane number>`, so a car in your game shows which bot it belongs to (plate
sync, `HELLO_PLATES`). To check dents, sit in a car, dent it, and type `/synctest dent`: the bot of the `car` lane
takes a car of that model with exactly those dents (`GetVehicleDeformationData`, `HELLO_DEFORMATION`), and keeps
them for every new car until the resource restarts. Look at its car in your game: the dents should match yours.
A client without deformation sync answers that it cannot read dents.

Left to right:

| Lane | What the bot does |
|---|---|
| `walk` | Walks to the far end, stops 2 s, turns and walks back |
| `run` | The same, running (4 m/s) |
| `sprint` | The same, sprinting (6.5 m/s) |
| `jump` | Stands at the near end facing you and jumps every 3 s |
| `runjump` | Runs to the far end and back, jumping every 2.5 s |
| `crouch` | Walks crouched |
| `aim` | Walks to the far end and back with a pistol up at you |
| `shoot` | Stands at the near end and shoots bursts of three down its lane (0-damage shots) |
| `melee` | Stands at the near end and fights `sync-shoot`, its neighbour, 4 s, stops 3 s (a fight with no one shows nothing on a copy) |
| `rifle` | Stands at the near end with its back to you and an assault rifle on its back: draws it, aims down its lane, fires a burst of six, lowers it and puts it back on its back, every 10 s |
| `car` | In its car: drives to the far end, stops, backs up to the near end |
| `carride` | Walks to its car, gets in, drives to the far end, backs up, gets out and walks off |
| `steer` | Sits in its parked car (handbrake on) and turns the wheel all the way left, then all the way right, every 8 s |
| `hazards` | Sits in its parked car, engine on: the left indicator 3 s, the right one 3 s, then both (hazard lights) 3 s, every 13.5 s |
| `ambulance` | Sits in a parked ambulance, engine and headlights on: siren lights alone 4 s, then with the sound 5 s, three honks of the horn, the hazard lights, the high beams, every 18 s |

The lanes start 8 m in front of you, where you end up standing. The game only says where the ground is once it has
loaded it: the resource asks from high up, then from lower and lower over the spot, and if it still gets no answer
lets you down from `Config.fallbackZ` (6 m). `config.lua` sets the spot, the lanes' length (25 m) and the space between
them (3 m; the car lanes get 3 m more). The bots send what a player's game sends (poses, the MOTION, WEAPON, LOADOUT and
VEHICLE nodes, jump, shot, melee and get in / get out events, the car's controls and its state: lights, siren,
horn, indicators), so what you see is your client
playing another player's moves, not the bots' own animation. They take the ground to be as high as where you
stand: keep to flat ground.
