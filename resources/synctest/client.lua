-- synctest, the player's side: /synctest puts us at the test spot (Config.spot, its ground found here) and tells the
-- server where we stand and which way we look, so the bots line up their lanes in front of us.

-- This build's GET_ENTITY_HEADING may answer in radians (client/vimp.cpp); the bots get degrees.
local function headingDeg(e)
    local h = GetEntityHeading(e) or 0.0
    if math.abs(h) <= 6.2832 + 0.01 then h = math.deg(h) end
    return h % 360.0
end

local function report()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    TriggerServerEvent('synctest:here', c.x, c.y, c.z, headingDeg(ped))
end

local moving = false

-- The ground under x, y, probed from `from` down (nil if the game has not loaded it).
local function groundAt(x, y, from)
    local found, gz = GetGroundZFor_3dCoord(x, y, from)
    if found and gz and gz > -50.0 then return gz end
    return nil
end

-- Standing still on the ground again (not falling, not in the air, hardly moving) for half a second, up to `ms`.
local function settle(ped, ms)
    local deadline = GetGameTimer() + ms
    local still = 0
    while GetGameTimer() < deadline and still < 5 do
        Wait(100)
        if IsPedFalling(ped) or IsEntityInAir(ped) or IsPedRagdoll(ped) or (GetEntitySpeed(ped) or 0.0) > 0.5 then
            still = 0
        else
            still = still + 1
        end
    end
end

-- To x, y on the ground. The game finds the ground only where it has loaded it, which it does around the player:
-- first from high up (as the trainer does), then from lower and lower heights over the spot, and if it still says
-- nothing, the player is let down from Config.fallbackZ. Either way the lanes go where the player ends up standing.
local function toGround(ped, x, y, z, heading)
    local function at(h)
        SetEntityCoords(ped, x, y, h)
        -- (Degrees here; the game sets a heading in radians, as it gives it.)
        if heading then SetEntityHeading(ped, math.rad(heading)) end
    end
    if z and z ~= 0.0 then
        RequestCollisionAtCoord(x, y, z)
        at(z)
        return 'given'
    end
    FreezeEntityPosition(ped, true)
    local deadline = GetGameTimer() + 4000
    while GetGameTimer() < deadline do
        at(800.0)
        RequestCollisionAtCoord(x, y, 800.0)
        Wait(100)
        local gz = groundAt(x, y, 1000.0)
        if gz then at(gz + 1.0) FreezeEntityPosition(ped, false) return 'found from 800 m' end
    end
    for _, h in ipairs({ 150.0, 100.0, 60.0, 35.0, 20.0, 10.0 }) do
        at(h)
        local stepEnd = GetGameTimer() + 700
        while GetGameTimer() < stepEnd do
            RequestCollisionAtCoord(x, y, h)
            Wait(100)
            local gz = groundAt(x, y, h + 50.0)
            if gz then at(gz + 1.0) FreezeEntityPosition(ped, false) return ('found from %.0f m'):format(h) end
        end
    end
    at((Config.fallbackZ or 6.0) + 0.0)
    FreezeEntityPosition(ped, false)
    return 'not found: let down from ' .. tostring(Config.fallbackZ or 6.0)
end

RegisterNetEvent('synctest:goto', function(x, y, z, heading)
    if moving then return end
    moving = true
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false, false, false) then
        -- (GTA VI's IS_PED_IN_ANY_VEHICLE takes four arguments, as the prelude's GetVehiclePedIsIn calls it.)
        print('[synctest] get out of the car first, then /synctest again')
        TriggerServerEvent('synctest:incar')
        moving = false
        return
    end
    local how = toGround(ped, x, y, z, heading)
    settle(ped, 8000)
    local c = GetEntityCoords(ped)
    print(('[synctest] ground %s; standing at %.1f %.1f %.1f'):format(how, c.x, c.y, c.z))
    moving = false
    report()
end)

RegisterNetEvent('synctest:where', report)

-- /synctest goto <lane>: to where that lane is seen from; the lanes stay where they are.
RegisterNetEvent('synctest:beside', function(x, y, z, heading)
    if moving then return end
    toGround(PlayerPedId(), x, y, z, heading)
end)

-- /synctest dent: the dents of the car we sit in, for the bot of the `car` lane (as hex: a script event carries text).
RegisterNetEvent('synctest:dentask', function()
    local ped = PlayerPedId()
    local car = GetVehiclePedIsIn(ped, false)
    if not car or car == 0 then return TriggerServerEvent('synctest:dent', nil, 'sit in a car first') end
    if not GetVehicleDeformationData then
        return TriggerServerEvent('synctest:dent', nil, 'this VI:MP cannot read dents (GetVehicleDeformationData)')
    end
    local shape, why = GetVehicleDeformationData(car)
    if not shape then return TriggerServerEvent('synctest:dent', nil, why or 'could not read the dents') end
    TriggerServerEvent('synctest:dent', (shape:gsub('.', function(c) return ('%02X'):format(c:byte()) end)))
end)
