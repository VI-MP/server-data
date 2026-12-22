-- synctest: /synctest takes you to Config.spot (an airport runway by default) and lines up the bots of
-- `vimp-bot --synctest` in front of you, one lane each: walk, run, sprint, standing jumps, running jumps, crouch,
-- aiming, shooting, melee, a rifle drawn from the back, fired and put back, a car that drives and backs up, one that
-- gets in and out of its car, one that turns its wheel left and right, one with its indicators and hazard lights, and an ambulance with its siren, horn and
-- lights. They keep going
-- until /synctest stop. /synctest here lines them up where you stand instead. The `swim` bot is in the water
-- (Config.water): /synctest water.

local BOT_PREFIX = 'sync-'
local tester = nil
local toWater = false -- the tester's /synctest was /synctest water
-- Where the lanes are now ({ x, y, z, heading }): Config.spot until a player lines them up somewhere else. Every bot
-- gets it as soon as it is in (without it a bot has no place, and the others' games showed it at 0, 0).
local field = nil
-- The same for `swim`, in the water: Config.water until a player goes there (/synctest water).
local water = nil
local SWIM_BOT = BOT_PREFIX .. 'swim'
local placed = {} -- bot id -> true once it got the lanes

local function spotField(s)
    s = s or Config.spot
    if not s or not s.z or s.z == 0.0 then return nil end
    return { s.x + 0.0, s.y + 0.0, s.z + 0.0, (s.heading or 0.0) + 0.0 }
end

-- /synctest dent: the dents of the car you sit in go to the bot of the `car` lane, which takes a car of that model
-- with those dents (VDF1, GetVehicleDeformationData). Kept for bots that come in later, until the resource restarts.
local dent = nil -- the shape as hex

local function sendDent(bot)
    if dent then TriggerClientEvent('synctest:dent', bot, dent) end
end

local function sendGo(bot, who)
    local swims = (GetPlayerName(bot) or ''):lower() == SWIM_BOT
    local own = swims and (water or (Config.water and spotField(Config.water))) or nil
    local f = own or field or spotField()
    if not f then return false end
    -- The last number: the place is this bot's alone, not one lane of the row's.
    TriggerClientEvent('synctest:go', bot, who or 0, f[1], f[2], f[3], f[4], Config.length + 0.0, Config.gap + 0.0, own and 1 or 0)
    sendDent(bot)
    placed[bot] = true
    return true
end

local function say(target, text)
    print(text) -- the server log names the resource
    if target and target > 0 then
        TriggerClientEvent('chat:addMessage', target, '[synctest] ' .. text)
    end
end

local function isBot(p)
    local n = GetPlayerName(p)
    return n ~= nil and n:lower():sub(1, #BOT_PREFIX) == BOT_PREFIX
end

local function bots()
    local out = {}
    for _, p in ipairs(GetPlayers()) do
        if isBot(p) then out[#out + 1] = tonumber(p) end
    end
    return out
end

-- Cars on the lanes are hidden from everyone before the bots line up: the ones the bots of an earlier run left
-- behind (the server keeps a car its owner left for a while: vimp_vehicle_keep), the bots' own (they take new ones),
-- and anybody else's parked there. The server cannot delete a car, so it moves it to a routing bucket no player is
-- in (SetEntityRoutingBucket): the games are told it is gone, and the server drops it once no one has used it for
-- vimp_vehicle_keep minutes. A car within 4 m of a player (one being driven) is left alone.
local HIDDEN_BUCKET = 7713
-- The bots' car lanes (car, carride, steer, hazards, ambulance), on the right of the people's.
local CAR_LANES = 5

local function lanesCentre(f)
    local h = math.rad(f[4])
    local fx, fy = -math.sin(h), math.cos(h)
    local rx, ry = fy, -fx
    -- 8 m ahead the lanes start, `length` long; the people's lanes are centred, the cars' (CAR_LANES of them, each
    -- 3 m farther apart) to the right.
    local ahead = 8.0 + Config.length / 2.0
    local side = CAR_LANES * (Config.gap + 3.0) / 2.0
    return f[1] + fx * ahead + rx * side, f[2] + fy * ahead + ry * side
end

local function sweep()
    local f = field or spotField()
    if not f or not GetAllVehicles then return 0 end
    local cx, cy = lanesCentre(f)
    local r = Config.clearRadius or 40.0
    local people = {}
    for _, p in ipairs(GetPlayers()) do
        if not isBot(p) then
            local c = GetEntityCoords(GetPlayerPed(p))
            people[#people + 1] = c
        end
    end
    local n = 0
    for _, v in ipairs(GetAllVehicles()) do
        local c = GetEntityCoords(v)
        if (c.x ~= 0.0 or c.y ~= 0.0) and (c.x - cx) ^ 2 + (c.y - cy) ^ 2 <= r * r then
            local driven = false
            for _, p in ipairs(people) do
                if (c.x - p.x) ^ 2 + (c.y - p.y) ^ 2 < 16.0 then driven = true break end
            end
            if not driven then
                SetEntityRoutingBucket(v, HIDDEN_BUCKET)
                n = n + 1
            end
        end
    end
    if n > 0 then print(('%d car(s) on the lanes hidden'):format(n)) end
    return n
end

-- Clear the lanes, then (a moment later, so the bots' new cars are not caught) every bot lines up.
local resetting = false
local function reset(who)
    if resetting then return end
    resetting = true
    sweep()
    SetTimeout(1500, function()
        resetting = false
        for _, b in ipairs(bots()) do sendGo(b, who) end
    end)
end

local function start(src, here, swim)
    local list = bots()
    if #list == 0 then
        return say(src, 'no bots: start `vimp-bot --synctest --server <this server>` first (they join as sync-walk, sync-run...)')
    end
    if swim and not Config.water then return say(src, 'no water: set Config.water in synctest/config.lua') end
    tester = src
    toWater = swim or false
    if swim then
        local s = Config.water
        say(src, 'to the water; the swim bot swims in front of you')
        TriggerClientEvent('synctest:goto', src, s.x + 0.0, s.y + 0.0, (s.z or 0.0) + 0.0, s.heading and s.heading + 0.0 or nil)
    elseif here then
        say(src, ('%d bots line up in front of you'):format(#list))
        TriggerClientEvent('synctest:where', src)
    else
        local s = Config.spot
        say(src, ('to the test spot; %d bots line up in front of you'):format(#list))
        TriggerClientEvent('synctest:goto', src, s.x + 0.0, s.y + 0.0, (s.z or 0.0) + 0.0, s.heading and s.heading + 0.0 or nil)
    end
end

local function stop(src)
    for _, b in ipairs(bots()) do TriggerClientEvent('synctest:stop', b) end
    say(src, 'bots stopped (/synctest or /synctest here starts them again)')
end

RegisterNetEvent('synctest:here', function(x, y, z, heading)
    local src = source
    if src ~= tester then return end
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then return end
    local at = { x + 0.0, y + 0.0, z + 0.0, (tonumber(heading) or 0.0) + 0.0 }
    if toWater then
        water = at
        for _, b in ipairs(bots()) do
            if (GetPlayerName(b) or ''):lower() == SWIM_BOT then sendGo(b, src) end
        end
        return say(src, ('swim at %.1f %.1f %.1f'):format(x, y, z))
    end
    field = at
    reset(src)
    say(src, ('lanes at %.1f %.1f %.1f, heading %.0f: left to right walk, run, sprint, jump, runjump, crouch, aim, shoot, melee, rifle, car, carride, steer, hazards, ambulance'):format(x, y, z, tonumber(heading) or 0.0))
end)

RegisterNetEvent('synctest:incar', function()
    say(source, 'get out of the car first, then /synctest again')
end)

RegisterNetEvent('synctest:dent', function(hex, why)
    local src = tonumber(source) or 0
    if type(hex) ~= 'string' then
        return say(src, 'no dents to copy: ' .. tostring(why or 'sit in a car first'))
    end
    -- VDF1 is at most 24 + 256 * 2 + 2048 * 12 bytes; as hex, twice that.
    if #hex < 48 or #hex > 2 * (24 + 512 + 24576) or #hex % 2 ~= 0 or hex:find('[^0-9A-Fa-f]') or hex:sub(1, 8) ~= '56444631' then
        return say(src, 'that is not a VDF1 shape')
    end
    dent = hex
    for _, b in ipairs(bots()) do sendDent(b) end
    say(src, ('dents copied (%d bytes): the car lane takes a car of that model with them'):format(#hex // 2))
end)

RegisterCommand('synctest', function(src, args)
    local what = args[1] or ''
    if what == 'dent' and src > 0 then
        return TriggerClientEvent('synctest:dentask', src)
    end
    if src == 0 then
        -- From the server console: /synctest [here|water|stop] <player id>.
        local id = tonumber(args[2] or args[1])
        if what == 'stop' then return stop(0) end
        if what == 'clear' then sweep() return reset() end
        if not id then return print('[synctest] from the console: synctest clear | stop | [here|water] <player id>') end
        return start(id, what == 'here', what == 'water')
    end
    if what == 'stop' then return stop(src) end
    if what == 'clear' then
        local n = sweep()
        say(src, ('%d car(s) on the lanes hidden; the bots take new ones'):format(n))
        return reset()
    end
    start(src, what == 'here', what == 'water')
end, false)

AddEventHandler('playerDropped', function()
    if source == tester then tester = nil end
    placed[source] = nil
end)

-- Bots that came in since: to the lanes (the spot, or where the last /synctest put them).
CreateThread(function()
    while true do
        Wait(2000)
        for _, b in ipairs(bots()) do
            if not placed[b] then reset() break end
        end
    end
end)

-- Config.autoStartAfter: by itself for the first player who is not a bot, once per server start.
CreateThread(function()
    local wait = Config.autoStartAfter
    if not wait then return end
    local since = nil
    while true do
        Wait(1000)
        local human
        for _, p in ipairs(GetPlayers()) do
            if not isBot(p) then human = tonumber(p) break end
        end
        if human and #bots() > 0 then
            since = since or GetGameTimer()
            if GetGameTimer() - since >= wait * 1000 then
                print('[synctest] starting by itself for player ' .. human)
                start(human, false)
                return
            end
        else
            since = nil
        end
    end
end)
