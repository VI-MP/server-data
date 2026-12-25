-- synctest: /synctest takes you to Config.spot (an airport runway by default) and lines up the bots of
-- `vimp-bot --synctest` in front of you, one lane each: walk, run, sprint, standing jumps, running jumps, crouch,
-- aiming, shooting, melee, a rifle drawn from the back, fired and put back, a car that drives and backs up, one that
-- gets in and out of its car, one that turns its wheel left and right, one with its indicators and hazard lights, and an ambulance with its siren, horn and
-- lights. They keep going
-- until /synctest stop. /synctest here lines them up where you stand instead. The `swim` bot is in the water
-- (Config.water): /synctest water.
-- One bot at a time: /synctest start | stop | bring | goto | only | hide <lane> (`order`). The panel (/bots, panel.lua)
-- gives the same orders, with a camera on the bot.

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
-- What someone did to one bot, until /synctest lines them all up again.
local held = {} -- bot id -> 'stopped', or 'hidden': out of sight
local own = {} -- bot id -> { x, y, z, heading }: a lane of its own, in front of the player who asked for it
local waiting = {} -- bot id -> true: out of sight only because it `waits`, not because someone hid it
local asked = {} -- bot id -> true: someone started it, so it does not wait (`waits`)
local byHand = false -- someone has given one of those orders: Config.autoStartAfter does not undo it

-- The row, left to right: the lanes `vimp-bot --synctest` has unless it is given others.
local ROW = { 'walk', 'run', 'sprint', 'jump', 'runjump', 'crouch', 'aim', 'shoot', 'melee', 'rifle', 'car', 'carride',
    'steer', 'hazards', 'ambulance' }
local inRow = {}
for _, lane in ipairs(ROW) do inRow[lane] = true end
-- Lanes with a car: they need more room (the bot's Kind::has_car).
local CARS = {}
for lane in ([[car carride steer hazards ambulance engine doors lights vehhealth detach tyrewindow dirt burnout park
    climb cover drift driveby gunner jumpout]]):gmatch('%a+') do CARS[lane] = true end

local function laneOf(bot)
    return (GetPlayerName(bot) or ''):lower():sub(#BOT_PREFIX + 1)
end

local function spotField(s)
    s = s or Config.spot
    if not s or not s.z or s.z == 0.0 then return nil end
    return { s.x + 0.0, s.y + 0.0, s.z + 0.0, (s.heading or 0.0) + 0.0 }
end

-- Ahead and to the right of a heading in degrees.
local function axes(heading)
    local h = math.rad(heading)
    local fx, fy = -math.sin(h), math.cos(h)
    return fx, fy, fy, -fx
end

-- /synctest dent: the dents of the car you sit in go to the bot of the `car` lane, which takes a car of that model
-- with those dents (VDF1, GetVehicleDeformationData). Kept for bots that come in later, until the resource restarts.
local dent = nil -- the shape as hex

local function sendDent(bot)
    if dent then TriggerClientEvent('synctest:dent', bot, dent) end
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

-- More bots than there is room for in a row: every lane can be in at once.
local function crowd()
    local all = bots()
    if #all <= (Config.row or 20) then return false end
    for _, b in ipairs(all) do
        if inRow[laneOf(b)] then return true end
    end
    return false
end

-- In a crowd, a lane that is not in the row waits out of sight until someone starts it. (The names --suite gives start
-- with a number: those never wait.)
local function waits(lane)
    return not inRow[lane] and not lane:find('^%d') and crowd()
end

-- The place of a lane of the row before `f`: the people's lanes centred, the cars' after them on the right. With few
-- bots they work it out themselves, the same way; but they leave room for every lane that is in, and in a crowd most
-- of them wait.
local function rowPlace(lane, f)
    local here, mine, people, cars = {}, 0, 0, 0
    for _, b in ipairs(bots()) do here[laneOf(b)] = true end
    for _, l in ipairs(ROW) do
        if l == lane then mine = people + cars end
        if here[l] then
            if CARS[l] then cars = cars + 1 else people = people + 1 end
        end
    end
    local side = (mine - (people - 1) / 2) * Config.gap
    if people == 0 then
        side = (mine - (cars - 1) / 2) * (Config.gap + 3.0)
    elseif mine >= people then
        side = (people - 1) / 2 * Config.gap + (mine - people + 1) * (Config.gap + 3.0)
    end
    local _, _, rx, ry = axes(f[4])
    return { f[1] + rx * side, f[2] + ry * side, f[3], f[4] }
end

-- Out of sight, each bot is in a routing bucket of its own: it sees no one, and no one is sent its poses.
local WAITING_BUCKET = 7800

local function sendGo(bot, who)
    local swims = (GetPlayerName(bot) or ''):lower() == SWIM_BOT
    local alone = own[bot] or (swims and (water or (Config.water and spotField(Config.water)))) or nil
    local f = alone or field or spotField()
    if not f then return false end
    if not alone and inRow[laneOf(bot)] and crowd() then
        alone = rowPlace(laneOf(bot), f)
        f = alone
    end
    -- Back in sight first: the car it takes next is made in the bucket it is in.
    if GetPlayerRoutingBucket(bot) == WAITING_BUCKET + bot then SetPlayerRoutingBucket(bot, 0) end
    -- The last number: the place is this bot's alone, not one lane of the row's.
    TriggerClientEvent('synctest:go', bot, who or 0, f[1], f[2], f[3], f[4], Config.length + 0.0, Config.gap + 0.0, alone and 1 or 0)
    sendDent(bot)
    placed[bot], held[bot], waiting[bot] = true, nil, nil
    return true
end

-- A player's bucket is not their car's, so its cars go with it.
local function hide(bot)
    TriggerClientEvent('synctest:stop', bot)
    for _, v in ipairs(GetAllVehicles and GetAllVehicles() or {}) do
        if NetworkGetEntityOwner(v) == bot then SetEntityRoutingBucket(v, WAITING_BUCKET + bot) end
    end
    SetPlayerRoutingBucket(bot, WAITING_BUCKET + bot)
    placed[bot], held[bot], waiting[bot] = true, 'hidden', nil
end

local function putAside(bot)
    hide(bot)
    waiting[bot] = true
end

local function say(target, text)
    print(text) -- the server log names the resource
    if target and target > 0 then
        TriggerClientEvent('chat:addMessage', target, '[synctest] ' .. text)
    end
end

-- The ones /synctest lines up: all but those that wait.
local function lineup()
    local out = {}
    for _, b in ipairs(bots()) do
        if not waits(laneOf(b)) then out[#out + 1] = b end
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
    local fx, fy, rx, ry = axes(f[4])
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
            -- A bot someone stopped stays in its car.
            if not driven and held[NetworkGetEntityOwner(v)] ~= 'stopped' then
                SetEntityRoutingBucket(v, HIDDEN_BUCKET)
                n = n + 1
            end
        end
    end
    if n > 0 then print(('%d car(s) on the lanes hidden'):format(n)) end
    return n
end

-- Clear the lanes, then (a moment later, so the bots' new cars are not caught) every bot lines up. `all`: also those
-- someone stopped or brought somewhere else; the lanes that wait go out of sight again.
local resetting = false
local function reset(who, all)
    if all then
        held, own = {}, {}
        local up = {}
        for _, b in ipairs(lineup()) do up[b], placed[b] = true, true end
        for _, b in ipairs(bots()) do
            if not up[b] then putAside(b) end
        end
    end
    if resetting then return end
    resetting = true
    sweep()
    SetTimeout(1500, function()
        resetting = false
        for _, b in ipairs(bots()) do
            -- (One that waits may have come in since.)
            if not placed[b] and waits(laneOf(b)) then putAside(b) elseif not held[b] then sendGo(b, who) end
        end
    end)
end

local function start(src, here, swim)
    local list = lineup()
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
        say(src, ('to the test spot; %d bots line up in front of you. Home opens the camera and the buttons'):format(#list))
        TriggerClientEvent('synctest:goto', src, s.x + 0.0, s.y + 0.0, (s.z or 0.0) + 0.0, s.heading and s.heading + 0.0 or nil)
    end
end

local function halt(bot)
    if held[bot] == 'hidden' then return end
    TriggerClientEvent('synctest:stop', bot)
    held[bot] = 'stopped'
end

local function stop(src)
    for _, b in ipairs(bots()) do halt(b) end
    say(src, 'bots stopped (/synctest or /synctest here starts them again)')
end

-- One bot at a time ------------------------------------------------------------------------------------------------

-- Lanes that need each other, the left one first (the bot's Kind::partner). true: that one can also be alone.
local PAIRS = { { 'shoot', 'melee', true }, { 'duel', 'victim' }, { 'brawl', 'rival' }, { 'grab', 'held' },
    { 'driveby', 'gunner', true } }

-- `lane`'s bot and its partner's, left to right; nil if that lane has no bot in.
local function team(lane)
    local want = { lane }
    for _, p in ipairs(PAIRS) do
        if p[2] == lane or (p[1] == lane and not p[3]) then want = { p[1], p[2] } end
    end
    local ids, found = {}, nil
    for _, l in ipairs(want) do
        for _, b in ipairs(bots()) do
            if laneOf(b) == l then
                ids[#ids + 1] = b
                if l == lane then found = b end
            end
        end
    end
    return found and ids, found
end

-- How far to each side a lane's bot gets (driveby and drift go round in circles beside theirs).
local function reach(lane)
    if lane == 'driveby' or lane == 'gunner' then return 26.0 end
    if lane == 'drift' then return 18.0 end
    return (Config.gap + (CARS[lane] and 3.0 or 0.0)) / 2.0
end

-- A lane for each of `ids`, side by side in front of player `src`: straight ahead or, where another bot already is, the
-- nearest free one beside it.
local function bring(src, ids)
    local ped = GetPlayerPed(src)
    local at, heading = GetEntityCoords(ped), math.deg(GetEntityHeading(ped)) % 360.0 -- (the server has it in radians)
    local fx, fy, rx, ry = axes(heading)
    local ours, taken = {}, {}
    for _, b in ipairs(ids) do ours[b] = true end
    for _, b in ipairs(bots()) do
        if placed[b] and held[b] ~= 'hidden' and not ours[b] then
            local c = GetEntityCoords(GetPlayerPed(b))
            local dx, dy = c.x - at.x, c.y - at.y
            local along = dx * fx + dy * fy
            if along > 0.0 and along < 12.0 + Config.length then
                taken[#taken + 1] = { side = dx * rx + dy * ry, reach = reach(laneOf(b)) }
            end
        end
    end
    local function free(base)
        for i, b in ipairs(ids) do
            local side = base + (i - 1) * Config.gap
            for _, t in ipairs(taken) do
                if math.abs(side - t.side) < reach(laneOf(b)) + t.reach - 0.05 then return false end
            end
        end
        return true
    end
    local base = 0.0
    for n = 0, 60 do
        if free(n * 1.5) then base = n * 1.5 break end
        if free(n * -1.5) then base = n * -1.5 break end
    end
    for i, b in ipairs(ids) do
        local side = base + (i - 1) * Config.gap
        own[b] = { at.x + rx * side, at.y + ry * side, at.z, heading }
    end
end

-- Where a lane is seen from: before its near end (8 m in front of its place), out of its bot's way.
local function before(bot)
    local f = own[bot] or field or spotField()
    local fx, fy, rx, ry = axes(f[4])
    local c = GetEntityCoords(GetPlayerPed(bot))
    local side = (c.x - f[1]) * rx + (c.y - f[2]) * ry
    local on = CARS[laneOf(bot)] and 2.0 or 5.0
    return f[1] + fx * on + rx * side, f[2] + fy * on + ry * side, f[3], f[4]
end

local ORDERS = {
    start = '%s starts over', stop = '%s stops', bring = '%s comes in front of you', ['goto'] = 'to %s',
    only = 'only %s is left in sight', hide = '%s goes out of sight',
}

-- What player `src` (0: the console) asks of the bot of `lane`; its partner does the same:
--   start  starts it over, in its place; a lane that waits comes in front of the player
--   stop   stands (or sits) where it is
--   bring  comes in front of the player and starts over
--   goto   takes the player to where its lane is seen from
--   only   the other bots go out of sight; it starts if it was not going
--   hide   goes out of sight
-- `lane` 'all': start is /synctest here, stop is /synctest stop, and hide puts every bot out of sight.
-- true, or false and why not: 'nobot' (that lane has no bot in), 'player' (only a player can ask for it), 'incar'
-- (the player has to get out of the car first), 'hidden' (it is out of sight: start it first), 'order' (no such order).
local function order(src, what, lane)
    src, lane = tonumber(src) or 0, tostring(lane or ''):lower()
    byHand = true
    if lane == 'all' then
        if #bots() == 0 then return false, 'nobot' end
        if what == 'stop' then stop(src) return true end
        if what == 'hide' then
            for _, b in ipairs(bots()) do hide(b) end
            return true
        end
        if what ~= 'start' then return false, 'order' end
        if src == 0 then return false, 'player' end
        if IsPedInAnyVehicle(GetPlayerPed(src)) then return false, 'incar' end
        start(src, true)
        return true
    end
    local ids, bot = team(lane)
    if not ids then return false, 'nobot' end
    if not ORDERS[what] then return false, 'order' end
    local starts = what == 'start' or (what == 'only' and held[bot] ~= nil)
    -- A lane that waits has no place of its own until it comes in front of someone (from the console, it does not).
    local comes = what == 'bring' or (starts and waits(lane) and lane ~= 'swim' and not own[bot] and src ~= 0)
    if comes or what == 'goto' then
        if src == 0 then return false, 'player' end
        if IsPedInAnyVehicle(GetPlayerPed(src)) then return false, 'incar' end
    end
    if what == 'goto' then
        if held[bot] == 'hidden' or not placed[bot] then return false, 'hidden' end
        if lane == 'swim' and not own[bot] then start(src, false, true) return true end
        local x, y, z, heading = before(bot)
        TriggerClientEvent('synctest:beside', src, x, y, z, heading)
    elseif what == 'only' then
        local ours = {}
        for _, b in ipairs(ids) do ours[b] = true end
        for _, b in ipairs(bots()) do
            if not ours[b] and held[b] ~= 'hidden' then hide(b) end
        end
    end
    if comes then bring(src, ids) end
    for _, b in ipairs(ids) do
        if what == 'stop' then halt(b) elseif what == 'hide' then hide(b) elseif starts or comes then sendGo(b, src) end
    end
    return true
end

-- The bots that are in: { id, lane, state = 'running', 'stopped' or 'hidden' }.
local function list()
    local out = {}
    for _, b in ipairs(bots()) do
        out[#out + 1] = { id = b, lane = laneOf(b), state = held[b] or (placed[b] and 'running' or 'hidden') }
    end
    return out
end

exports('order', order)
exports('list', list)

local WHY_NOT = {
    nobot = 'no bot of the %s lane: start it with vimp-bot --synctest --lanes (vimp-bot --list-lanes has the names)',
    player = 'from the console, say who for: synctest <order> <lane> <player id>',
    incar = 'get out of the car first', hidden = '%s is out of sight: /synctest start %s first',
}

-- /synctest list: every lane that is in, by what it is doing; in the console, also the players and their ids.
local function tell(src)
    for _, p in ipairs(src == 0 and GetPlayers() or {}) do
        if not isBot(p) then print(('player %s: %s'):format(p, GetPlayerName(p))) end
    end
    for _, s in ipairs({ { 'running', 'going' }, { 'stopped', 'stopped' }, { 'hidden', 'out of sight' } }) do
        local lanes = {}
        for _, b in ipairs(list()) do
            if b.state == s[1] then lanes[#lanes + 1] = b.lane end
        end
        say(src, ('%d %s: %s'):format(#lanes, s[2], table.concat(lanes, ' ')))
    end
end

-- /synctest watch <lane>: the panel, with the camera on that lane's bot; 'off' closes it. From the console it opens in
-- the game of the player it names, so a script or an assistant can go through the lanes without touching a key.
local function show(src, lane)
    if src == 0 then return false, 'player' end
    if lane ~= 'off' and not team(lane) then return false, 'nobot' end
    TriggerClientEvent('synctest:panel:watch', src, lane ~= 'off' and lane or nil)
    return true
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
    reset(src, true)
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
    if what == 'list' then return tell(src) end
    local lane = (args[2] or ''):lower()
    if what == 'watch' then
        local ok, why = show(src > 0 and src or tonumber(args[3]) or 0, lane)
        return say(src, (ok and (lane == 'off' and 'camera off' or 'camera on %s') or WHY_NOT[why]):format(lane))
    end
    -- One bot: /synctest <order> <lane>; from the console, synctest <order> <lane> [player id].
    if ORDERS[what] and args[2] and not tonumber(args[2]) then
        local ok, why = order(src > 0 and src or tonumber(args[3]) or 0, what, lane)
        if ok and lane == 'all' and what ~= 'hide' then return end -- (start and stop said it themselves)
        return say(src, (ok and ORDERS[what] or WHY_NOT[why]):format(lane, lane))
    end
    if src == 0 then
        -- From the server console: /synctest [here|water|stop] <player id>.
        local id = tonumber(args[2] or args[1])
        if what == 'stop' then return stop(0) end
        if what == 'clear' then sweep() return reset(nil, true) end
        if not id then return print('[synctest] from the console: synctest list | clear | stop | [here|water] <player id> | <order> <lane> [player id] | watch <lane> <player id>') end
        return start(id, what == 'here', what == 'water')
    end
    if what == 'stop' then return stop(src) end
    if what == 'clear' then
        local n = sweep()
        say(src, ('%d car(s) on the lanes hidden; the bots take new ones'):format(n))
        return reset(nil, true)
    end
    start(src, what == 'here', what == 'water')
end, false)

AddEventHandler('playerDropped', function()
    if source == tester then tester = nil end
    placed[source], held[source], own[source], waiting[source] = nil, nil, nil, nil
end)

-- Bots that came in since: to the lanes (the spot, or where the last /synctest put them). They come in one after
-- another, so it may take a while to see that they are too many for a row; and when most have left, the rest need not
-- wait any more.
CreateThread(function()
    local was = false
    while true do
        Wait(2000)
        local now = crowd()
        local new = now and not was -- the row closes up
        for _, b in ipairs(bots()) do
            if waiting[b] and not now then
                placed[b], held[b] = nil, nil
            elseif now and not was and not held[b] and not own[b] and waits(laneOf(b)) then
                placed[b] = nil
            end
            if not placed[b] then
                if waits(laneOf(b)) then putAside(b) else new = true end
            end
        end
        was = now
        if new then reset() end
    end
end)

-- Config.autoStartAfter: by itself for the first player who is not a bot, once per server start.
CreateThread(function()
    local wait = Config.autoStartAfter
    if not wait then return end
    local since = nil
    while true do
        Wait(1000)
        if byHand then return end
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

-- The panel (panel.lua) --------------------------------------------------------------------------------------------

local watching = {} -- player -> the bot their camera is on

-- The server sends the player what is around the bot as if they stood there. Without this, someone farther away gets
-- fewer poses of it, and it would look worse than it is.
local function watch(src, bot)
    if watching[src] == bot then return end
    watching[src] = bot
    if type(VimpSpectate) == 'function' then VimpSpectate(src, bot or 0) end -- (servers since 0.3.8)
end

RegisterNetEvent('synctest:panel:list', function(camera)
    local src, on = source, nil
    local now = list()
    for _, b in ipairs(now) do
        if b.id == camera and b.state ~= 'hidden' then on = b.id end
    end
    watch(src, on)
    TriggerClientEvent('synctest:panel:list', src, now)
end)

RegisterNetEvent('synctest:panel:closed', function() watch(source, nil) end)

RegisterNetEvent('synctest:panel:order', function(what, lane)
    local src = source
    local ok, why = order(src, what, lane)
    TriggerClientEvent('synctest:panel:answer', src, what, lane, ok, why)
    TriggerClientEvent('synctest:panel:list', src, list())
end)

AddEventHandler('playerDropped', function() watching[source] = nil end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(watching) do watch(src, nil) end
end)
