-- One real, unoccupied display car. Never adopt a car from the street or the grid.
DerbyWorldShowroom = {}
function DerbyWorldShowroom.new()
    local api, owned = {}, {}
    local serial, current, queued, busy = 0, nil, nil, false

    function api.exists(car)
        return owned[car] ~= nil and DoesEntityExist(car) and GetEntityModel(car) == owned[car]
    end

    function api.destroy(car)
        if not owned[car] then return false end
        if api.exists(car) then DeleteEntity(car) end
        owned[car] = nil
        return true
    end

    local function ground(job)
        local p = job.pos
        for i = 1, 40 do
            if current ~= job then return end
            RequestCollisionAtCoord(p.x, p.y, p.z)
            if i == 1 and type(RequestAdditionalCollisionAtCoord) == 'function' then
                pcall(RequestAdditionalCollisionAtCoord, p.x, p.y, p.z)
            end
            local found, z = GetGroundZFor_3dCoord(p.x, p.y, p.z + 3.0)
            if found and type(z) == 'number' and math.abs(z - p.z) < 2 then return z end
            Wait(80)
        end
        -- A rooftop may have a collision mesh but no ground-query result.
        -- Only use a configured stand as a fallback, never the pad offset.
        local stand = Config and Config.Garage and Config.Garage.Showroom and Config.Garage.Showroom.Anchor
        if stand and stand.x == p.x and stand.y == p.y and stand.z == p.z then return p.z end
    end

    local function spawn(job)
        local z = ground(job)
        if not z or current ~= job then return false end
        local p = job.pos
        local car = CreateVehicle(job.model, p.x, p.y, z + 0.6, p.heading)
        if not car or car == 0 or not DoesEntityExist(car) then return false end
        job.car = car
        owned[car] = GetEntityModel(car)
        if current ~= job or owned[car] ~= job.model then return false end

        SetVehicleDoorsLockedForAllPlayers(car, true)
        SetVehicleUndriveable(car, true)
        SetEntityInvincible(car, true)
        -- Let suspension settle on the actual floor before disabling collision.
        local previous, stable = nil, 0
        for i = 1, 30 do
            Wait(50)
            if current ~= job or not api.exists(car) then return false end
            local pos = GetEntityCoords(car, false)
            if not pos or math.abs(pos.z - z) > 3 then return false end
            stable = previous and math.abs(pos.z - previous) < 0.005 and stable + 1 or 0
            previous = pos.z
            if i >= 8 and stable >= 4 then break end
            if i == 30 then return false end
        end
        FreezeEntityPosition(car, true)
        SetEntityCollision(car, false, false, false)
        if not GetEntityCollisionDisabled(car) then return false end
        return car
    end

    -- CreateVehicle yields. Keep only the newest queued choice while it loads.
    local function run()
        while queued do
            local job = queued
            queued = nil
            local ok, result = pcall(spawn, job)
            if current ~= job or not ok or not result then
                if job.car then pcall(api.destroy, job.car) end
                job.result = false
                if not ok then print('[Derby] showroom: ' .. tostring(result)) end
            else
                job.result = result
            end
        end
        busy = false
    end

    function api.begin(model, pos)
        if current then return nil end
        serial = serial + 1
        current = {id=serial, model=model, pos=pos}
        queued = current
        if not busy then busy=true; CreateThread(run) end
        return serial
    end

    function api.poll(id)
        if not current or current.id ~= id then return false end
        local result = current.result
        if result ~= nil then current = nil end
        return result
    end

    function api.cancel(id)
        if not current or current.id ~= id then return false end
        local job = current
        current = nil
        if queued == job then queued = nil end
        if job.car then api.destroy(job.car) end
        return true
    end
    return api
end
