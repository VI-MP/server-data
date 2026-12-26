-- spawnmanager and basic-gamemode on a pretend game: `lua5.4 tests/spawn_spec.lua` from the repository's folder.
-- It says when and where a player spawns, not how the real game takes the natives.
local failures = 0
local function check(ok, what)
    print((ok and 'ok   ' or 'FAIL ') .. what)
    if not ok then failures = failures + 1 end
end

-- A game: `events` is { {ms, function(g)} ... }. Both resources share its clock; each has its own globals.
local function run(config, ms, events, setup)
    local g = { now = 0, pos = { x = -1782.7, y = -1913.0, z = 5.0 }, dead = false, up = true, speed = 0,
        moves = {}, spawns = {}, body = 1, revives = 0, revivable = true }
    if setup then setup(g) end
    local threads, exported = {}, {}
    local function resource(name, files)
        local env = setmetatable({}, { __index = _G })
        env.CreateThread = function(f) threads[#threads + 1] = { co = coroutine.create(f), at = g.now } end
        env.Wait = function(t) coroutine.yield(t) end
        env.GetGameTimer = function() return g.now end
        env.PlayerPedId = function() return 7 end
        env.PlayerId = function() return 0 end
        env.IsEntityDead = function() return g.dead end
        env.GetIsLoadingScreenActive = function() return not g.up end
        env.IsScreenFadedIn = function() return g.up end
        env.IsScreenFadedOut = function() return not g.up end
        env.IsPedInAnyVehicle = function() return g.vehicle or false end
        env.IsEntityInWater = function() return false end
        env.GetEntitySpeed = function() return g.speed end
        env.GetEntityCoords = function() return { x = g.pos.x, y = g.pos.y, z = g.pos.z } end
        env.GetEntityHeading = function() return 0.0 end
        env.SetEntityHeading = function() end
        env.RequestCollisionAtCoord = function() end
        env.ClearPedTasksImmediately = function() end
        env.GetEntityMaxHealth = function() return 200 end
        env.SetEntityHealth = function() end
        env.SetEntityCoords = function(_, x, y, z)
            g.pos = { x = x, y = y, z = z }
            g.moves[#g.moves + 1] = { at = g.now, dead = g.dead }
        end
        env.ResurrectPed = function()
            g.revives = g.revives + 1
            if g.revivable then g.dead = false end
        end
        env.GetEntityModel = function() return g.body end
        env.SetPlayerModel = function(_, m)
            assert(not g.dead, 'a dead player cannot change body')
            g.body, g.bodyAt = math.tointeger(tonumber(m)), g.now
            return true
        end
        env.GetPlayerModelChangeState = function() return 2 end
        env.TriggerEvent = function(n) if n == 'playerSpawned' then g.spawns[#g.spawns + 1] = g.now end end
        env.exports = setmetatable({}, {
            __call = function(_, n, f)
                exported[name] = exported[name] or {}
                exported[name][n] = function(_, ...) return f(...) end
            end,
            __index = function(_, r) return exported[r] end,
        })
        for _, f in ipairs(files) do
            assert(loadfile('resources/' .. name .. '/' .. f, 't', env))()
            if name == 'basic-gamemode' and f == 'config.lua' then
                for k, v in pairs(config) do env.Config[k] = v end
            end
        end
    end
    resource('spawnmanager', { 'config.lua', 'client.lua' })
    resource('basic-gamemode', { 'config.lua', 'client.lua' })
    local e = 1
    while g.now <= ms do
        while events[e] and events[e][1] <= g.now do events[e][2](g) e = e + 1 end
        for _, t in ipairs(threads) do
            if coroutine.status(t.co) ~= 'dead' and t.at <= g.now then
                local ok, wait = coroutine.resume(t.co)
                assert(ok, wait)
                t.at = g.now + (wait or 0)
            end
        end
        g.now = g.now + 10
    end
    return g
end

local SPAWN = { x = -2283.9, y = -5936.5, z = 2.9 }
local function atSpawn(g) return math.abs(g.pos.x - SPAWN.x) < 1 and math.abs(g.pos.y - SPAWN.y) < 1 end
local function die(g) g.dead = true end
local function hospital(g) g.dead, g.pos = false, { x = -1200.0, y = 1100.0, z = 30.0 } end

local g = run({ spawn = SPAWN }, 6000, {})
check(#g.moves == 1 and g.moves[1].at <= 700, 'join: at the spawn point within 0.7 s of the world being up, moved once')
check(#g.spawns == 1 and g.spawns[1] <= 4500, 'join: playerSpawned once')

g = run({ spawn = SPAWN }, 6000, { { 3000, function(w) w.pos = { x = 0, y = 0, z = 0 } end } })
check(atSpawn(g), 'join: put back when VI:MP or the prologue moves the player')

g = run({ spawn = SPAWN }, 6000, { { 2000, function(w) w.pos = { x = SPAWN.x + 8, y = SPAWN.y, z = 3 } end } })
check(#g.moves == 1, 'join: a player who walked a few metres is not pulled back')

g = run({ spawn = SPAWN, model = '0x6B13B6B43F959856' }, 6000, {})
check(g.bodyAt and g.bodyAt >= 3500 and atSpawn(g), 'join: the body changes once the world settled')

g = run({ spawn = SPAWN }, 20000, { { 8000, function(w) w.pos = { x = 0, y = 0, z = 0 } die(w) end } })
check(g.revives == 1 and atSpawn(g) and g.spawns[2] and g.spawns[2] <= 10300, 'death: at the spawn point 2 s later')
check(#g.spawns == 2, 'death: spawned once')

g = run({ spawn = SPAWN }, 30000, { { 8000, die }, { 11000, function(w) w.up = false end },
    { 12000, hospital }, { 13000, function(w) w.up = true end } })
check(atSpawn(g) and #g.spawns == 3, 'death: the game still took the player to the hospital: spawned again')

g = run({ spawn = SPAWN }, 30000, { { 8000, die }, { 12000, function(w) w.pos = { x = 0, y = 0, z = 0 } end } })
check(not atSpawn(g), 'death: a script that teleports the player afterwards is left alone')

g = run({ spawn = SPAWN }, 20000, { { 8000, function(w) w.pos = { x = 0, y = 0, z = 0 } die(w) end } }, function(w) w.vehicle = true end)
check(g.revives == 1 and atSpawn(g) and g.spawns[2] and g.spawns[2] <= 10300, 'death, in a vehicle: at the spawn point 2 s later too')

g = run({ spawn = SPAWN }, 20000, { { 8000, die } }, function(w) w.vehicle = true w.speed = 20 end)
check(g.revives == 1 and atSpawn(g) and g.spawns[2] and g.spawns[2] <= 10300, 'death, in a vehicle that rolls on: 2 s later too')

for _, case in ipairs({ { 'the body never comes to rest', 'speed', 20 }, { 'the revive does nothing', 'revivable', false } }) do
    g = run({ spawn = SPAWN }, 30000, { { 8000, die }, { 18000, hospital } }, function(w) w[case[2]] = case[3] end)
    local corpse = false
    for _, m in ipairs(g.moves) do corpse = corpse or m.dead end
    check(atSpawn(g) and not corpse and #g.spawns == 2 and g.spawns[2] <= 18200,
        'death, ' .. case[1] .. ': waits for the game, then the spawn point; the body is not moved while dead')
end

-- As the real game does it (measured): black at 6 s, alive at the hospital at 7.5 s, and held there until it fades in at 10.8 s.
do
    local events = { { 8000, die }, { 14000, function(w) w.up = false end }, { 15500, hospital } }
    for t = 15510, 18790, 10 do events[#events + 1] = { t, function(w) w.pos = { x = -1200.0, y = 1100.0, z = 30.0 } end } end
    events[#events + 1] = { 18800, function(w) w.up = true end }
    g = run({ spawn = SPAWN }, 40000, events, function(w) w.revivable = false end)
    check(atSpawn(g) and #g.spawns == 2 and g.spawns[2] >= 18800 and g.spawns[2] <= 19100,
        'death, the revive does nothing: spawned once the hospital faded in, not while the game still holds the player there')
end

g = run({ model = '0x6B13B6B43F959856' }, 30000, { { 8000, die }, { 18000, function(w) hospital(w) w.body = 1 end } })
check(g.revives == 0 and g.body ~= 1, 'only a body: the game brings the player back, and they get it again')

g = run({}, 30000, { { 8000, die }, { 18000, hospital } })
check(g.revives == 0 and #g.spawns == 0, 'nothing set: spawnmanager does nothing')

-- Without a spawn point the game brings the player back at a hospital: on its roof or in the air, and holds them there
-- until the screen fades in. They end at its door.
local DOOR = { x = -1176.7, y = 1062.4, z = 6.5 }
local function atDoor(g) return math.abs(g.pos.x - DOOR.x) < 1 and math.abs(g.pos.y - DOOR.y) < 1 and math.abs(g.pos.z - DOOR.z) < 1 end
local function sky(w) w.dead, w.pos = false, { x = -1200.0, y = 1100.0, z = 90.0 } end
local function held()
    local events = { { 8000, die }, { 14000, function(w) w.up = false end } }
    for t = 15500, 18790, 10 do events[#events + 1] = { t, sky } end
    events[#events + 1] = { 18800, function(w) w.up = true end }
    return events
end
g = run({}, 30000, held())
check(atDoor(g), 'hospital: at the door, though the game holds the player in the air until it fades in')

local events = held()
events[#events + 1] = { 19000, function(w) w.pos.z = -20.0 end }
g = run({}, 30000, events)
check(atDoor(g), 'hospital: fell through ground that was not loaded: put back at the door')

events = held()
events[#events + 1] = { 19500, function(w) w.pos.x = DOOR.x + 10 end }
g = run({}, 30000, events)
check(math.abs(g.pos.x - DOOR.x - 10) < 1, 'hospital: a player who walks away from the door is not pulled back')

events = held()
events[#events + 1] = { 24000, function(w) w.pos.z = 40.0 end }
g = run({}, 30000, events)
check(g.pos.z == 40.0, 'hospital: once it is over the player can go up to the roof')

g = run({}, 40000, { { 8000, die }, { 18000, function(w) w.dead, w.pos = false, { x = 3000.0, y = 0.0, z = 50.0 } end } })
check(#g.moves == 0, 'back far from every known hospital: left alone')

os.exit(failures == 0 and 0 or 1)
