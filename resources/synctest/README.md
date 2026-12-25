# synctest

Does what other players do look right in your game? This resource answers that with bots: each one is a player of its
own (`vimp-bot`), sends what a player's game sends, and does one thing over and over. There are 53: walking, jumping,
shooting, fighting, driving, a car's lights and doors, animations. You look at each one from close by and say whether
it looks right.

- [Test them](#test-them): in the game, with a camera and buttons
- [From the console](#from-the-console): the same without touching the game, for scripts and AI assistants
- [One bot at a time](#one-bot-at-a-time): the orders
- [What each bot of the row does](#what-each-bot-of-the-row-does)

## Test them

On Windows, with VI:MP's zip or installer (it has the server, the bots and this resource). Everything stays on your PC.

1. In the folder of `vimp.exe`, start the server that comes for this. Leave its window open:

   ```powershell
   .\vimp-server.exe --cfg server\sync-test.cfg --bind 127.0.0.1:7788
   ```

2. Open `bots.cmd`, in `server\resources\synctest`. All the bots come in; it takes about 15 seconds.
3. Join with the game: `.\vimp.exe play 127.0.0.1:7788`. You are taken to a runway of the airport, and the first 15 bots
   line up in front of you.
4. Press **Home**, or type `/bots`, and then **Test them one by one**. One bot comes, alone, with the camera on it. The
   card says what it does and what has to look right. Mark it **Good**, **Bad** or **Unsure** (`5`, `6`, `7`), and the
   next one comes. The one that swims is the last: it is in the sea, so go to it (`G`).
5. The result is under the list, ready to copy into a
   [sync test report](https://github.com/VI-MP/VI-MP/issues/new?template=sync_test.yml). Each mark is in your game's log too.

You can leave at any time and go on later: the marks stay until the resource restarts. Nor do you have to go in order:
the list starts and stops any bot.

| In the panel | |
|---|---|
| Drag, wheel | Turn the camera, closer or farther |
| `1` `2` `3` `4` | The bot's front, back, side and top |
| `C` | The camera stays still and turns towards the bot (small jumps show best this way), or goes with it |
| Space, `R` | Stop or start the bot, start it over |
| `G`, `T` | Go to it, bring it here |
| `O`, `H` | Leave only it in sight, hide it |
| Up, Down | Another bot |

It is in Spanish if your launcher is, and in English otherwise.

**On another server.** `ensure synctest` in its `server.cfg`, with `set sv_maxclients 64`, and `bots.cmd <ip>:<port>`. Only on
a server of your own: while it runs, anyone there can use `/synctest` and the panel. `vimp-bot` comes with the Windows
zip and installer, not with the server-only downloads, but the bots can join from another PC. For a few of them, or on
Linux: `vimp-bot --synctest --server <ip>:<port> --lanes jump,runjump` (without `--lanes`, the row's 15; `--list-lanes` has
the names).

**How far they are to be trusted.** The bots send a player's messages, so what you see is your client playing someone
else's moves. They do not run a game: whether a real player's game sends the right thing takes two people
([SYNC-TESTING.md](https://github.com/VI-MP/VI-MP/blob/develop/docs/SYNC-TESTING.md), part C). A place of its own for each
bot needs `vimp-bot` 0.3.7 or later. From server 0.3.8 on you are sent what is around the bot on camera as if you stood
beside it, so distance does not make it look worse. Your game only loads the ground around you: beyond 150 m the panel
asks you to go to the bot or to bring it.

## From the console

Everything can be asked from the server's console (its window, or its standard input), so a script or an AI assistant
can go through the bots without sending a key to the game. A person joins once; `synctest list` says their player id
(here, 1).

| Line | What happens |
|---|---|
| `synctest list` | The players' ids, and which lanes are going, stopped and out of sight |
| `synctest only jump 1` | Only the bot of `jump` is left in sight, in front of player 1 |
| `synctest watch jump 1` | Player 1's camera goes to it (the panel opens; `watch off 1` closes it) |
| `synctest start jump 1` | It starts over |
| `synctest 1` | The row again |

For each lane of `list`: `only`, `watch`, wait a second or two, take several captures of the game in a row, and compare
them with what [`html/lanes.js`](html/lanes.js) says the bot does (`does`) and what has to look right (`look`). A round takes
from 3 to 30 seconds, so look at it whole. Write down GOOD, BAD or UNSURE from what was seen, never from a log that says
something was sent. `swim` last: `synctest water 1` takes the player there.

## The row

`/synctest`, on foot, takes you to the test spot (`Config.spot`: a runway of the airport), and the bots line up in front of
you, the lanes running the way you face. `/synctest here` lines them up where you stand instead, `/synctest stop` stops
them where they are. Until then the bots already run their lanes at the spot (as soon as they join), so the others in the
server see them there and not at 0, 0. From the server console: `synctest [here|water|stop] <player id>`.

With up to 20 bots (`Config.row`) all of them line up. With more, only the 15 below do, and the others wait out of sight
until someone starts them.

The `swim` bot swims in the sea, at `Config.water`: `/synctest water` takes you there, and it swims in front of you at the
height you float at. The other lanes stay where they are.

Each time the bots line up, the cars on the lanes are hidden from everyone first (`Config.clearRadius`, 40 m from
the lanes' middle): the ones bots of an earlier run left behind, and anybody's parked there; a car within 4 m of a
player is left alone. The server cannot delete a car, so it moves it to a routing bucket no one is in, and drops it
once unused for `vimp_vehicle_keep` minutes. `/synctest clear` does it at any time. The bots let their own cars go
when they leave by themselves (`--seconds`); killed, their cars are cleared the next time.

With `Config.autoStartAfter` (15 s by default) it starts by itself for the first player who joins with the bots
there, once per server start: no keys needed for an unattended run. If someone has already given an order to one bot
(below), it leaves them as they are.

## One bot at a time

`/synctest <order> <lane>` is for the bot of one lane: `/synctest stop walk`.

| Order | What happens |
|---|---|
| `start` | It starts over, in its lane |
| `stop` | It stays where it is |
| `bring` | It comes in front of you, straight ahead or on the nearest free lane, and starts over there |
| `goto` | You go to where its lane is seen from |
| `only` | All the others go out of sight |
| `hide` | It goes out of sight |

A bot that needs another one brings it along: `melee` (with `shoot`), `gunner` (with `driveby`), and either of `duel` and
`victim`, `brawl` and `rival`, `grab` and `held`. In place of a lane, `all` works with `start` (the row, where you stand),
`stop` and `hide`. `/synctest` puts them all back in the row. From the server console it is
`synctest <order> <lane> [player id]`, and from another resource
`exports.synctest:order(<player id>, '<order>', '<lane>')` and `exports.synctest:list()`.

## Plates and dents

Each bot's car carries the plate `SYNC <lane number>`, so a car in your game shows which bot it belongs to (plate
sync, `HELLO_PLATES`). To check dents, sit in a car, dent it, and type `/synctest dent`: the bot of the `car` lane
takes a car of that model with exactly those dents (`GetVehicleDeformationData`, `HELLO_DEFORMATION`), and keeps
them for every new car until the resource restarts. Look at its car in your game: the dents should match yours.
A client without deformation sync answers that it cannot read dents.

## What each bot of the row does

Left to right. The other ones are in [`html/lanes.js`](html/lanes.js).

| Lane | What the bot does |
|---|---|
| `walk` | Walks to the far end, stops 2 s, turns and walks back |
| `run` | The same, running (5 m/s) |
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
