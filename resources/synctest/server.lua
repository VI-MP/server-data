-- synctest: /synctest takes you to Config.spot (an airport runway by default) and lines up the bots of
-- `vimp-bot --synctest` in front of you, one lane each: walk, run, sprint, standing jumps, running jumps, crouch,
-- aiming, shooting, melee, a car that drives and backs up, and one that gets in and out of its car. They keep going
-- until /synctest stop. /synctest here lines them up where you stand instead.

local BOT_PREFIX = 'sync-'
local tester = nil
-- Where the lanes are now ({ x, y, z, heading }): Config.spot until a player lines them up somewhere else. Every bot
-- gets it as soon as it is in (without it a bot has no place, and the others' games showed it at 0, 0).
local field = nil
local placed = {} -- bot id -> true once it got the lanes

local function spotField()
    local s = Config.spot
    if not s or not s.z or s.z == 0.0 then return nil end
    return { s.x + 0.0, s.y + 0.0, s.z + 0.0, (s.heading or 0.0) + 0.0 }
end

local function sendGo(bot, who)
    local f = field or spotField()
    if not f then return false end
    TriggerClientEvent('synctest:go', bot, who or 0, f[1], f[2], f[3], f[4], Config.length + 0.0, Config.gap + 0.0)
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

local function start(src, here)
    local list = bots()
    if #list == 0 then
        return say(src, 'no bots: start `vimp-bot --synctest --server <this server>` first (they join as sync-walk, sync-run...)')
    end
    tester = src
    if here then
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
    field = { x + 0.0, y + 0.0, z + 0.0, (tonumber(heading) or 0.0) + 0.0 }
    for _, b in ipairs(bots()) do sendGo(b, src) end
    say(src, ('lanes at %.1f %.1f %.1f, heading %.0f: left to right walk, run, sprint, jump, runjump, crouch, aim, shoot, melee, car, carride'):format(x, y, z, tonumber(heading) or 0.0))
end)

RegisterNetEvent('synctest:incar', function()
    say(source, 'get out of the car first, then /synctest again')
end)

RegisterCommand('synctest', function(src, args)
    local what = args[1] or ''
    if src == 0 then
        -- From the server console: /synctest [here|stop] <player id>.
        local id = tonumber(args[2] or args[1])
        if what == 'stop' then return stop(0) end
        if not id then return print('[synctest] from the console: synctest [here|stop] <player id>') end
        return start(id, what == 'here')
    end
    if what == 'stop' then return stop(src) end
    start(src, what == 'here')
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
            if not placed[b] then sendGo(b) end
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
