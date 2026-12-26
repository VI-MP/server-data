-- admin: /spectate, our side: a camera behind the player the server says, wherever they are. Our own player stays where
-- it was, held still: the world is loaded around the other one meanwhile, and the ground under ours may go.
--
-- The server says every half second where that player is: until our game has their copy, and has loaded what is around
-- it, that is where the camera looks.

local BACK, UP, ABOVE = 4.5, 1.6, 0.6 -- m: the camera behind the player and over them, and the point it looks at
local CAR_BACK, CAR_UP = 8.0, 2.6 -- the same for one in a vehicle
local LOST_MS = 5000 -- no word from the server for this long: it is over
local HOLD_MS = 1500 -- back on our own: held still this long at most while the ground there loads again
local START_MS = 1200 -- the game has to show our camera by then

local watch -- while we look at someone

local function copyOf(id)
    local player = GetPlayerFromServerId(id)
    local ped = player and player >= 0 and GetPlayerPed(player) or 0
    return ped ~= 0 and DoesEntityExist(ped) and ped or nil
end

-- `yaw` a step nearer to `to`, the short way round (radians).
local function towards(yaw, to, step)
    local d = (to - yaw + math.pi) % (2 * math.pi) - math.pi
    return yaw + d * step
end

local function aim(w, dt)
    local ped = copyOf(w.id)
    local at = w.at
    local back, up = BACK, UP
    if ped then
        at = GetEntityCoords(ped)
        if IsPedInAnyVehicle(ped, false) then back, up = CAR_BACK, CAR_UP end
        w.yaw = w.yaw and towards(w.yaw, GetEntityHeading(ped), math.min(1.0, dt * 0.004)) or GetEntityHeading(ped)
    end
    local yaw = w.yaw or 0.0
    SetFocusPosAndVel(vector3(at.x, at.y, at.z), vector3(0.0, 0.0, 0.0))
    SetCamCoord(w.cam, vector3(at.x + back * math.sin(yaw), at.y - back * math.cos(yaw), at.z + up), false)
    PointCamAtCoord(w.cam, vector3(at.x, at.y, at.z + ABOVE))
end

-- Ends it here; `told`: it is the server that said so.
local function stop(told)
    local w = watch
    watch = nil
    if not w then return end
    -- RenderScriptCams is for every camera: not when another resource's is on.
    if IsCamRendering(w.cam) or not w.rendered then RenderScriptCams(false, false, 0, true, false, 0) end
    SetCamActive(w.cam, false)
    DestroyCam(w.cam, false)
    ClearFocus()
    if not told then TriggerServerEvent('admin:spectateEnd') end
    local ped, home = PlayerPedId(), w.home
    local by = GetGameTimer() + HOLD_MS
    CreateThread(function()
        while GetGameTimer() < by and not watch do
            RequestCollisionAtCoord(home.x, home.y, home.z)
            Wait(100)
        end
        if not watch then FreezeEntityPosition(ped, false) end
    end)
end

local function start(id, at)
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return 'get out of the vehicle first' end
    -- Another resource's camera is left alone.
    if IsGameplayCamRendering() ~= true then return 'another camera is on' end
    local cam = CreateCamera(GetHashKey('DEFAULT_SCRIPTED_CAMERA'), false)
    if not cam or cam == 0 or not DoesCamExist(cam) then return 'the game made no camera' end
    local home = GetEntityCoords(ped)
    FreezeEntityPosition(ped, true)
    watch = { id = id, at = at, cam = cam, home = home, since = GetGameTimer(), heard = GetGameTimer(), last = GetGameTimer() }
    aim(watch, 0)
    SetCamFov(cam, 50.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, false, 0)
    CreateThread(function()
        local w = watch
        while watch == w do
            local now = GetGameTimer()
            if IsCamRendering(w.cam) then
                w.rendered = true
            elseif w.rendered or now - w.since > START_MS then
                return stop() -- another camera took over
            end
            if now - w.heard > LOST_MS or IsEntityDead(PlayerPedId()) then return stop() end
            aim(w, now - w.last)
            w.last = now
            Wait(0)
        end
    end)
end

-- Every half second while the server has us watch `id`: where they are. One still on its way when we ended it is not
-- a new start.
RegisterNetEvent('admin:spectateAt', function(id, x, y, z)
    if not watch or watch.id ~= id then return end
    watch.at, watch.heard = { x = x + 0.0, y = y + 0.0, z = z + 0.0 }, GetGameTimer()
end)

RegisterNetEvent('admin:spectate', function(id, x, y, z)
    local at = { x = x + 0.0, y = y + 0.0, z = z + 0.0 }
    if watch then
        -- Someone else now: the same camera goes to them.
        watch.id, watch.at, watch.yaw, watch.heard = id, at, nil, GetGameTimer()
        return
    end
    local why = start(id, at)
    if why then TriggerServerEvent('admin:spectateEnd', why) end
end)

RegisterNetEvent('admin:spectateStop', function() stop(true) end)

AddEventHandler('onClientResourceStop', function(name)
    if name == GetCurrentResourceName() then
        stop(true)
        FreezeEntityPosition(PlayerPedId(), false)
    end
end)
