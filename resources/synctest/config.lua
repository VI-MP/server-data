-- synctest: where the lanes go and how big they are. Change it here and `restart synctest`.
Config = {}

-- Where /synctest takes you: { x = , y = , z = , heading = }. z = 0 finds the ground there; without a heading you
-- keep the one you had. The lanes start 8 m in front of you and run the way you face. The default is a runway of
-- Vice City International Airport ("Runway", Airport, from the GTA VI Landmarks Data by gtadb.org, CC BY 4.0: a
-- community-placed, approximate point), where there is room for all of them.
Config.spot = { x = -2860.3, y = -273.3, z = 0.0 }

-- Each lane's length and the space between two lanes (metres). 11 lanes: 9 people's, then 2 cars a little farther
-- apart, about 45 m wide in all.
Config.length = 25.0
Config.gap = 3.0

-- Start by itself for the first player who is not a bot, once the bots and that player have been in this many
-- seconds (once per server start), as /synctest would. nil: only by /synctest.
Config.autoStartAfter = 15
