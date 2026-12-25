-- /bots, or the Home key: a camera on one of the bots, and a panel (html/panel.js) that starts it, stops it, brings it
-- here or takes you to it, and where you say how it looks. The orders go to server.lua.
local E = 'synctest:panel:'
local KEY = 'HOME'
local FAR = 150.0 -- m from the player: beyond it the ground around a bot is not loaded, so go to it instead
local LIST_MS, SEEN_MS = 1000, 250
-- How far the camera starts from a bot on foot, from one with a partner, and from a car.
local RADIUS = { foot = 3.4, pair = 4.5, car = 8.0 }
local ABOVE = 0.1 -- m: a ped's origin is the middle of its body, 1 m over the ground
local MOVED = 40.0 -- m: longer than a lane, so the bot went to another one and a still camera goes after it

local view = nil -- while the panel is open

local function apart(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

-- A bot's copy in this game; nil when it is out of sight or too far for the server to send it.
local function copyOf(bot)
    local player = bot and GetPlayerFromServerId(bot) or -1
    local ped = player >= 0 and GetPlayerPed(player) or 0
    return ped ~= 0 and DoesEntityExist(ped) and ped or nil
end

-- The camera -------------------------------------------------------------------------------------------------------

-- It goes round what it looks at: `yaw` and `pitch` in radians, `radius` in metres.
local function clamp(v, low, high)
    v = tonumber(v) or 0.0
    return v ~= v and 0.0 or math.max(low, math.min(high, v))
end

-- The mouse: dx and dy in pixels dragged, dz of the wheel.
local function turn(o, dx, dy, dz)
    o.yaw = (o.yaw - clamp(dx, -150, 150) * 0.006) % (2 * math.pi)
    o.pitch = clamp(o.pitch + clamp(dy, -150, 150) * 0.004, math.rad(-8), math.rad(65))
    o.radius = clamp(o.radius * math.exp(clamp(dz, -180, 180) * 0.0015), 1.45, 25.0)
end

-- `at` is the bot's: the middle of its body. A still camera (v.still: where the bot was) only turns towards it.
local function aim(v, at)
    if v.still and apart(v.still, at) > MOVED then v.still = at end
    local from = v.still or at
    local o = v.orbit
    local flat = math.cos(o.pitch) * o.radius
    SetCamCoord(v.cam, vector3(from.x + math.cos(o.yaw) * flat, from.y + math.sin(o.yaw) * flat,
        from.z + ABOVE + math.sin(o.pitch) * o.radius), false)
    PointCamAtCoord(v.cam, vector3(at.x, at.y, at.z + ABOVE))
end

local function startCamera(v, at)
    -- Another resource's camera is left alone.
    if IsGameplayCamRendering() ~= true then return end
    local cam = CreateCamera(GetHashKey('DEFAULT_SCRIPTED_CAMERA'), false)
    if not cam or cam == 0 or not DoesCamExist(cam) then return end
    v.cam, v.since, v.rendered = cam, GetGameTimer(), false
    aim(v, at)
    SetCamFov(cam, 48.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, false, 0)
end

local function stopCamera(v)
    local cam = v.cam
    v.cam = nil
    if not cam then return end
    -- (RenderScriptCams is for every camera: not when another resource's is on.)
    if IsCamRendering(cam) or not v.rendered then RenderScriptCams(false, false, 0, true, false, 0) end
    SetCamActive(cam, false)
    DestroyCam(cam, false)
end

-- The panel --------------------------------------------------------------------------------------------------------

local function close()
    local v = view
    view = nil
    if not v then return end
    stopCamera(v)
    SetNuiFocus(false, false)
    SendNUIMessage({ type = 'bots:close' })
    TriggerServerEvent(E .. 'closed')
end

local function busy()
    return IsPauseMenuActive() or (VimpIsLoadingScreenShown ~= nil and VimpIsLoadingScreenShown())
end

-- Each frame while the panel is open; false closes it.
local function frame(v, now)
    if busy() then return false end
    if v.cam then
        if IsCamRendering(v.cam) then
            v.rendered = true
        elseif v.rendered or now - v.since > 1200 then
            return false -- another camera took over
        end
    end
    local ped = copyOf(v.bot)
    local at = ped and GetEntityCoords(ped)
    local away = at and apart(at, GetEntityCoords(PlayerPedId()))
    local seen = at and away <= FAR
    if seen then
        v.lost = nil
        if v.cam then aim(v, at) else startCamera(v, at) end
    elseif v.cam then
        -- A moment without it (it is changing place) does not send the view back to the player.
        v.lost = v.lost or now
        if now - v.lost > 1000 then stopCamera(v) end
    end
    if now - v.listed >= LIST_MS then
        v.listed = now
        TriggerServerEvent(E .. 'list', v.bot)
    end
    if now - v.told >= SEEN_MS then
        -- The speed is that of the copy on screen, not the one the bot says it goes at.
        local speed = at and v.was and apart(at, v.was) * 1000.0 / (now - v.told) or 0.0
        v.told, v.was = now, at
        SendNUIMessage({ type = 'bots:seen', bot = v.bot, state = not at and 'none' or not seen and 'far' or not v.cam and 'camera' or 'seen',
            away = away or 0.0, speed = speed, zoom = v.orbit.radius, still = v.still ~= nil })
    end
    return true
end

-- lane: the one the camera goes to; the last one it was on if there is none.
local function open(lane)
    if view then return SendNUIMessage({ type = 'bots:pick', lane = lane }) end
    if busy() or IsNuiFocused() then return print('[synctest] the panel cannot open over a menu or another page') end
    local v = { orbit = { yaw = math.rad(35), pitch = math.rad(10), radius = RADIUS.foot }, listed = -LIST_MS, told = 0 }
    view = v
    SetNuiFocusKeepInput(false)
    SetNuiFocus(true, true)
    SendNUIMessage({ type = 'bots:open', lane = lane, lang = GetPlayerLanguage and GetPlayerLanguage() or nil })
    CreateThread(function()
        while view == v do
            if not frame(v, GetGameTimer()) then return close() end
            Wait(0)
        end
    end)
end

RegisterCommand('bots', function()
    if view then close() else open() end
end, false)
RegisterKeyMapping('bots', 'Sync test: camera and buttons for the bots', 'keyboard', KEY)

-- /synctest watch <lane>, or off.
RegisterNetEvent(E .. 'watch', function(lane)
    if lane then open(lane) else close() end
end)

RegisterNetEvent(E .. 'list', function(bots)
    if view then SendNUIMessage({ type = 'bots:list', bots = bots }) end
end)

RegisterNetEvent(E .. 'answer', function(what, lane, ok, why)
    if view then SendNUIMessage({ type = 'bots:answer', what = what, lane = lane, ok = ok, why = why }) end
end)

-- From the page ----------------------------------------------------------------------------------------------------

local function on(name, fn)
    RegisterNUICallback(name, function(data, cb)
        if view then fn(view, data) end
        cb({})
    end)
end

on('botsClose', close)

on('botsOrder', function(_, d) TriggerServerEvent(E .. 'order', d.what, d.lane) end)

-- The bot the camera is on: its server id, and what it is ('foot', 'pair' or 'car'), for the distance.
on('botsPick', function(v, d)
    v.bot, v.was = tonumber(d.bot), nil
    if RADIUS[d.kind] and d.kind ~= v.kind then v.kind, v.orbit.radius = d.kind, RADIUS[d.kind] end
    if v.still then
        local ped = copyOf(v.bot)
        v.still = ped and GetEntityCoords(ped) or v.still
    end
    v.listed = -LIST_MS -- the server hears of it now, not at the next second
end)

on('botsTurn', function(v, d) turn(v.orbit, d.dx, d.dy, d.dz) end)

-- Still where it is, turning towards the bot (a jump in its way shows best), or going along with it.
on('botsStill', function(v, d)
    local ped = copyOf(v.bot)
    v.still = d.still and ped and GetEntityCoords(ped) or nil
end)

-- What the player said of a lane goes to the game's log too, so it outlives the panel.
on('botsMark', function(_, d) print(('[synctest] %s %s %s'):format(tostring(d.mark), tostring(d.lane), tostring(d.ids))) end)

local SIDES = { front = math.pi / 2, back = -math.pi / 2, side = 0.0, top = -math.pi / 2 }
on('botsSide', function(v, d)
    local ped = copyOf(v.bot)
    if not ped or not SIDES[d.side] then return end
    v.orbit.yaw = GetEntityHeading(ped) + SIDES[d.side] -- (radians)
    v.orbit.pitch = math.rad(d.side == 'top' and 65 or 8)
end)

AddEventHandler('onClientResourceStop', function(name)
    if name == GetCurrentResourceName() then close() end
end)
