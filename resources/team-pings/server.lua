local SHOW = 'vimp:team-pings:show'
local HIDE = 'vimp:team-pings:hide'

local function clamp(value, low, high, fallback)
    local n = math.tointeger(value)
    return n and math.min(high, math.max(low, n)) or fallback
end

local duration = clamp(Config.DurationMs, 2000, 15000, 7000)
local playerCooldown = clamp(Config.PlayerCooldownMs, 1000, 30000, 4000)
local teamCooldown = clamp(Config.TeamCooldownMs, 500, 5000, 1000)
local teams, knownTeams = {}, {}
for _, ace in ipairs(Config.TeamAces or {}) do
    if type(ace) == 'string' and ace:match('^teampings%.team%.[%w_%-]+$') and not knownTeams[ace] then
        knownTeams[ace] = true
        teams[#teams + 1] = ace
        if #teams == 8 then break end
    end
end

local active, nextPlayer = {}, {}
local nextId = 0

local function identity(id)
    local n = math.tointeger(id)
    if not n or n < 1 or n > 65535 or not GetPlayerName(n) then return nil end
    return n
end

local function scope(id)
    if not identity(id) then return nil end
    local team
    for _, ace in ipairs(teams) do
        if IsPlayerAceAllowed(id, ace) then
            if team then return nil end -- ambiguous membership must never fan out to either group
            team = ace
        end
    end
    if not team then return nil end
    local bucket = math.tointeger(GetPlayerRoutingBucket(id))
    if not bucket or bucket < 0 then return nil end
    return team .. ':' .. bucket
end

local function finite(n)
    return type(n) == 'number' and n == n and math.abs(n) <= 1000000
end

local function clear(key, ping)
    active[key] = nil
    for id in pairs(ping.recipients) do
        if identity(id) then TriggerClientEvent(HIDE, id, ping.id) end
    end
end

local function send(id)
    local now = GetGameTimer()
    if now < (nextPlayer[id] or 0) then return end
    nextPlayer[id] = now + playerCooldown

    -- A chat/console command carries no trusted coordinates or scope arguments.
    local key = scope(id)
    if not key then return end
    local previous = active[key]
    if previous and now < previous.started + teamCooldown then return end
    local ped = GetPlayerPed(id)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local point = GetEntityCoords(ped)
    if not point or not (finite(point.x) and finite(point.y) and finite(point.z)) then return end
    if point.x == 0 and point.y == 0 and point.z == 0 then return end -- server's unresolved-pose sentinel

    local recipients = {}
    for _, target in ipairs(GetPlayers()) do
        local n = identity(target)
        if n and scope(n) == key then recipients[n] = true end
    end
    if not recipients[id] then return end
    if previous then clear(key, previous) end

    nextId = nextId + 1
    active[key] = { id = nextId, by = id, started = now, expires = now + duration, recipients = recipients }
    for target in pairs(recipients) do
        TriggerClientEvent(SHOW, target, nextId, point.x, point.y, point.z, duration)
    end
end

RegisterCommand('teamping', function(src)
    local id = identity(src)
    if id then send(id) end
end, false)

AddEventHandler('playerDropped', function()
    local id = math.tointeger(source)
    if not id then return end
    nextPlayer[id] = nil
    for key, ping in pairs(active) do
        ping.recipients[id] = nil
        if ping.by == id then clear(key, ping) end
    end
end)

CreateThread(function()
    while true do
        Wait(250)
        local now = GetGameTimer()
        for key, ping in pairs(active) do
            if now >= ping.expires or scope(ping.by) ~= key then
                clear(key, ping)
            else
                -- A new or admitted player doesn't inherit old locations. Remove existing
                -- recipients promptly if their team/bucket changes or they disconnect.
                for id in pairs(ping.recipients) do
                    if scope(id) ~= key then
                        ping.recipients[id] = nil
                        if identity(id) then TriggerClientEvent(HIDE, id, ping.id) end
                    end
                end
            end
        end
    end
end)
