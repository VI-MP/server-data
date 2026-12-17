# jumptest

Shows how other players' jumps look in your game, standing still, walking and running, for several ways of
playing a jump (`vimp_jump_style`), and measures each one.

1. On the server: `ensure jumptest` (in `server.cfg`, or in the server console).
2. Start the bot against that server: `vimp-bot --jumptest --server <ip>:7788` (it joins as `jumpbot` and
   stands 5 m in front of you).
3. In game, stand still facing the bot and type `/jumptest` in chat. Optional: the styles to try, e.g.
   `/jumptest 5 15` (default: 18 5 15). `/jumptest stop` ends it.

For each style the bot jumps 3 times standing, 3 walking and 3 running (about 35 s a style). Your game watches
the bot's copy for each jump and prints in chat and in `vimp.log` (lines starting with `[jumptest]`):
`PASS` if the copy rose 0.25 m or more, how high it rose against the bot's 0.55 m, and whether the jump
animation played. A summary per style comes at the end. The client's own `jump test:` lines in `vimp.log` say the
same from inside the client. When it ends, jumps are played your own way again.

Styles (client `jump_mode` ways): 18 (default) `TASK_JUMP`, and the sender's height when no jump animation comes
in 400 ms (16: in 150 ms; 17: a standing copy cleared first); 5 only the sender's height (the default before); 15 only `TASK_JUMP`; also 6 `TASK_CLIMB`, 9 `TASK_CLIMB`
and the height, 8 `_TASK_JUMP_2` and the height. 19 and 20 are 18 with a standing copy held differently: 19 `TASK_STAND_STILL(2600)` given every 2 s
(not endless), 20 no task, only a move blend ratio of 0 (`/jumptest 18 19 20` compares them).

Unattended: `set jumptest_auto "18 5 15"` (and optionally `set jumptest_auto_wait 30`) in `server.cfg` starts the
test by itself once a player and the bot have both been in that many seconds (once per server start).

## Plans and measures

`set jumptest_plan <plan>` (read at each round) picks what the bot does: `jumps` (default: 3 standing, 3 walking and
3 running jumps), `walk` (4 walks across), `run` (4 runs across), `stand` (5 standing jumps), `runjump` (4 running
jumps), `walkjump` (4 walking jumps), `aim` (aiming at you standing, then walking) and `aimrun` (aiming while running).
From the server console: `jumptest any 21` starts a round for the first player who is not the bot.

For each part your game follows the bot's copy every frame and prints one line, OK or BAD with why: `jerks` (its
speed changed faster than a person's, over 100 ms: a snap), `zsnaps` (its height jumped), `back` (it went backwards),
`stalls` (it nearly stopped halfway), `lat` (how far it left the bot's line), `speed` (its speed against the bot's in
the middle of the line), `ends` (how far from the bot's stop it stopped), `drift` (standing parts), `rose`/`anim`
(jumps) and `face` (aiming: how far it faced away from you). `vimp.log` also gets a `trace` line per part (every
100 ms: time, metres along the line, metres beside it, heading).
