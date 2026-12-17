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
    -- High up first, the ground loaded, then on it: z = 0 means "find the ground".
    local high = (z and z ~= 0.0) and z or 200.0
    RequestCollisionAtCoord(x, y, high)
    SetEntityCoords(ped, x, y, high)
    FreezeEntityPosition(ped, true)
    if heading then SetEntityHeading(ped, heading + 0.0) end
    local ground = z ~= 0.0 and z or nil
    local deadline = GetGameTimer() + 8000
    while not ground and GetGameTimer() < deadline do
        RequestCollisionAtCoord(x, y, high)
        Wait(250)
        local found, gz = GetGroundZFor_3dCoord(x, y, 1000.0)
        if found then ground = gz end
    end
    if not ground then
        print('[synctest] no ground found at the spot: the lanes go where you stand')
    else
        SetEntityCoords(ped, x, y, ground + 1.0)
    end
    Wait(1000)
    FreezeEntityPosition(ped, false)
    Wait(500)
    moving = false
    report()
end)

RegisterNetEvent('synctest:where', report)
