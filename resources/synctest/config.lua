-- synctest: where the lanes go and how big they are. Change it here and `restart synctest`.
Config = {}

-- Where /synctest takes you: { x = , y = , z = , heading = }. z = 0 finds the ground there; without a heading you
-- keep the one you had. The bots run their lanes there, facing the heading, from
-- the moment they join; /synctest puts you behind them. The lanes start 8 m in front of you and run the way you face. The default is a runway of
-- Vice City International Airport ("Runway", Airport, from the GTA VI Landmarks Data by gtadb.org, CC BY 4.0: a
-- community-placed, approximate point), where there is room for all of them.
-- z = 4.7 is where a player stood there in the game (17 Dec), so the bots can wait there before anyone asks.
Config.spot = { x = -2860.3, y = -273.1, z = 4.7, heading = 0.0 }

-- Where the `swim` bot swims, away from the other lanes; /synctest water takes you there. "Atlantic Ocean" of the same
-- landmarks data, off Ocean Beach; z is about the sea's surface. Not seen in the game yet: once you are there the bot
-- swims at the height you float at, in front of you. nil: it swims on its lane, on dry ground.
Config.water = { x = 3147.4, y = 1206.8, z = 0.5, heading = 0.0 }

-- When the game does not say where the ground is at the spot (it found none on the first try in the game), the
-- player is let down from this height (metres) and the lanes go where they land: keep it a little above the ground
-- there, so the fall does not hurt.
Config.fallbackZ = 6.0

-- Each lane's length and the space between two lanes (metres). 15 lanes: 10 people's, then 5 cars a little farther
-- apart, about 57 m wide in all.
Config.length = 25.0
Config.gap = 3.0

-- With more bots than this, only the first 15 lanes line up; the others wait out of sight until someone starts them
-- (/bots, or /synctest start <lane>).
Config.row = 20

-- Cars within this many metres of the lanes' middle are hidden from everyone each time the bots line up (the ones an
-- earlier run left, and anybody's parked there): /synctest clear does it at any time.
Config.clearRadius = 40.0

-- Start by itself for the first player who is not a bot, once the bots and that player have been in this many
-- seconds (once per server start), as /synctest would. nil: only by /synctest.
Config.autoStartAfter = 15
