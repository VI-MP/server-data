local function key(id)
    local license = GetPlayerIdentifierByType(id, 'license')
    if license and #license > 8 then return 'look-v1:' .. license end
end

local last = {}
local function allowed(id)
    local now = GetGameTimer()
    if last[id] and now - last[id] < 750 then return false end
    last[id] = now
    return true
end

AddEventHandler('playerDropped', function() last[source] = nil end)

local function publish(id, p)
    Player(id).state:set('studioBody', {height=p.height, fat=p.fat, muscle=p.muscle, detail=p.detail}, true)
end

RegisterNetEvent('studio:load', function()
    local id = source
    if not allowed(id) then return end
    local k = key(id)
    local raw = k and GetResourceKvpString(k)
    if not raw then return end
    local ok, data = pcall(json.decode, raw)
    local p = ok and StudioProfile(data)
    if p then
        publish(id, p)
        TriggerClientEvent('studio:loaded', id, p)
    end
end)

RegisterNetEvent('studio:save', function(data)
    local id = source
    local p, k = StudioProfile(data), key(id)
    local ok = false
    if allowed(id) and p and k then
        local raw = json.encode(p)
        SetResourceKvp(k, raw)
        ok = GetResourceKvpString(k) == raw
        if ok then publish(id, p) end
    end
    TriggerClientEvent('studio:result', id, ok)
end)
