local SHOW = 'vimp:team-pings:show'
local HIDE = 'vimp:team-pings:hide'
local SERVER = 65535
local SUPPORTED_BUILD = 1794606036 -- 1.0.2.1, checked against VI:MP's native catalog
local style = 'blip_style_buddy' -- same GTA VI style used by VI:MP's coordinate player blips
local active, lastId

local function finite(n)
    return type(n) == 'number' and n == n and math.abs(n) <= 1000000
end

local function supported()
    return type(GetGameBuildNumber) == 'function' and GetGameBuildNumber() == SUPPORTED_BUILD
        and type(BlipAddForCoords) == 'function' and type(RemoveBlip) == 'function'
        and type(Citizen.PointerValueIntInitialized) == 'function'
end

local function clear()
    if not active then return end
    local handle = active.handle
    active = nil
    -- remove takes a pointer to the returned handle; never touch the player's waypoint.
    pcall(RemoveBlip, Citizen.PointerValueIntInitialized(handle))
end

RegisterNetEvent(SHOW, function(id, x, y, z, ms)
    if source ~= SERVER or type(id) ~= 'number' or not math.tointeger(id) or id < 1
        or id <= (lastId or 0) or not (finite(x) and finite(y) and finite(z))
        or type(ms) ~= 'number' or not math.tointeger(ms) or ms < 2000 or ms > 15000 then return end
    if not supported() then return end
    lastId = id
    clear()
    local ok, handle = pcall(BlipAddForCoords, style, x, y, z)
    if ok and type(handle) == 'number' and math.tointeger(handle) and handle ~= 0 then
        active = { id = id, handle = handle, expires = GetGameTimer() + ms }
    end
end)

RegisterNetEvent(HIDE, function(id)
    if source == SERVER and active and active.id == id then clear() end
end)

AddEventHandler('onClientResourceStop', function(name)
    if name == GetCurrentResourceName() then clear() end
end)

CreateThread(function()
    while true do
        Wait(200)
        if active and GetGameTimer() >= active.expires then clear() end
    end
end)
